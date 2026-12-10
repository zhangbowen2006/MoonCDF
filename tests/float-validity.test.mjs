import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';

const vectors=JSON.parse(readFileSync(new URL('./fixtures/float-validity.json',import.meta.url),'utf8')).cases;
for(const backend of ['js','wasm-gc']) {
  test(`${backend}: independent CDF floats distinguish raw storage, NUG validity and explicit ranges`,async()=>{
    const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
    for(const vector of vectors) {
      const bytes=Uint8Array.from(Buffer.from(vector.base64,'base64')),before=bytes.slice();
      assert.equal(createHash('sha256').update(bytes).digest('hex'),vector.sha256);
      assert.deepEqual(engine.read(bytes,'v').values,vector.raw,vector.name+' raw');
      const result=engine.read(bytes,'v',{physical:true});
      assert.deepEqual(result.values,vector.physical,vector.name+' physical');
      assert.equal(result.outside_valid_range,vector.outside_valid_range);
      assert.equal(result.nonfinite,vector.nonfinite);
      assert.equal(result.summary.missing,result.outside_valid_range+result.nonfinite+vector.fill_missing);
      assert.equal(result.summary.marked_missing,vector.fill_missing);
      assert.equal(result.summary.nonfinite,vector.nonfinite);
      assert.equal(result.summary.outside_valid_range,vector.outside_valid_range);
      const present=vector.physical.filter(x=>x!==null);
      const mean=present.length?present.reduce((sum,x)=>sum+x,0)/present.length:null;
      assert.equal(engine.stats(bytes,'v').summary.mean,mean);
      assert.equal(engine.scan(bytes,'v',1).mean,mean);
      assert.deepEqual(engine.read(bytes,'v').values,vector.raw);
      assert.deepEqual(bytes,before);
    }
  });
}
