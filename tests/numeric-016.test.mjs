import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';

function fromBits(bits) { const view=new DataView(new ArrayBuffer(8)); view.setBigUint64(0,BigInt('0x'+bits)); return view.getFloat64(0); }
function toBits(value) { const view=new DataView(new ArrayBuffer(8)); view.setFloat64(0,value); return view.getBigUint64(0).toString(16).padStart(16,'0'); }
const maximum=Number.MAX_VALUE;
for(const backend of ['js','wasm-gc']) {
  test(`${backend}: exact reductions match an independent rational oracle`,async()=>{
    const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
    const fixture=JSON.parse(readFileSync(new URL('./fixtures/numeric-oracle.json',import.meta.url),'utf8'));
    for(const vector of fixture.cases) {
      const numbers=vector.inputBits.map(fromBits);
      const bytes=engine.encode({format:'CDF-2',dimensions:[{name:'x',length:numbers.length}],variables:[{
        name:'v',dtype:'f8',dimensions:['x'],attributes:[{name:'valid_range',dtype:'f8',values:[-maximum,maximum]}],values:numbers}]});
      const before=bytes.slice();
      assert.deepEqual(engine.read(bytes,'v').values.map(toBits),vector.inputBits,vector.id+' raw values');
      for(const summary of [engine.stats(bytes,'v').summary,engine.scan(bytes,'v',1),engine.scan(bytes,'v',3)]) {
        assert.equal(summary.count,numbers.length,vector.id+' finite count');
        assert.equal(summary.missing,0,vector.id+' exclusions');
        assert.equal(toBits(summary.mean),vector.mean.bits,vector.id+' mean');
      }
      assert.equal(toBits(engine.reduce(bytes,'v',[0],'mean').values[0]),vector.mean.bits,vector.id+' reduce mean');
      if(vector.sum.overflow) {
        assert.throws(()=>engine.reduce(bytes,'v',[0],'sum'),error=>error.code==='UNSUPPORTED',vector.id+' overflow');
      } else {
        assert.equal(toBits(engine.reduce(bytes,'v',[0],'sum').values[0]),vector.sum.bits,vector.id+' sum');
      }
      assert.deepEqual(bytes,before,vector.id+' source bytes');
    }
  });

  test(`${backend}: read stats and tiled scans retain identical exclusion causes`,async()=>{
    const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
    const document={format:'CDF-2',dimensions:[{name:'x',length:6}],variables:[{name:'v',dtype:'f8',dimensions:['x'],
      attributes:[{name:'_FillValue',dtype:'f8',values:[-999]},{name:'valid_range',dtype:'f8',values:[0,10]}],
      values:[1,'NaN','Infinity','-Infinity',-999,20]}]};
    const bytes=engine.encode(document),before=bytes.slice();
    const expected={count:1,missing:5,marked_missing:1,nonfinite:3,outside_valid_range:1,mean:1,minimum:1,maximum:1,population_stddev:0};
    assert.deepEqual(engine.read(bytes,'v',{physical:true}).summary,expected);
    assert.deepEqual(engine.stats(bytes,'v').summary,expected);
    for(const size of [1,2,3,4,6,100]) assert.deepEqual(engine.scan(bytes,'v',size),expected);
    assert.deepEqual(engine.read(bytes,'v').values,document.variables[0].values);
    assert.deepEqual(bytes,before);
    // Reading existing nonfinite storage does not authorize implicit NaN writes.
    assert.throws(()=>engine.replace(bytes,'v',[NaN],{start:[0],count:[1],physical:true}),error=>error.code==='INVALID');
    assert.throws(()=>engine.replace(bytes,'v',['NaN'],{start:[0],count:[1],physical:true}),error=>error.code==='INVALID');
  });
}
