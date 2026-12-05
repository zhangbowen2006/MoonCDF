"""Replay missing/damaged license payloads against the actual distribution gate."""
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
(root / 'generated').mkdir(exist_ok=True)
report_path = root / 'generated/license-gate-report.json'
report_path.write_text(json.dumps({'status': 'incomplete', 'reason': 'license gate replay started'}) + '\n', encoding='utf-8')

def record_failure(error_type, error, traceback):
    try:
        report_path.write_text(json.dumps({'status': 'failed', 'error_type': error_type.__name__,
                                          'message': str(error)}) + '\n', encoding='utf-8')
    finally:
        sys.__excepthook__(error_type, error, traceback)

sys.excepthook = record_failure
folder = Path(tempfile.mkdtemp(prefix='license-gate-', dir=root / 'generated'))
for name in ['LICENSE', 'NOTICE']:
    shutil.copyfile(root / name, folder / name)
shutil.copytree(root / 'docs/licenses', folder / 'docs/licenses')
for runtime in ['sdk', 'web']:
    destination = folder / 'generated' / runtime
    destination.mkdir(parents=True)
    for name in ['LICENSE', 'NOTICE']:
        shutil.copyfile(root / 'generated' / runtime / name, destination / name)
    shutil.copytree(root / 'generated' / runtime / 'licenses', destination / 'licenses')

def check(label, accepted):
    result = subprocess.run([sys.executable, str(root / 'scripts/verify-distribution-licenses.py'),
                             '--root', str(folder)], capture_output=True, text=True)
    assert (result.returncode == 0) == accepted, (label, result.stdout, result.stderr)
    return {'case': label, 'expected_accept': accepted, 'passed': True}

results = [check('complete actual payload', True)]
notice = folder / 'generated/sdk/licenses/MoonBit-core-NOTICE.txt'
saved = notice.read_bytes()
notice.unlink()
results.append(check('original defect: missing SDK core NOTICE', False))
notice.write_bytes(saved)
web_notice = folder / 'generated/web/licenses/MoonBit-core-NOTICE.txt'
web_notice.write_bytes(saved + b'altered\n')
results.append(check('damaged workbench core NOTICE', False))
web_notice.write_bytes(saved)
apache = folder / 'generated/sdk/licenses/Apache-2.0.txt'
apache_saved = apache.read_bytes()
apache.unlink()
results.append(check('missing dependency license', False))
apache.write_bytes(apache_saved)
results.append(check('restored payload', True))
report = {'status': 'passed', 'passed': len(results), 'failed': 0, 'checks': results}
report_path.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
print(json.dumps(report))
