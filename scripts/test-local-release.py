"""Verify the current local archive and execute its extracted SDK independently."""
from pathlib import Path
import hashlib
import json
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
distribution = ROOT / 'generated/dist'
distribution.mkdir(parents=True, exist_ok=True)
report_path = distribution / 'verification.json'
report_path.write_text(json.dumps({'status': 'incomplete', 'reason': 'archive verification started'}) + '\n', encoding='utf-8')

def record_failure(error_type, error, traceback):
    try:
        report_path.write_text(json.dumps({'status': 'failed', 'error_type': error_type.__name__,
                                          'message': str(error)}) + '\n', encoding='utf-8')
    finally:
        sys.__excepthook__(error_type, error, traceback)

sys.excepthook = record_failure
manifest = json.loads((distribution / 'manifest.json').read_text(encoding='utf-8'))
archive = distribution / f'MoonCDF-{manifest["version"]}-local.zip'
assert hashlib.sha256(archive.read_bytes()).hexdigest() == manifest['archive_sha256']
parent = ROOT / 'generated/distribution-tests'
parent.mkdir(parents=True, exist_ok=True)
folder = Path(tempfile.mkdtemp(prefix='extracted-', dir=parent))
with zipfile.ZipFile(archive) as package:
    for name in package.namelist():
        assert (folder / name).resolve().is_relative_to(folder.resolve()), name
    package.extractall(folder)
embedded = json.loads((folder / 'LOCAL-RELEASE.json').read_text(encoding='utf-8'))
assert embedded['source_commit'] == manifest['source_commit']
for item in embedded['files']:
    assert hashlib.sha256((folder / item['path']).read_bytes()).hexdigest() == item['sha256'], item['path']
for runtime in ['sdk', 'web']:
    info = json.loads((folder / 'generated' / runtime / 'build-info.json').read_text())
    assert info['version'] == manifest['version']
    assert info['source_commit'] == manifest['source_commit']
    assert info['source_dirty'] is False
subprocess.run([sys.executable, str(folder / 'scripts/verify-distribution-licenses.py'),
                '--root', str(folder)], check=True)
program = '''
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createMoonCDF} from './generated/sdk/client.mjs';
import {climateDocument} from './examples/data.mjs';
const expectedVersion=JSON.parse(readFileSync('generated/web/build-info.json','utf8')).version;
assert.ok(readFileSync('generated/web/index.html','utf8').includes(`<span id="version">${expectedVersion}</span>`));
for(const backend of ['js','wasm-gc']) {
  const engine=await createMoonCDF({backend,wasmBytes:readFileSync('generated/sdk/mooncdf.wasm')});
  const original=engine.encode(climateDocument());
  assert.deepEqual(engine.read(original,'temperature',{start:[0,1,1],count:[1,2,2],physical:true}).values,[null,46,49,50]);
  assert.throws(()=>engine.replace(original,'temperature',[NaN],{start:[0,0,0],count:[1,1,1],physical:true}),error=>error.code==='INVALID');
  assert.equal(engine.read(original,'temperature').values[0],'400');
  const attrs=[{name:'_FillValue',dtype:'i2',values:[-999]}];
  const validity=engine.encode({format:'CDF-2',dimensions:[{name:'x',length:3}],variables:[{name:'v',dtype:'i2',dimensions:['x'],values:[-1000,-999,-998],attributes:attrs}]});
  assert.deepEqual(engine.read(validity,'v',{physical:true}).values,[null,null,-998]);
  assert.equal(engine.scan(validity,'v',1).mean,-998);
  const conflict=engine.variableAttributes(validity,'v',[{name:'valid_range',dtype:'i2',values:[-1000,100]},{name:'valid_max',dtype:'i2',values:[10]}]);
  assert.throws(()=>engine.read(conflict,'v',{physical:true}),error=>error.code==='INVALID');
  for(const scale of [1e-200,1e200]) {
    const bytes=engine.encode({format:'CDF-2',dimensions:[{name:'x',length:2}],variables:[{name:'v',dtype:'f8',dimensions:['x'],values:[scale,-scale],attributes:[{name:'valid_range',dtype:'f8',values:[-Number.MAX_VALUE,Number.MAX_VALUE]}]}]});
    assert.ok(Math.abs(engine.stats(bytes,'v').summary.population_stddev/scale-1)<1e-14);
    assert.ok(Math.abs(engine.scan(bytes,'v',1).population_stddev/scale-1)<1e-14);
  }
  console.log(backend+': extracted SDK and missing-value regression passed');
}
'''
subprocess.run(['node', '--input-type=module', '-e', program], cwd=folder, check=True)
report = {'status': 'passed', 'version': manifest['version'], 'archive': archive.name,
          'archive_sha256': manifest['archive_sha256'],
          'source_commit': manifest['source_commit'], 'integrity_verified': True,
          'checked_files': len(embedded['files']), 'executed_backends': ['js', 'wasm-gc'],
          'nonfinite_input_regression_verified': True, 'extreme_moments_verified': True,
          'cf_validity_regressions_verified': True, 'workbench_version_verified': True,
          'upstream_core_notice_verified': True, 'published': False}
report_path.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
print(json.dumps(report))
