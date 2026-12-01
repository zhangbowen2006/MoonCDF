import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';
import {climateDocument,stationDocument} from '../examples/data.mjs';

for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
  test(`${backend}: all Classic formats and metadata are independent of caller mutation`,()=>{
    for(const format of ['CDF-1','CDF-2','CDF-5']) {
      const doc=climateDocument(format),bytes=engine.encode(doc),before=bytes.slice();
      doc.variables[3].values[0]=999;
      const metadata=engine.inspect(bytes);metadata.variables.length=0;
      assert.equal(engine.inspect(bytes).variables.length,4);
      assert.equal(engine.read(bytes,'temperature').values[0],'400');
      assert.deepEqual(bytes,before);
    }
  });
  test(`${backend}: file subsets, physical packing and axis reduction`,()=>{
    const bytes=engine.encode(climateDocument());
    const selection=engine.coordinateWindow(bytes,'latitude',30,40);
    const region=engine.subset(bytes,[selection]);
    assert.deepEqual(engine.read(region,'latitude').values,[40,30]);
    const reduced=engine.reduce(region,'temperature',[0,1,2],'count');
    assert.deepEqual(reduced.values,[15]);
    assert.deepEqual(reduced.shape,[]);
    const edited=engine.replace(bytes,'temperature',[41.5],{start:[0,0,0],count:[1,1,1],physical:true});
    assert.equal(engine.read(edited,'temperature').values[0],'415');
    assert.equal(engine.read(bytes,'temperature').values[0],'400');
  });
  test(`${backend}: record append and concatenation keep fixed coordinates exact`,()=>{
    const bytes=engine.encode(stationDocument());
    const appended=engine.append(bytes,1,[{variable:'quality',values:[9]}]);
    assert.deepEqual(engine.read(appended,'temperature').values.slice(-2),['-999','-999']);
    const joined=engine.concatenate([bytes,bytes]);
    assert.equal(engine.inspect(joined).records,'4');
    assert.deepEqual(engine.read(joined,'station_id').values,['9007199254740993','18446744073709551615']);
    const mismatch=stationDocument();mismatch.variables[0].values[0]='12';
    assert.throws(()=>engine.concatenate([bytes,engine.encode(mismatch)]),/fixed/);
  });
  test(`${backend}: invalid slices, metadata, packing and formats fail without mutation`,()=>{
    const bytes=engine.encode(climateDocument()),before=bytes.slice();
    for(const options of [{stride:[0,1,1]},{start:[2,0,0],count:[1,1,1]},{count:[1,2,3],axes:[0,0,1]}]) {
      assert.throws(()=>engine.read(bytes,'temperature',options));
    }
    assert.throws(()=>engine.replace(bytes,'temperature',[1e30],{start:[0,0,0],count:[1,1,1],physical:true}));
    assert.throws(()=>engine.request({op:'inspect',file:Buffer.from(bytes).toString('base64'),typo:1}),/unknown field/);
    assert.throws(()=>engine.inspect(Uint8Array.from([137,72,68,70,13,10,26,10])),/HDF5|CDF|signature|format/i);
    assert.deepEqual(bytes,before);
  });
  test(`${backend}: calendar cutover, timezone and unsupported months`,()=>{
    assert.deepEqual(engine.decodeTimes([0,1],'days since 1582-10-04'),['1582-10-04T00:00:00.000000','1582-10-15T00:00:00.000000']);
    assert.deepEqual(engine.decodeTimes([0],'hours since 2000-01-01 02:30:00 +02:30'),['2000-01-01T00:00:00.000000']);
    assert.throws(()=>engine.decodeTimes([0],'months since 2000-01-01'));
  });
}
