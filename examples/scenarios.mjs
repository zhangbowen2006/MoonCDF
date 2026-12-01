import assert from 'node:assert/strict';
import {readFileSync,mkdirSync,writeFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';
import {climateDocument,stationDocument} from './data.mjs';

const backend=process.argv[2]??'js';
const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
const output=new URL(`../generated/examples/${backend}/`,import.meta.url);
mkdirSync(output,{recursive:true});
const save=(name,bytes)=>writeFileSync(new URL(name,output),bytes);

const climate=engine.encode(climateDocument());
save('climate.nc',climate);
const latitude=engine.coordinateWindow(climate,'latitude',30,40);
assert.deepEqual(latitude,{dimension:'latitude',start:'1',count:'2',stride:'1'});
const reading=engine.read(climate,'temperature',{start:[0,1,1],count:[1,2,2],physical:true});
assert.deepEqual(reading.shape,['1','2','2']);
assert.deepEqual(reading.values,[null,46,49,50]);
assert.equal(reading.summary.count,3);
assert.equal(engine.times(climate,'time')[1],'2026-12-01T06:00:00.000000');
const region=engine.subset(climate,[latitude,{dimension:'longitude',start:1,count:2},{dimension:'time',start:0,count:1}]);
save('region.nc',region);
assert.deepEqual(engine.read(region,'temperature',{physical:true}).values,reading.values);

const stations=engine.encode(stationDocument());
save('stations.nc',stations);
const appended=engine.append(stations,1,[{variable:'time',values:[2]},{variable:'quality',values:[3]}]);
save('stations-appended.nc',appended);
assert.equal(engine.inspect(appended).records,'3');
assert.deepEqual(engine.read(appended,'temperature').values,['100','110','120','130','-999','-999']);
assert.deepEqual(engine.read(appended,'station_id').values,['9007199254740993','18446744073709551615']);

const edited=engine.replace(region,'temperature',[42.5,null,44,45],{start:[0,0,0],count:[1,2,2],physical:true});
const converted=engine.convert(edited,'CDF-5');
save('region-edited-cdf5.nc',converted);
assert.equal(engine.inspect(converted).format,'CDF-5');
assert.deepEqual(engine.read(converted,'temperature',{physical:true}).values,[42.5,null,44,45]);
const reduced=engine.reduce(converted,'temperature',[0,1],'mean');
assert.deepEqual(reduced.shape,['2']);
assert.deepEqual(reduced.counts,[2,1]);
assert.deepEqual(reduced.values,[43.25,45]);
const report={backend,scenarios:[
  {name:'区域温度与时间',shape:reading.shape,physical:reading.values,valid:reading.summary.count},
  {name:'记录追加与精确测站编号',records:'3',omitted_fill:['-999','-999'],station_ids:engine.read(appended,'station_id').values},
  {name:'区域编辑、格式转换与聚合',format:'CDF-5',means:reduced.values}
]};
writeFileSync(new URL('report.json',output),JSON.stringify(report,null,2)+'\n');
console.log(JSON.stringify(report,null,2));
