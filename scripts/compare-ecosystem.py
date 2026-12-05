"""Compare pinned libraries on identical NetCDF-C inputs; no performance claims.

Prepare fixtures with scripts/generate-reference-tests.py and build the SDK with
node scripts/build.mjs. The default tests a freshly packaged local candidate;
--registry installs the exact manifest version without a local source override.
Public CCSM data is optional and is never included in distribution artifacts.
"""
from pathlib import Path, PurePosixPath
import argparse
import base64
from datetime import datetime, timezone
import hashlib
import io
import json
import os
import platform
import re
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

ROOT = Path(__file__).resolve().parents[1]
PARENT = ROOT / 'generated/ecosystem-comparison'
CF_MODULE = 'hrwqe/cf_ocean'
CF_VERSION = '0.1.4'
NPM_PACKAGES = [('netcdfjs', '4.0.0'), ('iobuffer', '6.0.1')]
PUBLIC_URL = 'https://archive.unidata.ucar.edu/software/netcdf/examples/sresa1b_ncar_ccsm3-example.nc'
PUBLIC_SHA = '2c2047ee329654f3bebf0a4b0d99eada50f1183728a3c7c129b0bc50d404511b'


class IncompleteComparison(RuntimeError):
    """The required input, environment, identity or network is unavailable."""


class FailedComparison(RuntimeError):
    """An executed check failed, rather than simply lacking evidence."""


def now():
    return datetime.now(timezone.utc).isoformat()


def save_report(report, output, starting=False):
    destination = output / 'report.json'
    temporary = output / 'report.tmp'
    temporary.write_text(json.dumps(report, indent=2), encoding='utf-8')
    temporary.replace(destination)
    latest = PARENT / 'latest.json'
    # An older, slower process must not overwrite a newer attempt's pointer.
    if starting or (latest.exists() and json.loads(latest.read_text())['report'] == str(destination)):
        pointer = {'report': str(destination), 'status': report['status'],
                   'started_at': report['started_at']}
        pending = PARENT / ('latest-' + output.name + '.tmp')
        pending.write_text(json.dumps(pointer), encoding='utf-8')
        pending.replace(latest)


def git_state(log):
    state = {'head': None, 'dirty': None, 'root': None, 'project_root_matches': False}
    try:
        for key, args in [('head', ['rev-parse', 'HEAD']),
                          ('dirty', ['status', '--porcelain']),
                          ('root', ['rev-parse', '--show-toplevel'])]:
            command = ['git', *args]
            result = subprocess.run(command, cwd=ROOT, capture_output=True, text=True,
                                    encoding='utf-8', errors='replace', timeout=30)
            log.append({'command': command, 'cwd': str(ROOT), 'exit_code': result.returncode,
                        'output': result.stdout + result.stderr, 'purpose': 'source identity'})
            if result.returncode:
                return state
            state[key] = bool(result.stdout.strip()) if key == 'dirty' else result.stdout.strip()
        state['project_root_matches'] = Path(state['root']).resolve() == ROOT.resolve()
    except (OSError, subprocess.TimeoutExpired) as error:
        state['error'] = type(error).__name__ + ': ' + str(error)
    return state


def run(args, cwd, log):
    entry = {'command': args, 'cwd': str(cwd), 'exit_code': None, 'status': 'running'}
    log.append(entry)
    try:
        result = subprocess.run(args, cwd=cwd, capture_output=True, text=True,
                                encoding='utf-8', errors='replace', timeout=240)
    except (OSError, subprocess.TimeoutExpired) as error:
        entry.update({'status': 'incomplete', 'error': type(error).__name__ + ': ' + str(error)})
        for stream in ['stdout', 'stderr']:
            value = getattr(error, stream, None)
            if value:
                entry[stream] = value.decode('utf-8', errors='replace') if isinstance(value, bytes) else value
        raise IncompleteComparison('cannot complete command: ' + ' '.join(args)) from error
    output = result.stdout + result.stderr
    entry.update({'exit_code': result.returncode, 'output': output,
                  'status': 'passed' if result.returncode == 0 else 'failed'})
    if result.returncode:
        print(output, file=sys.stderr)
        network_errors = ['could not resolve', 'connection reset', 'connection refused',
                          'network is unreachable', 'error sending request',
                          'failed to download', 'timed out', 'tls handshake']
        if any(message in output.lower() for message in network_errors):
            entry['status'] = 'incomplete'
            raise IncompleteComparison('command could not complete because of network access: ' + ' '.join(args))
        raise FailedComparison('command returned a nonzero exit code: ' + ' '.join(args))
    return output


