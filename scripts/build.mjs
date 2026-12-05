import {spawnSync} from 'node:child_process';
import {mkdirSync, copyFileSync, readFileSync, writeFileSync, cpSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {createHash} from 'node:crypto';

const root=fileURLToPath(new URL('../',import.meta.url));
const version=readFileSync(path.join(root,'moon.mod'),'utf8').match(/^version\s*=\s*"([^"]+)"/m)[1];
if(JSON.parse(readFileSync(path.join(root,'package.json'),'utf8')).version!==version) throw Error('MoonBit and host versions differ');
if(!readFileSync(path.join(root,'sdk/cli.mjs'),'utf8').includes(`MoonCDF ${version} —`)) throw Error('CLI and module versions differ');
const versionPlaceholder='__MOONCDF_VERSION__';
const htmlTemplate=readFileSync(path.join(root,'web/index.html'),'utf8');
if(htmlTemplate.split(versionPlaceholder).length!==2) throw Error('Workbench HTML must contain exactly one version placeholder');
const notice=readFileSync(path.join(root,'docs/licenses/MoonBit-core-NOTICE.txt'));
const noticeInfo=JSON.parse(readFileSync(path.join(root,'docs/licenses/MoonBit-core-NOTICE.json'),'utf8'));
if(notice.length!==noticeInfo.bytes || createHash('sha256').update(notice).digest('hex')!==noticeInfo.sha256) throw Error('Retained MoonBit core NOTICE differs from the documented toolchain original');
for(const target of ['js','wasm-gc']) {
  const result=spawnSync('moon',['build','--release','--target',target,'--deny-warn'],{cwd:root,stdio:'inherit'});
  if(result.error || result.status!==0) throw result.error ?? Error(`MoonBit ${target} build failed`);
}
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
for(const file of ['app.mjs','worker.mjs','style.css']) {
  copyFileSync(path.join(root,'web',file),path.join(root,'generated/web',file));
}
const htmlOutput=path.join(root,'generated/web/index.html');
writeFileSync(htmlOutput,htmlTemplate.replace(versionPlaceholder,version));
const generatedHtml=readFileSync(htmlOutput,'utf8');
if(generatedHtml.includes(versionPlaceholder) || generatedHtml.match(/<span id="version">([^<]+)<\/span>/)?.[1]!==version) throw Error('Generated workbench version differs from the module manifest');
console.log(`MoonCDF ${version}: generated/sdk and generated/web`);
