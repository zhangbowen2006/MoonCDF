import {createInterface} from 'node:readline';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from '../generated/sdk/client.mjs';
const backend=process.argv[2]??'js';
const engine=await createMoonCDF({backend,wasmBytes:readFileSync(new URL('../generated/sdk/mooncdf.wasm',import.meta.url))});
for await(const line of createInterface({input:process.stdin,crlfDelay:Infinity})) {
  try {
    let result=engine.request(JSON.parse(line));
    if(result instanceof Uint8Array) result={file:Buffer.from(result).toString('base64')};
    console.log(JSON.stringify({ok:true,result}));
  } catch(error) {console.log(JSON.stringify({ok:false,error:{code:error.code,message:error.message}}));}
}