def fetch(url, limit):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(url, timeout=30) as response:
                content = response.read(limit + 1)
            if len(content) > limit:
                raise RuntimeError('download exceeds comparison budget: ' + url)
            return content
        except (urllib.error.URLError, TimeoutError) as error:
            if attempt == 2:
                raise IncompleteComparison('network unavailable for ' + url + ': ' + str(error)) from error
            time.sleep(1)


def npm_package(name, version, output):
    metadata_url = f'https://registry.npmjs.org/{name}/{version}'
    metadata = json.loads(fetch(metadata_url, 2 * 1024 * 1024))
    assert metadata['name'] == name and metadata['version'] == version
    content = fetch(metadata['dist']['tarball'], 16 * 1024 * 1024)
    integrity = metadata['dist']['integrity']
    algorithm, expected = integrity.split('-', 1)
    assert base64.b64encode(hashlib.new(algorithm, content).digest()).decode() == expected
    target = output / 'node_modules' / name
    target.mkdir(parents=True)
    with tarfile.open(fileobj=io.BytesIO(content), mode='r:gz') as archive:
        members = archive.getmembers()
        assert sum(item.size for item in members) <= 32 * 1024 * 1024
        for item in members:
            parts = PurePosixPath(item.name).parts
            assert parts and parts[0] == 'package' and '..' not in parts
            destination = target.joinpath(*parts[1:])
            assert destination.resolve().is_relative_to(target.resolve())
            assert not item.issym() and not item.islnk()
            if item.isdir():
                destination.mkdir(parents=True, exist_ok=True)
            elif item.isfile():
                destination.parent.mkdir(parents=True, exist_ok=True)
                destination.write_bytes(archive.extractfile(item).read())
            else:
                raise RuntimeError('unsupported tar member: ' + item.name)
    assert any(path.name.lower().startswith('license') for path in target.iterdir()), name
    packaged = json.loads((target / 'package.json').read_text(encoding='utf-8'))
    assert packaged['name'] == name and packaged['version'] == version
    return {'name': name, 'version': version, 'metadata_url': metadata_url,
            'tarball': metadata['dist']['tarball'], 'integrity': integrity,
            'integrity_verified': True, 'license': metadata.get('license'),
            'dependencies': metadata.get('dependencies', {})}


def literal(number):
    text = repr(float(number))
    if 'e' in text and '.' not in text.split('e')[0]:
        text = text.replace('e', '.0e', 1)
    return text


def comparison_tests(cases):
    tests = []
    for name in ['cdf1-fixed', 'cdf2-fixed']:
        case = cases[name]
        data = Path(case['path']).read_bytes()
        encoded = 'b"' + ''.join('\\x%02x' % value for value in data) + '"'
        values = ', '.join(literal(value) for value in case['variables']['double']['values'])
        own = ', '.join('@cdf.Real(' + literal(value) + ')' for value in case['variables']['double']['values'])
        tests.append(f'''test "{name}: same independently encoded doubles" {{
  let bytes = {encoded}
  assert_eq(@cdf.open_bytes(bytes).values("double"), [{own}])
  let input = Array::makei(bytes.length(), i => bytes[i])
  match @ocean.parse_nc_header(@ocean.ByteBuffer::new(input)) {{
    Some(header) => match @ocean.read_nc_variable(input, header, "double") {{
      Some((actual, diagnostics)) => {{ assert_eq(actual, [{values}]); assert_eq(diagnostics.length(), 0) }}
      None => fail("cf_ocean did not read the baseline variable")
    }}
    None => fail("cf_ocean did not read the baseline header")
  }}
}}''')
    case = cases['cdf5-fixed']
    encoded = 'b"' + ''.join('\\x%02x' % value for value in Path(case['path']).read_bytes()) + '"'
    values = ', '.join('@cdf.Unsigned(' + value + 'UL)' for value in case['variables']['uint64']['values'])
    tests.append(f'''test "CDF5: pinned cf_ocean scope and MoonCDF exact UInt64" {{
  let bytes = {encoded}
  assert_eq(@cdf.open_bytes(bytes).values("uint64"), [{values}])
  let input = Array::makei(bytes.length(), i => bytes[i])
  assert_true(@ocean.parse_nc_header(@ocean.ByteBuffer::new(input)) is None)
}}''')
    return '\n\n'.join(tests) + '\n'


