import {test} from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {existsSync,mkdtempSync,writeFileSync,readFileSync,truncateSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {climateDocument} from '../examples/data.mjs';
const root=fileURLToPath(new URL('../',import.meta.url));
const folder=mkdtempSync(path.join(root,'generated/cli-test-'));
function run(...args){return spawnSync(process.execPath,['generated/sdk/cli.mjs',...args],{cwd:root,encoding:'utf8'});}
function file(name,content){const p=path.join(folder,name);if(content!==undefined) writeFileSync(p,content);return p;}

test('CLI concatenate rejects excessive input count and combined bytes without output',()=>{
  const output=file('concatenate-over-budget.nc');
  const excessive=run('concatenate',output,...Array(65).fill(file('absent.nc')));
  assert.equal(excessive.status,1);
  assert.match(excessive.stderr,/at most 64 input files/);
  const large=file('oversized-total.nc','');
  truncateSync(large,33*1024*1024);
  const result=run('concatenate',output,large,large);
  assert.equal(result.status,1);
  assert.match(result.stderr,/LIMIT:.*remaining 64 MiB input budget/);
  assert.equal(existsSync(output),false);
  const definition=file('concatenate-source.json',JSON.stringify(climateDocument()));
  const source=file('concatenate-source.nc');
  assert.equal(run('encode',definition,source).status,0);
  const joined=file('concatenate-valid.nc');
  assert.equal(run('concatenate',joined,source,source).status,0);
  const inspected=run('inspect',joined);
  assert.equal(inspected.status,0);
  assert.equal(JSON.parse(inspected.stdout).records,'4');
});

test('CLI writes a real file, refuses overwrite, reports errors and preserves data',()=>{
  const definition=file('source.json',JSON.stringify(climateDocument())),output=file('source.nc');
  assert.equal(run('encode',definition,output).status,0);
  const before=readFileSync(output);
  const overwrite=run('encode',definition,output);
  assert.notEqual(overwrite.status,0);assert.match(overwrite.stderr,/EEXIST/);
  assert.deepEqual(readFileSync(output),before);
  const metadata=run('inspect',output);assert.equal(metadata.status,0);
  assert.equal(JSON.parse(metadata.stdout).format,'CDF-2');
  assert.notEqual(run('read',output,'missing').status,0);
  assert.notEqual(run('inspect',output,'--unknown').status,0);
  assert.notEqual(run('inspect',output,'--physical').status,0);
});

test('CLI rejects ambiguous edit JSON before creating output on either backend',()=>{
  // Original independent SciPy CDF-2 fixture from the acceptance audit.
  const original=Buffer.from('Q0RGAgAAAAAAAAAKAAAAAQAAAAF4AAAAAAAAAwAAAAAAAAAAAAAACwAAAAIAAAABeAAAAAAAAAEAAAAAAAAAAAAAAAAAAAAEAAAADAAAAAAAAACYAAAAAXYAAAAAAAABAAAAAAAAAAwAAAABAAAACXZhbGlkX21heAAAAAAAAAQAAAABAAAAHgAAAAQAAAAMAAAAAAAAAKQAAAAAAAAAAQAAAAIAAAAKAAAAFAAAAB4=','base64');
  const source=file('exact-index-source.nc',original);
  for(const backend of ['js','wasm-gc']) {
    const read=filename=>{
      const result=run('read',filename,'v','--backend',backend);
      assert.equal(result.status,0,result.stderr);
      return JSON.parse(result.stdout).values;
    };
    for(const [label,json,code] of [
      ['fraction','{"start":[0.99999999999999999],"count":[1],"values":[99]}','INVALID'],
      ['duplicate','{"start":[9],"count":[1],"values":[99],"start":[1]}','INVALID_JSON'],
      ['escaped-duplicate','{"start":[9],"count":[1],"values":[99],"\\u0073tart":[1]}','INVALID_JSON'],
      ['truncated','{"start":[1],"count":[1],"values":[99]','INVALID_JSON'],
    ]) {
      const patch=file(`${backend}-${label}.json`,json);
      const output=file(`${backend}-${label}.nc`);
      const result=run('replace',source,'v',patch,output,'--backend',backend);
      assert.equal(result.status,1,result.stderr);
      assert.ok(result.stderr.startsWith(`${code}:`),result.stderr);
      assert.equal(existsSync(output),false);
      assert.deepEqual(readFileSync(source),original);
      assert.deepEqual(read(source),['10','20','30']);
    }
    for(const [label,start] of [['integer','1'],['decimal','1.0'],['exponent','10e-1'],['string','"1"']]) {
      const patch=file(`${backend}-${label}.json`,`{"start":[${start}],"count":[1],"values":[99]}`);
      const output=file(`${backend}-${label}.nc`);
      const result=run('replace',source,'v',patch,output,'--backend',backend);
      assert.equal(result.status,0,result.stderr);
      assert.deepEqual(read(output),['10','99','30']);
      assert.deepEqual(readFileSync(source),original);
    }
  }
});

test('CLI raw CSV export/import preserves source indices and runs Wasm backend',()=>{
  const input=file('source.nc'),slice=file('slice.json',JSON.stringify({start:[1,1,1],count:[1,1,2],stride:[1,1,1]}));
  const csv=file('slice.csv');assert.equal(run('csv',input,'temperature',csv,'--section',slice).status,0);
  assert.equal(readFileSync(csv,'utf8'),'axis_0,axis_1,axis_2,value\r\n1,1,1,570\r\n1,1,2,580\r\n');
  const result=file('edited.nc');assert.equal(run('csv-import',input,'temperature',csv,result,'--section',slice).status,0);
  const read=run('read',result,'temperature','--section',slice,'--backend','wasm-gc');
  assert.equal(read.status,0);assert.deepEqual(JSON.parse(read.stdout).values,['570','580']);
});

test('CLI physical CSV uses stored indices and rejects transposition in a section',()=>{
  const definition=file('physical-source.json',JSON.stringify(climateDocument()));
  const input=file('physical-source.nc');
  assert.equal(run('encode',definition,input).status,0);
  const section={start:['1','1','0'],count:[1,1,2],stride:['1','1','2']};
  const transposed=file('transposed.json',JSON.stringify({...section,axes:[2,0,1]}));
  const rejected=file('transposed.csv');
  const invalid=run('csv',input,'temperature',rejected,'--physical','--section',transposed);
  assert.notEqual(invalid.status,0);
  assert.match(invalid.stderr,/CSV section must be an object/);
  assert.equal(existsSync(rejected),false);

  const slice=file('physical-slice.json',JSON.stringify(section));
  const output=file('physical-slice.csv');
  const valid=run('csv',input,'temperature',output,'--physical','--section',slice);
  assert.equal(valid.status,0,valid.stderr);
  assert.equal(readFileSync(output,'utf8'),'axis_0,axis_1,axis_2,value\r\n1,1,0,56\r\n1,1,2,58\r\n');
  const numericSlice=file('physical-numeric-slice.json','{"start":[1.0,10e-1,0],"count":[1,1,2],"stride":[1,1,2.0]}');
  const numericOutput=file('physical-numeric-slice.csv');
  const numeric=run('csv',input,'temperature',numericOutput,'--physical','--section',numericSlice);
  assert.equal(numeric.status,0,numeric.stderr);
  assert.deepEqual(readFileSync(numericOutput),readFileSync(output));
});

test('CLI physical CSV enforces raw row and cell limits before creating output',()=>{
  const dimensions=Array.from({length:10},(_,i)=>({name:`d${i}`,length:i<5?10:1}));
  const document={format:'CDF-2',dimensions:[{name:'row',length:100001},...dimensions],variables:[
    {name:'rows',dtype:'i2',dimensions:['row'],values:Array(100001).fill(1)},
    {name:'cells',dtype:'i2',dimensions:dimensions.map(d=>d.name),values:Array(100000).fill(1)},
  ]};
  const definition=file('csv-budget.json',JSON.stringify(document));
  const input=file('csv-budget.nc');
  const encoded=run('encode',definition,input);
  assert.equal(encoded.status,0,encoded.stderr);
  for(const [variable,error] of [['rows',/LIMIT: .*100,000 data rows/],['cells',/LIMIT: .*one million cells/]]) {
    const output=file(`${variable}-over-limit.csv`);
    const result=run('csv',input,variable,output,'--physical');
    assert.notEqual(result.status,0);
    assert.match(result.stderr,error);
    assert.equal(existsSync(output),false);
  }
});
