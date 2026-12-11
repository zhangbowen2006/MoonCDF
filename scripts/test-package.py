"""Consume an exact local archive or published registry module; never publish."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MODULE = 'zhangbowen2006/mooncdf'
CORE_NOTICE = 'docs/licenses/MoonBit-core-NOTICE.txt'
CORE_NOTICE_SHA256 = 'a20a618afc132a32e340f567fc2fb4296cfbefda7284422b6085afcd394e478d'
LICENSE_FILES = ['LICENSE', 'NOTICE', 'docs/licenses/DEPENDENCIES.txt',
                 'docs/licenses/Apache-2.0.txt', 'docs/licenses/Unicode-License.txt']
PRIVATE_PARTS = {'.git', '.mooncakes', '_build', 'target', '__pycache__',
                 'generated', 'node_modules', 'tests', 'web', 'sdk'}


def manifest_version(text):
    return re.search(r'^version\s*=\s*"([^"]+)"', text, re.M)[1]


def inspect_licenses(source, require_core_notice):
    records = []
    for name in LICENSE_FILES + ([CORE_NOTICE] if require_core_notice else []):
        path = source / name
        assert path.is_file(), f'missing distribution license material: {name}'
        data = path.read_bytes()
        records.append({'path': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    if require_core_notice:
        assert hashlib.sha256((source / CORE_NOTICE).read_bytes()).hexdigest() == CORE_NOTICE_SHA256, 'MoonBit core NOTICE differs from the declared fixed toolchain'
    return records


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--registry', action='store_true', help='Install the exact version from Mooncakes without local workspace overrides')
parser.add_argument('--native', action='store_true', help='Also require Native execution on this host (requires a working system compiler)')
parser.add_argument('--version', help='Explicit historical version to verify; defaults to the current module manifest')
args = parser.parse_args()
current_version = manifest_version((ROOT / 'moon.mod').read_text(encoding='utf-8'))
version = args.version or current_version
assert re.fullmatch(r'\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?', version), 'invalid semantic version'
release_numbers = tuple(int(part) for part in version.split('-', 1)[0].split('+', 1)[0].split('.'))
archive = ROOT / '_build/publish' / f'zhangbowen2006-mooncdf-{version}.zip'
parent = ROOT / 'generated' / ('registry-consumer' if args.registry else 'package-consumer')
parent.mkdir(parents=True, exist_ok=True)
folder = Path(tempfile.mkdtemp(prefix='check-', dir=parent))
source, consumer = folder / 'source', folder / 'consumer'
consumer.mkdir()
commands = []
report_path = parent / 'report.json'


def persist_report(record):
    text = json.dumps(record, indent=2) + '\n'
    (folder / 'report.json').write_text(text, encoding='utf-8')
    report_path.write_text(text, encoding='utf-8')


persist_report({'version': version, 'module': MODULE,
                'source': 'published registry' if args.registry else 'unpublished local archive',
                'status': 'incomplete', 'consumer': str(consumer),
                'reason': 'verification has started but has not completed'})
download_attempts = []


def command(arguments):
    result = subprocess.run(arguments, cwd=consumer, capture_output=True, text=True, encoding='utf-8', errors='replace')
    commands.append({'command': arguments, 'cwd': str(consumer), 'exit_code': result.returncode,
                     'stdout': result.stdout, 'stderr': result.stderr})
    print(result.stdout, end='', flush=True)
    if result.returncode:
        print(result.stderr, file=sys.stderr, flush=True)
        (folder / 'commands.json').write_text(json.dumps(commands, indent=2) + '\n', encoding='utf-8')
        raise RuntimeError(f'command failed: {arguments}')
    return result


def download_archive(url):
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': 'MoonCDF-release-consumer-verification'})
            with urllib.request.urlopen(request, timeout=15) as response:
                data = response.read(64 * 1024 * 1024 + 1)
            download_attempts.append({'attempt': attempt + 1, 'status': 'downloaded'})
            return data
        except (urllib.error.URLError, TimeoutError) as error:
            download_attempts.append({'attempt': attempt + 1, 'status': 'unavailable', 'error_type': type(error).__name__})
            if attempt == 2:
                raise
            time.sleep(2)


try:
    if args.registry:
        for ancestor in [consumer, *consumer.parents]:
            for filename in ['moon.work', 'moon.work.json']:
                assert not (ancestor / filename).exists(), f'registry test must not use a workspace: {ancestor / filename}'
        assert not source.exists()
        (consumer / 'moon.mod').write_text('name = "mooncdf_release/consumer"\n', encoding='utf-8')
        command(['moon', 'add', f'{MODULE}@{version}'])
        installed = consumer / '.mooncakes' / MODULE
        assert manifest_version((installed / 'moon.mod').read_text(encoding='utf-8')) == version, 'resolved version is not the requested exact version'
    else:
        source.mkdir()
        with zipfile.ZipFile(archive) as package:
            names = package.namelist()
            for name in names:
                normalized = name.replace('\\', '/')
                destination = (source / normalized).resolve()
                assert destination.is_relative_to(source.resolve()), name
                assert not set(Path(normalized).parts) & PRIVATE_PARTS, name
                destination.parent.mkdir(parents=True, exist_ok=True)
                if not name.endswith('/'):
                    destination.write_bytes(package.read(name))
        assert manifest_version((source / 'moon.mod').read_text(encoding='utf-8')) == version
        # This mode deliberately consumes the extracted candidate source archive.
        (folder / 'moon.work').write_text('members = ["source", "consumer"]\n', encoding='utf-8')
        (consumer / 'moon.mod').write_text(f'name = "mooncdf_release/consumer"\nimport {{ "{MODULE}@{version}" }}\n', encoding='utf-8')

    imports = [f'"{MODULE}" @cdf']
    if release_numbers >= (0, 1, 8):
        imports.extend([f'"{MODULE}/api" @api', '"moonbitlang/core/json"'])
    (consumer / 'moon.pkg').write_text('import { ' + ', '.join(imports) + ' } for "test"\n', encoding='utf-8')
    template = (ROOT / 'tests/package-consumer.mbt').read_text(encoding='utf-8')
    if release_numbers < (0, 1, 6):
        template = template.split('// 0.1.6 precise reductions and exclusion provenance', 1)[0]
        marker = 'assert_eq(filtered.missing, 1) // total-missing-since-0.1.6'
        assert template.count(marker) == 1, 'review historical 0.1.5 counter adaptation'
        template = template.replace(marker, 'assert_eq(filtered.missing, 0)')
    else:
        template += '\n' + (ROOT / 'tests/numeric-original-cases.mbt').read_text(encoding='utf-8')
        # Run the same independent rational bit vectors on every consumer target,
        # including Native; SDK-only evidence cannot establish Native numerics.
        vectors = json.loads((ROOT / 'tests/fixtures/numeric-oracle.json').read_text(encoding='utf-8'))['cases']
        rows = []
        for vector in vectors:
            values = ','.join(f'Some(0x{bits}UL.reinterpret_as_double())' for bits in vector['inputBits'])
            expected_sum = 'None' if vector['sum'].get('overflow') else f'Some(0x{vector["sum"]["bits"]}UL)'
            rows.append(f'([{values}],0x{vector["mean"]["bits"]}UL,{expected_sum})')
        template += '\n' + '''
test "published numeric vectors match independent rational bits" {
  let cases : Array[(Array[Double?], UInt64, UInt64?)] = [
''' + ',\n'.join(rows) + '''
  ]
  for (values, expected_mean, expected_sum) in cases {
    assert_eq(@cdf.summarize(values).mean.unwrap().reinterpret_as_uint64(), expected_mean)
    let shape = [values.length().to_int64()]
    assert_eq(@cdf.reduce_physical(shape, values, [0], @cdf.Mean).values[0].unwrap().reinterpret_as_uint64(), expected_mean)
    match expected_sum {
      Some(bits) => assert_eq(@cdf.reduce_physical(shape, values, [0], @cdf.Sum).values[0].unwrap().reinterpret_as_uint64(), bits)
      None => assert_true(try { ignore(@cdf.reduce_physical(shape, values, [0], @cdf.Sum)); false } catch { @cdf.Unsupported(_) => true; _ => false })
    }
  }
}
'''
    if release_numbers >= (0, 1, 7):
        template += '''
test "published physical read tests wide integer validity before conversion" {
  let document : @cdf.Document = {
    format: @cdf.Cdf5,
    dimensions: [{ name: "x", length: 3L, unlimited: false }],
    attributes: [],
    variables: [{ name: "v", data_type: @cdf.UInt64, dimensions: [0],
      attributes: [{ name: "valid_range", data_type: @cdf.UInt64, values: [@cdf.Unsigned(0UL), @cdf.Unsigned(100UL)] }],
      values: [@cdf.Unsigned(42UL), @cdf.Unsigned(9223372036854775808UL), @cdf.Unsigned(99UL)] }],
  }
  let dataset = @cdf.open_bytes(@cdf.write_bytes(document))
  let result = dataset.physical_section("v", [0L], [3L])
  assert_eq(result.values, [Some(42.0), None, Some(99.0)])
  assert_eq(result.outside_valid_range, 1)
  assert_eq(dataset.values("v")[1], @cdf.Unsigned(9223372036854775808UL))
}
'''
    # Keep historical-package checks meaningful without applying newly fixed
    # 0.1.4 behavior assertions to immutable older releases.
    if release_numbers < (0, 1, 5):
        template = template.split('// 0.1.5 floating storage and CF validity controls', 1)[0]
    if release_numbers < (0, 1, 4):
        template = template.split('// 0.1.4 CF validity regressions', 1)[0]
    if release_numbers >= (0, 1, 8):
        template += '\n' + (ROOT / 'tests/json-index-consumer.mbt').read_text(encoding='utf-8')
    test_count = len(re.findall(r'^test\s+"', template, re.M))
    expected_count = next(count for first_version, count in [
        ((0, 1, 8), 28), ((0, 1, 7), 26), ((0, 1, 6), 25), ((0, 1, 5), 18), ((0, 1, 4), 17), ((0, 0, 0), 15),
    ] if release_numbers >= first_version)
    assert test_count == expected_count, 'review changed test inventory before accepting new counts'
    (consumer / 'consumer_test.mbt').write_text(template, encoding='utf-8')
    targets = ['js', 'wasm', 'wasm-gc'] + (['native'] if args.native or sys.platform == 'linux' else [])
    checks = []
    for target in targets:
        result = command(['moon', 'test', '--target', target, '--deny-warn', '-p', 'mooncdf_release/consumer'])
        summary = f'Total tests: {test_count}, passed: {test_count}, failed: 0'
        assert summary in result.stdout + result.stderr, 'test runner did not report the full expected inventory'
        checks.append({'target': target, 'passed': test_count, 'failed': 0})

    if args.registry:
        # Older 0.1.2 source packages predate the additional core NOTICE. Their
        # absence of that new file is not an API failure. New releases retain it.
        require_core_notice = release_numbers >= (0, 1, 3)
        licenses = inspect_licenses(installed, require_core_notice)
        moon_home = Path(os.environ.get('MOON_HOME', str(Path.home() / '.moon')))
        index = moon_home / 'registry/index/user' / f'{MODULE}.index'
        entries = [json.loads(line) for line in index.read_text(encoding='utf-8').splitlines() if line.strip()]
        entry = next(item for item in entries if item['version'] == version)
        assert not entry.get('yanked', False), 'published candidate has been yanked'
        url = f'https://download.mooncakes.io/user/{MODULE}/{version}.zip'
        downloaded = download_archive(url)
        assert len(downloaded) <= 64 * 1024 * 1024, 'unexpectedly large source archive'
        checksum = hashlib.sha256(downloaded).hexdigest()
        assert checksum == entry['checksum'], 'public download differs from the registry checksum'
        downloaded_path = folder / 'published-download.zip'
        downloaded_path.write_bytes(downloaded)
        runtime_files = []
        with zipfile.ZipFile(downloaded_path) as package:
            names = [name for name in package.namelist() if not name.endswith('/')]
            installed_names = sorted(path.relative_to(installed).as_posix() for path in installed.rglob('*') if path.is_file())
            assert installed_names == sorted(names), 'installed files do not match the public source archive inventory'
            for name in names:
                assert not set(Path(name).parts) & PRIVATE_PARTS, name
                content = package.read(name)
                assert (installed / name).read_bytes() == content, f'installed file differs from public archive: {name}'
                if name.endswith('.mbt') and not name.endswith(('_test.mbt', '_wbtest.mbt')):
                    if version == current_version:
                        assert (ROOT / name).read_bytes().replace(b'\r\n', b'\n') == content.replace(b'\r\n', b'\n'), f'published runtime differs from current candidate: {name}'
                    runtime_files.append(name)
        report = {'version': version, 'module': MODULE, 'source': 'published registry', 'checks': checks,
                  'consumer': str(consumer), 'local_source_override': False,
                  'installed_manifest': str(installed / 'moon.mod'), 'direct_public_download': url,
                  'direct_download_attempts': download_attempts,
                  'archive_sha256': checksum, 'archive_files': len(names), 'registry_yanked': False,
                  'installed_files_equal_download': True, 'runtime_files': runtime_files,
                  'current_candidate_runtime_compared': version == current_version,
                  'core_notice_required': require_core_notice, 'license_files': licenses}
    else:
        licenses = inspect_licenses(source, True)
        report = {'version': version, 'local_archive': archive.name, 'source': 'unpublished local archive',
                  'files': len(names), 'checks': checks, 'private_and_cache_directories_absent': True,
                  'core_notice_required': True, 'license_files': licenses}

    report['scope'] = f'{test_count} public API workflow/regression tests; not every exported API or full NetCDF conformance'
    report['status'] = 'passed'
    report['commands'] = commands
    persist_report(report)
    print(json.dumps({key: value for key, value in report.items() if key not in ['commands', 'license_files', 'runtime_files']}))
    print('Report: ' + str(report_path))
except (urllib.error.URLError, TimeoutError) as error:
    incomplete = {'version': version, 'module': MODULE, 'status': 'incomplete',
                  'source': 'published registry' if args.registry else 'unpublished local archive',
                  'reason': 'public download could not be verified because the endpoint was unavailable',
                  'error_type': type(error).__name__, 'checks': globals().get('checks', []),
                  'consumer': str(consumer), 'commands': commands, 'direct_download_attempts': download_attempts}
    persist_report(incomplete)
    raise
except Exception as error:
    failed = {'version': version, 'module': MODULE, 'status': 'failed',
              'source': 'published registry' if args.registry else 'unpublished local archive',
              'error_type': type(error).__name__, 'message': str(error),
              'checks': globals().get('checks', []), 'consumer': str(consumer), 'commands': commands}
    persist_report(failed)
    raise
