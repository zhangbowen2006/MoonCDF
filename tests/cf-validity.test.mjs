import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';

for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
  test(`${backend}: CF validity rejects conflicting metadata and preserves read/edit/scan semantics`,()=>{
    const encode=(values,attributes,dtype='i2')=>engine.encode({format:'CDF-2',dimensions:[{name:'x',length:values.length}],variables:[{name:'v',dtype,dimensions:['x'],values,attributes}]});
    const attr=(name,values,dtype='i2')=>({name,dtype,values});
    for(const extra of [attr('valid_max',[10]),attr('valid_min',[10]),attr('valid_max',[]),attr('valid_max',[65],'char')]) {
      const bytes=encode([50],[attr('valid_range',[0,100]),extra]),before=bytes.slice();
      for(const operation of [()=>engine.read(bytes,'v',{physical:true}),()=>engine.stats(bytes,'v'),()=>engine.scan(bytes,'v',1),()=>engine.replace(bytes,'v',[60],{physical:true})]) {
        assert.throws(operation,error=>error.code==='INVALID');
        assert.deepEqual(bytes,before);
        assert.deepEqual(engine.read(bytes,'v').values,['50']);
      }
    }
    for(const [fill,raw,expected,mean,valid] of [[-999,[-1000,-999,-998],[null,null,-998],-998,-997],[999,[998,999,1000],[998,null,null],998,997]]) {
      const bytes=encode(raw,[attr('_FillValue',[fill])]),before=bytes.slice();
      assert.deepEqual(engine.read(bytes,'v',{physical:true}).values,expected);
      assert.equal(engine.stats(bytes,'v').summary.mean,mean);
      assert.equal(engine.scan(bytes,'v',1).mean,mean);
      assert.equal(engine.reduce(bytes,'v',[0],'mean').values[0],mean);
      assert.throws(()=>engine.replace(bytes,'v',[raw[0]===mean?1000:-1000],{start:[0],count:[1],physical:true}),error=>error.code==='INVALID');
      assert.deepEqual(bytes,before);
      const edited=engine.replace(bytes,'v',[valid],{start:[0],count:[1],physical:true});
      assert.equal(engine.read(edited,'v',{physical:true}).values[0],valid);
    }
    const ordinary=encode([50],[attr('valid_range',[0,100])]);
    assert.deepEqual(engine.read(ordinary,'v',{physical:true}).values,[50]);
    const bytes=encode([-128,-127,127],[],'i1');
    assert.deepEqual(engine.read(bytes,'v',{physical:true}).values,[-128,-127,127]);
    assert.throws(()=>engine.replace(bytes,'v',[null],{start:[0],count:[1],physical:true}),error=>error.code==='INVALID');
    assert.deepEqual(engine.read(bytes,'v').values,['-128','-127','127']);
  });
}