def perform(args, output, log, report):
    report['phase'] = 'prerequisites and source identity'
    report['git'] = git_state(log)
    manifest = (ROOT / 'moon.mod').read_text(encoding='utf-8')
    module = re.search(r'^name\s*=\s*"([^"]+)"', manifest, re.M)[1]
    version = re.search(r'^version\s*=\s*"([^"]+)"', manifest, re.M)[1]
    report.update({'module': module, 'version': version})
    sdk_manifest = ROOT / 'generated/sdk/build-info.json'
    build_info = json.loads(sdk_manifest.read_text()) if sdk_manifest.is_file() else None
    report['sdk_source'] = {'kind': 'checkout-built JS/Wasm GC SDK, not a registry SDK artifact',
                            'build_info': build_info}
    reference = ROOT / 'generated/reference'
    if not (reference / 'manifest.json').is_file():
        raise IncompleteComparison('missing reference input: first run python scripts/generate-reference-tests.py')
    if build_info is None or build_info.get('version') != version:
        raise IncompleteComparison('missing or wrong-version SDK: run node scripts/build.mjs')
    exact_identity = (report['git']['head'] is not None
                      and report['git']['project_root_matches']
                      and report['git']['dirty'] is False
                      and build_info.get('source_commit') == report['git']['head']
                      and build_info.get('source_dirty') is False)
    report['exact_source_identity_verified'] = exact_identity
    report['release_evidence'] = args.registry and exact_identity
    report['evidence_note'] = ('Registry evidence requires a clean checkout and matching clean SDK build.'
                               if args.registry else 'Local development comparison only; not evidence of an exact published release.')
    if args.registry and not exact_identity:
        raise IncompleteComparison('--registry requires a clean project checkout, SDK source_commit == current Git HEAD, and SDK source_dirty == false')
    for filename in ['client.mjs', 'bridge.js', 'mooncdf.wasm']:
        if not (ROOT / 'generated/sdk' / filename).is_file():
            raise IncompleteComparison('missing SDK artifact: ' + filename)
    report['phase'] = 'independent reference environment'
    import netCDF4
    import numpy as np
    inputs = json.loads((reference / 'manifest.json').read_text())
    cases = {}
    for case in inputs['cases']:
        if case['name'] in ['cdf1-fixed', 'cdf2-fixed', 'cdf5-fixed']:
            item = {**case, 'path': str(reference / case['file'])}
            assert hashlib.sha256(Path(item['path']).read_bytes()).hexdigest() == item['sha256']
            cases[item['name']] = item
    if len(cases) != 3:
        raise IncompleteComparison('reference manifest must provide cdf1-fixed, cdf2-fixed and cdf5-fixed')
    report['phase'] = 'MoonBit public API comparison'
    consumer = output / 'consumer'
    consumer.mkdir()
    consumer_manifest = consumer / 'moon.mod'
    if args.registry:
        for ancestor in [consumer, *consumer.parents]:
            assert not any((ancestor / name).exists() for name in ['moon.work', 'moon.work.json']), ancestor
        consumer_manifest.write_text('name = "mooncdf_ecosystem/consumer"\n', encoding='utf-8')
        run(['moon', 'add', f'{module}@{version}'], consumer, log)
        run(['moon', 'add', f'{CF_MODULE}@{CF_VERSION}', '--no-update'], consumer, log)
    else:
        run(['moon', 'package'], ROOT, log)
        archive = ROOT / '_build/publish' / (module.replace('/', '-') + '-' + version + '.zip')
        source = output / 'source'
        source.mkdir()
        with zipfile.ZipFile(archive) as package:
            for name in package.namelist():
                destination = source / name
                assert destination.resolve().is_relative_to(source.resolve()), name
            package.extractall(source)
        (output / 'moon.work').write_text('members = ["source", "consumer"]\n', encoding='utf-8')
        consumer_manifest.write_text(f'name = "mooncdf_ecosystem/consumer"\nimport {{ "{module}@{version}", "{CF_MODULE}@{CF_VERSION}" }}\n', encoding='utf-8')
    (consumer / 'moon.pkg').write_text(f'import {{ "{module}" @cdf, "{CF_MODULE}/src/binary" @ocean }} for "test"\n', encoding='utf-8')
    (consumer / 'comparison_test.mbt').write_text(comparison_tests(cases), encoding='utf-8')
    run(['moon', 'fmt'], consumer, log)
    targets = ['js', 'wasm', 'wasm-gc'] + (['native'] if sys.platform == 'linux' else [])
    checks = []
    for target in targets:
        text = run(['moon', 'test', '--target', target, '--deny-warn', '-p', 'mooncdf_ecosystem/consumer'], consumer, log)
        assert 'Total tests: 3, passed: 3, failed: 0' in text
        checks.append({'target': target, 'passed': 3, 'failed': 0})
        report['moonbit_checks'] = checks
    if args.registry:
        installed = (consumer / '.mooncakes' / module / 'moon.mod').read_text()
        assert re.search(r'^version\s*=\s*"([^"]+)"', installed, re.M)[1] == version
    dependency_root = (consumer if args.registry else output) / '.mooncakes'
    cf_manifest = (dependency_root / CF_MODULE / 'moon.mod').read_text(encoding='utf-8')
    assert re.search(r'^version\s*=\s*"([^"]+)"', cf_manifest, re.M)[1] == CF_VERSION
    assert (dependency_root / CF_MODULE / 'LICENSE').is_file()
    report['phase'] = 'pinned npm downloads and optional public sample'
    npm = []
    report['npm_packages'] = npm
    for name, pinned in NPM_PACKAGES:
        npm.append(npm_package(name, pinned, output))
    public = None
    if args.public_sample:
        public_file = output / 'ccsm.nc'
        content = fetch(PUBLIC_URL, 8 * 1024 * 1024)
        assert hashlib.sha256(content).hexdigest() == PUBLIC_SHA
        public_file.write_bytes(content)
        public = {'path': str(public_file), 'source': PUBLIC_URL, 'sha256': PUBLIC_SHA}
    job = {'root': str(ROOT), 'output': str(output), 'inputs': cases, 'public_sample': public,
           'version': version, 'source_commit': build_info['source_commit'], 'build_info': build_info}
    job_file = output / 'job.json'
    job_file.write_text(json.dumps(job, indent=2), encoding='utf-8')
    report['phase'] = 'Node public API comparison'
    run(['node', str(ROOT / 'scripts/comparison/node.mjs'), str(job_file)], ROOT, log)
    node_report = json.loads((output / 'node-report.json').read_text())
    report['node'] = node_report
    report['phase'] = 'independent NetCDF-C output validation'
    independent = []
    report['independent_rewrite_checks'] = independent
    for backend in ['js', 'wasm-gc']:
        with netCDF4.Dataset(output / f'rewrite-{backend}-cdf5.nc') as dataset:
            dataset.set_auto_maskandscale(False)
            assert dataset['uint64'].dtype == np.dtype('u8')
            assert dataset['uint64'][:].tolist() == [int(value) for value in cases['cdf5-fixed']['variables']['uint64']['values']]
            assert dataset['double'][:].tolist() == [-0.125, 0, 99.25]
        independent.append({'backend': backend, 'exact_uint64_and_edit_confirmed': True})
    report.update({'module': module, 'version': version, 'source_commit': build_info['source_commit'],
              'source': 'published registry' if args.registry else 'local packaged candidate with explicit workspace source',
              'local_source_override': not args.registry, 'platform': platform.platform(),
              'sdk_source': {'kind': 'checkout-built JS/Wasm GC SDK, not a registry SDK artifact',
                             'build_info': build_info},
              'toolchain': run(['moon', 'version', '--all'], ROOT, log).strip(),
              'cf_ocean': {'version': CF_VERSION, 'cdf1_cdf2': 'same tested doubles',
                           'cdf5': 'pinned parser returns None; not counted as CDF5 support'},
              'moonbit_checks': checks, 'npm_packages': npm, 'node': node_report,
              'independent_rewrite_checks': independent,
              'NetCDF_C': netCDF4.__netcdf4libversion__,
              'inputs': [{key: value for key, value in item.items() if key != 'variables'} for item in cases.values()],
              'public_sample': public, 'scope': 'fixed-version same-input correctness comparison; no size, timing or complete-conformance claim',
              'commands': log})
    return {'version': version, 'source': report['source'], 'moonbit': checks,
            'node_passed': node_report['passed'], 'independent_rewrites': len(independent)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--registry', action='store_true')
    parser.add_argument('--public-sample', action='store_true', help='Also compare the hash-pinned public CCSM file')
    args = parser.parse_args()
    PARENT.mkdir(parents=True, exist_ok=True)
    output = Path(tempfile.mkdtemp(prefix='registry-' if args.registry else 'local-', dir=PARENT))
    log = []
    report = {'status': 'incomplete', 'started_at': now(), 'phase': 'starting',
              'mode': 'registry' if args.registry else 'local', 'commands': log,
              'public_sample_requested': args.public_sample}
    save_report(report, output, starting=True)
    exit_code = 2
    try:
        summary = perform(args, output, log, report)
        report.update({'status': 'passed', 'phase': 'complete'})
        exit_code = 0
    except Exception as error:
        status = 'failed' if isinstance(error, (AssertionError, FailedComparison)) else 'incomplete'
        report.update({'status': status, 'error': {'type': type(error).__name__, 'message': str(error)}})
        summary = {'error': report['error'], 'phase': report['phase']}
        exit_code = 1 if status == 'failed' else 2
    finally:
        report['finished_at'] = now()
        save_report(report, output)
    print(json.dumps({**summary, 'status': report['status'], 'report': str(output / 'report.json')}))
    return exit_code


if __name__ == '__main__':
    sys.exit(main())
