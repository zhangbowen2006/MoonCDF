// Requires scripts/generate-large-file-tests.py and scripts/build.mjs.
// These probes exercise the documented in-memory file limit, not streaming I/O.
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {getHeapStatistics} from 'node:v8';
import assert from 'node:assert/strict';
import {createMoonCDF} from '../generated/sdk/client.mjs';

const output=new URL('../generated/large-files/',import.meta.url);
const inputURL=new URL('inputs.json',output);
assert.ok(existsSync(inputURL),'Run python scripts/generate-large-file-tests.py first');
const inputs=JSON.parse(readFileSync(inputURL,'utf8'));
const buildInfo=JSON.parse(readFileSync(new URL('../generated/sdk/build-info.json',import.meta.url),'utf8'));
const manifestVersion=readFileSync(new URL('../moon.mod',import.meta.url),'utf8').match(/^version\s*=\s*"([^"]+)"/m)[1];
const results=[];
const wasmBytes=readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url));
function check(backend,name,fn) {
  try {results.push({backend,name,passed:true,actual:fn()});}
  catch(error) {results.push({backend,name,passed:false,error:String(error),stack:error.stack});}
}
for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes});
  for(const info of inputs.files) {
    const bytes=readFileSync(new URL(info.name,output));
    assert.equal(bytes.length,info.bytes,'independent fixture size changed');
    assert.equal(createHash('sha256').update(bytes).digest('hex'),info.sha256,'independent fixture contents changed');
    if(info.bytes>inputs.file_limit_bytes) {
      check(backend,info.name+': legal over-limit file rejected explicitly',()=>{
        assert.throws(()=>engine.read(bytes,'v',{start:[info.tail_start],count:[8]}),error=>error.code==='LIMIT');
        return {code:'LIMIT'};
      });
    } else {
      for(const kind of ['tail','cross']) {
        check(backend,info.name+': '+kind+' values retained',()=>{
          const result=engine.read(bytes,'v',{start:[info[kind+'_start']],count:[8]});
          assert.deepEqual(result.values,info[kind+'_values'].map(String));
          assert.deepEqual(result.shape,['8']);
          return {shape:result.shape,values:result.values};
        });
      }
      if(info.bytes<inputs.file_limit_bytes) {
        check(backend,info.name+': whole-array result budget enforced',()=>{
          assert.throws(()=>engine.read(bytes,'v'),error=>error.code==='LIMIT');
          return {code:'LIMIT'};
        });
      }
    }
  }
}
const report={
  source_commit:buildInfo.source_commit,source_dirty:buildInfo.source_dirty,
  version:buildInfo.version,manifest_version:manifestVersion,
  environment:{node:process.version,exec_args:process.execArgv,heap_limit_bytes:getHeapStatistics().heap_size_limit},
  scope:'same six checks on JS and Wasm GC; documented in-memory limits, not streaming or measured peak memory',
  inputs,distinct_cases:new Set(results.map(result=>result.name)).size,
  passed:results.filter(result=>result.passed).length,
  failed:results.filter(result=>!result.passed).length,results,
};
writeFileSync(new URL('report.json',output),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify({version:report.version,source_commit:report.source_commit,distinct_cases:report.distinct_cases,passed:report.passed,failed:report.failed,failures:results.filter(result=>!result.passed)},null,2));
if(report.failed) process.exitCode=1;
