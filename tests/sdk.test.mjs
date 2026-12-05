import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';
import {climateDocument,stationDocument} from '../examples/data.mjs';

for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
  test(`${backend}: physical input never silently coerces invalid numbers or holes to missing`,()=>{
    const original=engine.encode(climateDocument());
    const region={start:[0,0,0],count:[1,1,1],physical:true};
    for(const values of [[NaN],[Infinity],[-Infinity],[undefined],new Array(1),[()=>0],[Symbol('v')]]) {
      assert.throws(()=>engine.replace(original,'temperature',values,region),error=>error.code==='INVALID');
    }
    const intentional=engine.replace(original,'temperature',[null],region);
    assert.deepEqual(engine.read(intentional,'temperature',{start:[0,0,0],count:[1,1,1]}).values,['-999']);
    assert.equal(engine.read(original,'temperature').values[0],'400');
    const floating=engine.encode({format:'CDF-2',dimensions:[],variables:[{name:'v',dtype:'f8',dimensions:[],values:['NaN']}]});
    assert.deepEqual(engine.read(floating,'v').values,['NaN']);
  });
  test(`${backend}: scaled moments and transposed empty arrays stay usable`,()=>{
    for(const scale of [1e-200,1e200,Number.MAX_VALUE]) {
      const bytes=engine.encode({format:'CDF-2',dimensions:[{name:'x',length:2}],variables:[{name:'v',dtype:'f8',dimensions:['x'],values:[scale,-scale],attributes:[{name:'valid_range',dtype:'f8',values:[-Number.MAX_VALUE,Number.MAX_VALUE]}]}]});
      assert.ok(Math.abs(engine.stats(bytes,'v').summary.population_stddev/scale-1)<1e-14);
      assert.ok(Math.abs(engine.scan(bytes,'v',1).population_stddev/scale-1)<1e-14);
      assert.ok(Math.abs(engine.reduce(bytes,'v',[0],'stddev').values[0]/scale-1)<1e-14);
    }
    const empty=engine.encode({format:'CDF-2',dimensions:[{name:'time',length:0,unlimited:true},{name:'x',length:2000000}],variables:[{name:'v',dtype:'f8',dimensions:['time','x'],values:[]}]});
    const result=engine.read(empty,'v',{axes:[1,0],physical:true});
    assert.deepEqual(result.shape,['2000000','0']);
    assert.deepEqual(result.values,[]);
    assert.equal(result.summary.count,0);
  });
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
  test(`${backend}: Unicode text, exact bit flags, raw CSV edits and schema projection`,()=>{
    const doc=stationDocument();
    doc.dimensions.push({name:'width',length:8});
    const encoded=engine.encodeText(['北京','café'],[2],8);
    doc.variables.push({name:'label',dtype:'char',dimensions:['station','width'],values:encoded.values});
    doc.variables[2].attributes=[{name:'flag_meanings',text:'ok suspect'}, {name:'flag_values',dtype:'i1',values:[1,2]}];
    const bytes=engine.encode(doc);
    assert.deepEqual(engine.text(bytes,'label').values,['北京','café']);
    assert.deepEqual(engine.flags(bytes,'quality').values,[['ok'],['suspect']]);
    const csv=engine.csv(bytes,'temperature',{start:[1,0],count:[1,2]});
    const edited=engine.importCSV(bytes,'temperature',csv.replace('120','125'),{start:[1,0],count:[1,2]});
    assert.deepEqual(engine.read(edited,'temperature').values,['100','110','125','130']);
    assert.throws(()=>engine.importCSV(bytes,'temperature',csv,{start:[0,0],count:[1,2]}));
    const projected=engine.project(bytes,['temperature']);
    assert.deepEqual(engine.inspect(projected).variables.map(v=>v.name),['time','temperature']);
    const added=engine.withVariable(bytes,{name:'height',dtype:'f8',dimensions:['station'],values:[10,20]});
    assert.deepEqual(engine.read(added,'height').values,[10,20]);
    const metadata=engine.variableAttributes(added,'height',[{name:'units',text:'m'}]);
    assert.equal(engine.inspect(metadata).variables.find(v=>v.name==='height').attributes[0].name,'units');
  });
  test(`${backend}: tiled summary and histogram agree with explicit NumPy-compatible bins`,()=>{
    const bytes=engine.encode(climateDocument());
    const scanned=engine.scan(bytes,'temperature',4),normal=engine.stats(bytes,'temperature').summary;
    assert.equal(scanned.count,23);assert.equal(scanned.missing,1);
    assert.ok(Math.abs(scanned.mean-normal.mean)<1e-10);
    const histogram=engine.histogram(bytes,'temperature',[40,50,60,63],4);
    assert.deepEqual(histogram.counts,['9','10','4']);
    assert.equal(histogram.samples,'24');assert.equal(histogram.missing,'1');
    assert.deepEqual(engine.dates(bytes,'time',{start:[1],count:[1]}).values,['2026-12-01T06:00:00.000000']);
  });
}
