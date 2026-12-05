import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import path from 'node:path';
import {pathToFileURL} from 'node:url';
const job=JSON.parse(readFileSync(process.argv[2],'utf8'));
const {NetCDFReader}=await import(pathToFileURL(path.join(job.output,'node_modules/netcdfjs/lib/index.js')));
const {createMoonCDF}=await import(pathToFileURL(path.join(job.root,'generated/sdk/client.mjs')));
const results=[];
for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes:readFileSync(path.join(job.root,'generated/sdk/mooncdf.wasm'))});
  for(const name of ['cdf1-fixed','cdf2-fixed']) {
    const input=job.inputs[name];
    const bytes=readFileSync(input.path);
    const known=new NetCDFReader(bytes).getDataVariable('double');
    const own=engine.read(bytes,'double').values;
    assert.deepEqual(known,input.variables.double.values);
    assert.deepEqual(own,known);
    results.push({backend,input:name,sha256:input.sha256,task:'read same Float64 variable',mooncdf:own,netcdfjs:known,passed:true});
  }
  const input=job.inputs['cdf5-fixed'];
  const bytes=readFileSync(input.path);
  const expected=input.variables.uint64.values;
  assert.deepEqual(engine.read(bytes,'uint64').values,expected);
  let rejection;
  try {new NetCDFReader(bytes);} catch(error) {rejection=error.message;}
  assert.match(rejection??'',/version/i);
  const edited=engine.replace(bytes,'double',[99.25],{start:[2],count:[1]});
  assert.deepEqual(engine.read(edited,'uint64').values,expected);
  assert.deepEqual(engine.read(edited,'double').values,[-0.125,0,99.25]);
  writeFileSync(path.join(job.output,`rewrite-${backend}-cdf5.nc`),edited);
  results.push({backend,input:'cdf5-fixed',sha256:input.sha256,task:'exact UInt64 and type-preserving edit',mooncdf:{uint64:expected,double_after:[-0.125,0,99.25]},netcdfjs:{unsupported:rejection},passed:true});
  if(job.public_sample) {
    const bytes=readFileSync(job.public_sample.path);
    const known=new NetCDFReader(bytes).getDataVariable('tas').flat(Infinity).slice(0,3);
    const own=engine.read(bytes,'tas',{start:[0,0,0],count:[1,1,3]}).values;
    assert.deepEqual(own,known);
    results.push({backend,input:'public CCSM',sha256:job.public_sample.sha256,task:'raw temperature prefix',mooncdf:own,netcdfjs:known,passed:true});
  }
}
const report={version:job.version,source_commit:job.source_commit,sdk_source:'checkout-built SDK; Mooncakes consumer tested separately',build_info:job.build_info,node:process.version,netcdfjs:'4.0.0',iobuffer:'6.0.1',passed:results.length,failed:0,results};
writeFileSync(path.join(job.output,'node-report.json'),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify({passed:results.length,failed:0}));
