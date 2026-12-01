import {spawnSync} from 'node:child_process';
import {mkdirSync, copyFileSync, readFileSync, writeFileSync, cpSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

const root=fileURLToPath(new URL('../',import.meta.url));
for(const target of ['js','wasm-gc']) {
  const result=spawnSync('moon',['build','--release','--target',target,'--deny-warn'],{cwd:root,stdio:'inherit'});
  if(result.error || result.status!==0) throw result.error ?? Error(`MoonBit ${target} build failed`);
}
const version=readFileSync(path.join(root,'moon.mod'),'utf8').match(/^version\s*=\s*"([^"]+)"/m)[1];
for(const destination of ['generated/sdk','generated/web']) {
  const output=path.join(root,destination);
  mkdirSync(output,{recursive:true});
  for(const file of ['client.mjs','client.d.mts']) copyFileSync(path.join(root,'sdk',file),path.join(output,file));
  copyFileSync(path.join(root,'_build/js/release/build/bridge/bridge.js'),path.join(output,'bridge.js'));
  copyFileSync(path.join(root,'_build/wasm-gc/release/build/bridge/bridge.wasm'),path.join(output,'mooncdf.wasm'));
  for(const file of ['LICENSE','NOTICE']) copyFileSync(path.join(root,file),path.join(output,file));
  cpSync(path.join(root,'docs/licenses'),path.join(output,'licenses'),{recursive:true});
  writeFileSync(path.join(output,'build-info.json'),JSON.stringify({version,targets:['js','wasm-gc'],local:true},null,2)+'\n');
}
copyFileSync(path.join(root,'sdk/cli.mjs'),path.join(root,'generated/sdk/cli.mjs'));
for(const file of ['index.html','app.mjs','worker.mjs','style.css']) {
  copyFileSync(path.join(root,'web',file),path.join(root,'generated/web',file));
}
console.log(`MoonCDF ${version}: generated/sdk and generated/web`);
