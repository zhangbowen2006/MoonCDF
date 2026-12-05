// Run after node scripts/build.mjs. Results remain in generated/falsification/.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';
import * as jsBridge from '../generated/sdk/bridge.js';

const output=new URL('../generated/falsification/',import.meta.url);
mkdirSync(output,{recursive:true});
const buildInfo=JSON.parse(readFileSync(new URL('../generated/sdk/build-info.json',import.meta.url),'utf8'));
const manifestVersion=readFileSync(new URL('../moon.mod',import.meta.url),'utf8').match(/^version\s*=\s*"([^"]+)"/m)[1];
const results=[];
const wasmBytes=readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url));
const wasm=(await WebAssembly.instantiate(wasmBytes,{}, {builtins:['js-string'],importedStringConstants:'_'})).instance.exports;
function check(backend,name,fn) {
  try { const actual=fn(); results.push({backend,name,passed:true,actual}); }
  catch(error) {results.push({backend,name,passed:false,error:String(error),stack:error.stack});}
}
function refusal(fn,code) {
  try {fn();} catch(error) {if(code) assert.equal(error.code,code); return {code:error.code,message:error.message};}
  assert.fail('Unexpected success');
}
for(const backend of ['js','wasm-gc']) {
  const e=await createMoonCDF({backend,wasmBytes});
  const raw=backend==='js'?jsBridge:wasm;
  const doc={format:'CDF-2',dimensions:[{name:'x',length:2}],variables:[{name:'v',dtype:'i2',dimensions:['x'],values:[1,2],attributes:[{name:'valid_min',dtype:'i2',values:[0]}]}]};
  const bytes=e.encode(doc),before=Buffer.from(bytes);
  // After every probe, query the same original document again as well as
  // checking its bytes; rejected edits must not silently damage later reads.
  const checkBackend=(name,fn)=>check(backend,name,()=>{
    const actual=fn();
    assert.deepEqual(Buffer.from(bytes),before);
    assert.deepEqual(e.read(bytes,'v').values,['1','2']);
    return actual;
  });
  const base64=before.toString('base64');
  const request=JSON.stringify({op:'read',file:base64,variable:'v',physical:true});
  for(const [label,suffix] of [['second JSON object','{}'],['malformed JSON suffix',' x'],['partial JSON suffix',' {"x":'],['trailing comma',',']]) {
    checkBackend('full-input JSON rejects '+label,()=>{const r=JSON.parse(raw.run_json(request+suffix));assert.equal(r.ok,false);assert.equal(r.error.code,'INVALID_JSON');return r.error;});
  }
  checkBackend('valid JSON trailing whitespace is accepted',()=>{const r=JSON.parse(raw.run_json(request+' \r\n\t'));assert.equal(r.ok,true);assert.deepEqual(r.values,[1,2]);return r.values;});
  checkBackend('duplicate JSON end condition is rejected',()=>{const r=JSON.parse(raw.run_json(request.slice(0,-1)+',"physical":false}'));assert.equal(r.ok,false);assert.equal(r.error.code,'INVALID_JSON');return r.error;});
  checkBackend('late unknown JSON condition is rejected',()=>refusal(()=>e.request({op:'read',file:base64,variable:'v',physical:true,late_unknown:true}),'INVALID'));
  checkBackend('base64 invalid final characters rejected',()=>refusal(()=>e.request({op:'inspect',file:base64+'@@'}),'INVALID'));
  checkBackend('CF valid_max appended at end changes decoded result',()=>{
    const bounded=e.variableAttributes(bytes,'v',[...doc.variables[0].attributes,{name:'valid_max',dtype:'i2',values:[1]}]);
    const r=e.read(bounded,'v',{physical:true});assert.deepEqual(r.values,[1,null]);assert.equal(r.outside_valid_range,1);return r;
  });
  checkBackend('CF final missing_value changes decoded result',()=>{
    const bounded=e.variableAttributes(bytes,'v',[...doc.variables[0].attributes,{name:'missing_value',dtype:'i2',values:[2]}]);
    const r=e.read(bounded,'v',{physical:true});assert.deepEqual(r.values,[1,null]);return r;
  });
  checkBackend('contradictory final CF bound is rejected',()=>{
    const contradictory=e.variableAttributes(bytes,'v',[{name:'valid_min',dtype:'i2',values:[2]},{name:'valid_max',dtype:'i2',values:[1]}]);
    return refusal(()=>e.read(contradictory,'v',{physical:true}),'INVALID');
  });
  checkBackend('duplicate final CF attribute is rejected',()=>refusal(()=>e.variableAttributes(bytes,'v',[...doc.variables[0].attributes,{name:'valid_min',dtype:'i2',values:[2]}]),'INVALID'));
  checkBackend('invalid final CF bound arity is rejected',()=>{
    const bounded=e.variableAttributes(bytes,'v',[...doc.variables[0].attributes,{name:'valid_max',dtype:'i2',values:[]}]);
    return refusal(()=>e.read(bounded,'v',{physical:true}),'INVALID');
  });
  const csv=e.csv(bytes,'v');
  checkBackend('raw CSV known last value edit affects actual file',()=>{const edited=e.importCSV(bytes,'v',csv.replace('1,2','1,7'));assert.deepEqual(e.read(edited,'v').values,['1','7']);return e.read(edited,'v').values;});
  for(const [label,suffix] of [['unterminated quote','"'],['extra complete row','2,3\r\n'],['incomplete last row','2,'],['invalid CR','\r']]) {
    checkBackend('full-input CSV rejects '+label,()=>refusal(()=>e.importCSV(bytes,'v',csv+suffix),'INVALID'));
  }
  checkBackend('CSV final coordinate reorder is rejected',()=>refusal(()=>e.parseCSV('axis_0,value\r\n0,1\r\n0,2\r\n','i2',[2]),'INVALID'));
  for(const value of ['2junk','2.0junk','2e0junk']) checkBackend('CSV numeric suffix rejected '+value,()=>refusal(()=>e.parseCSV('axis_0,value\n0,1\n1,'+value+'\n','f8',[2]),'INVALID'));
  for(const suffix of ['junk','+','Zjunk']) checkBackend('time origin final suffix rejected '+suffix,()=>refusal(()=>e.decodeTimes([0],'days since 2000-01-01'+suffix),'INVALID'));
  checkBackend('nonmonotonic final coordinate cannot be ignored',()=>{
    const b=e.encode({format:'CDF-2',dimensions:[{name:'x',length:4}],variables:[{name:'x',dtype:'f8',dimensions:['x'],values:[0,1,2,1.5]}]});
    return refusal(()=>e.coordinateWindow(b,'x',0,1),'INVALID');
  });
  checkBackend('late invalid slice axis is checked',()=>{
    const b=e.encode({format:'CDF-2',dimensions:[{name:'x',length:2},{name:'y',length:2}],variables:[{name:'v',dtype:'i2',dimensions:['x','y'],values:[1,2,3,4]}]});
    return refusal(()=>e.read(b,'v',{start:[0,0],count:[2,3]}),'INVALID');
  });
  checkBackend('read boundary exactly at end succeeds',()=>{const r=e.read(bytes,'v',{start:[1],count:[1]});assert.deepEqual(r.values,['2']);return r.values;});
  checkBackend('read exceeding final dimension fails',()=>refusal(()=>e.read(bytes,'v',{start:[1],count:[2]}),'INVALID'));
  checkBackend('scan final tile participates in result',()=>{const b=e.encode({format:'CDF-2',dimensions:[{name:'x',length:5}],variables:[{name:'v',dtype:'f8',dimensions:['x'],values:[1,1,1,1,100]}]});const s=e.scan(b,'v',2);assert.equal(s.count,5);assert.equal(s.maximum,100);assert.equal(s.mean,20.8);return s;});
  checkBackend('invalid final float value is not omitted by encoding',()=>refusal(()=>e.encode({format:'CDF-2',dimensions:[{name:'x',length:3}],variables:[{name:'v',dtype:'f8',dimensions:['x'],values:[1,2,undefined]}]}),'INVALID'));
  checkBackend('rejected transformations preserve the original and later valid edits work',()=>{
    assert.deepEqual(Buffer.from(bytes),before);
    const edited=e.replace(bytes,'v',[9],{start:[1],count:[1]});
    assert.deepEqual(e.read(edited,'v').values,['1','9']);
    assert.deepEqual(e.read(bytes,'v').values,['1','2']);
    return {original:['1','2'],edited:['1','9']};
  });
}
const report={source_commit:buildInfo.source_commit,source_dirty:buildInfo.source_dirty,version:buildInfo.version,manifest_version:manifestVersion,node:process.version,distinct_cases:new Set(results.map(result=>result.name)).size,backends:['js','wasm-gc'],scope:'Directed public SDK and JSON bridge falsification probes; same 32 cases on two backends, not 64 independent inputs',passed:results.filter(r=>r.passed).length,failed:results.filter(r=>!r.passed).length,results};
writeFileSync(new URL('report.json',output),JSON.stringify(report,null,2));
console.log(JSON.stringify({version:report.version,source_commit:report.source_commit,distinct_cases:report.distinct_cases,passed:report.passed,failed:report.failed,failures:results.filter(r=>!r.passed)},null,2));
if(report.failed) process.exitCode=1;
