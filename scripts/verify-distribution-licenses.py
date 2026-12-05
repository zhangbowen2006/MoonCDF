"""Check the actual SDK/Web license payload against the retained upstream NOTICE."""
from pathlib import Path
import argparse
import hashlib
import json

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--root', type=Path, default=Path(__file__).resolve().parents[1])
args = parser.parse_args()
root = args.root.resolve()
licenses = root / 'docs/licenses'
metadata = json.loads((licenses / 'MoonBit-core-NOTICE.json').read_text(encoding='utf-8'))
original = (licenses / 'MoonBit-core-NOTICE.txt').read_bytes()
assert len(original) == metadata['bytes'], 'upstream NOTICE byte count differs'
assert hashlib.sha256(original).hexdigest() == metadata['sha256'], 'upstream NOTICE checksum differs'
checks = []
for runtime in ['sdk', 'web']:
    artifact = root / 'generated' / runtime
    for name in ['LICENSE', 'NOTICE']:
        assert (artifact / name).read_bytes() == (root / name).read_bytes(), f'{runtime}/{name}'
    for name in ['Apache-2.0.txt', 'Unicode-License.txt', 'DEPENDENCIES.txt',
                 'MoonBit-core-NOTICE.txt', 'MoonBit-core-NOTICE.json']:
        assert (artifact / 'licenses' / name).read_bytes() == (licenses / name).read_bytes(), f'{runtime}/licenses/{name}'
    checks.append({'runtime': runtime, 'complete_notice_retained': True})
print(json.dumps({'core_version': metadata['version'], 'notice_sha256': metadata['sha256'],
                  'notice_bytes': len(original), 'artifacts': checks}))
