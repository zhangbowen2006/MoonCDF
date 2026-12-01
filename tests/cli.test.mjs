import {test} from 'node:test';
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {mkdtempSync,writeFileSync,readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {climateDocument} from '../examples/data.mjs';
const root=fileURLToPath(new URL('../',import.meta.url));
const folder=mkdtempSync(path.join(root,'generated/cli-test-'));
function run(...args){return spawnSync(process.execPath,['generated/sdk/cli.mjs',...args],{cwd:root,encoding:'utf8'});}
function file(name,content){const p=path.join(folder,name);if(content!==undefined) writeFileSync(p,content);return p;}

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

test('CLI raw CSV export/import preserves source indices and runs Wasm backend',()=>{
  const input=file('source.nc'),slice=file('slice.json',JSON.stringify({start:[1,1,1],count:[1,1,2],stride:[1,1,1]}));
  const csv=file('slice.csv');assert.equal(run('csv',input,'temperature',csv,'--section',slice).status,0);
  assert.equal(readFileSync(csv,'utf8'),'axis_0,axis_1,axis_2,value\r\n1,1,1,570\r\n1,1,2,580\r\n');
  const result=file('edited.nc');assert.equal(run('csv-import',input,'temperature',csv,result,'--section',slice).status,0);
  const read=run('read',result,'temperature','--section',slice,'--backend','wasm-gc');
  assert.equal(read.status,0);assert.deepEqual(JSON.parse(read.stdout).values,['570','580']);
});
