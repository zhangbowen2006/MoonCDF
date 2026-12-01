"""Bundle the clean local source and tested self-authored runtime artifacts only."""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import zipfile

ROOT=Path(__file__).resolve().parents[1]
def git(*args):
    return subprocess.check_output(['git',*args],cwd=ROOT,text=True,encoding='utf-8').strip()
assert not git('status','--porcelain'),'commit actual source changes before producing the archive'
version=re.search(r'^version\s*=\s*"([^"]+)"',(ROOT/'moon.mod').read_text(),re.M)[1]
revision=git('rev-parse','HEAD')
files=[ROOT/name for name in git('ls-files').splitlines()]
for folder in ['generated/sdk','generated/web','generated/examples']:
    files.extend(path for path in (ROOT/folder).rglob('*') if path.is_file())
for folder in ['generated/sdk','generated/web']:
    info=json.loads((ROOT/folder/'build-info.json').read_text())
    assert info['source_commit']==revision and info['source_dirty'] is False,'rebuild runtime after the final commit'
for path in files:
    assert path.resolve().is_relative_to(ROOT.resolve())
    assert not set(path.relative_to(ROOT).parts)&{'.git','.mooncakes','node_modules','public-sample','venv'}
folder=ROOT/'generated/dist'
folder.mkdir(parents=True,exist_ok=True)
archive=folder/f'MoonCDF-{version}-local.zip'
manifest={'version':version,'source_commit':revision,'local_only':True,'published':False,'files':[]}
with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9) as package:
    for path in sorted(set(files)):
        relative=path.relative_to(ROOT).as_posix()
        content=path.read_bytes()
        package.writestr(relative,content)
        manifest['files'].append({'path':relative,'sha256':hashlib.sha256(content).hexdigest()})
    package.writestr('LOCAL-RELEASE.json',json.dumps(manifest,indent=2)+'\n')
manifest['archive_sha256']=hashlib.sha256(archive.read_bytes()).hexdigest()
manifest['archive_bytes']=archive.stat().st_size
(folder/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
print(json.dumps({'archive':str(archive),'bytes':manifest['archive_bytes'],'sha256':manifest['archive_sha256'],'source_commit':revision,'published':False}))
