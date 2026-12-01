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
if(JSON.parse(readFileSync(path.join(root,'package.json'),'utf8')).version!==version) throw Error('MoonBit and host versions differ');
const revision=spawnSync('git',['rev-parse','HEAD'],{cwd:root,encoding:'utf8'});
const status=spawnSync('git',['status','--porcelain'],{cwd:root,encoding:'utf8'});
const sourceCommit=revision.status===0?revision.stdout.trim():null;
const sourceDirty=status.status===0?status.stdout.trim().length>0:null;
for(const destination of ['generated/sdk','generated/web']) {
  const output=path.join(root,destination);
  mkdirSync(output,{recursive:true});
  for(const file of ['client.mjs','client.d.mts']) copyFileSync(path.join(root,'sdk',file),path.join(output,file));
  copyFileSync(path.join(root,'_build/js/release/build/bridge/bridge.js'),path.join(output,'bridge.js'));
  copyFileSync(path.join(root,'_build/wasm-gc/release/build/bridge/bridge.wasm'),path.join(output,'mooncdf.wasm'));
  for(const file of ['LICENSE','NOTICE']) copyFileSync(path.join(root,file),path.join(output,file));
  cpSync(path.join(root,'docs/licenses'),path.join(output,'licenses'),{recursive:true});
  writeFileSync(path.join(output,'build-info.json'),JSON.stringify({version,targets:['js','wasm-gc'],source_commit:sourceCommit,source_dirty:sourceDirty,local:true},null,2)+'\n');
}
copyFileSync(path.join(root,'sdk/cli.mjs'),path.join(root,'generated/sdk/cli.mjs'));
for(const file of ['index.html','app.mjs','worker.mjs','style.css']) {
  copyFileSync(path.join(root,'web',file),path.join(root,'generated/web',file));
}
console.log(`MoonCDF ${version}: generated/sdk and generated/web`);
