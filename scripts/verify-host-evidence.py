"""Run the existing verification gates and retain auditable host evidence.

Only explicit tool/version and source-identity commands are recorded as
provenance. The process environment, Git configuration and remotes are never
dumped. Each command keeps its exact argv, stdout, stderr and real exit code.
"""
from pathlib import Path
import argparse
from contextlib import contextmanager
from datetime import datetime, timezone
import errno
import hashlib
import json
import os
import platform
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request


ROOT = Path(__file__).resolve().parents[1]
RETAINED_ARTIFACTS = {
    'runtime': ('generated/license-gate-report.json',),
    'browser': ('generated/browser/report.json', 'generated/browser/workbench.png'),
}


def utc_now():
    return datetime.now(timezone.utc).isoformat()


def write_json(path, value):
    temporary = path.with_suffix('.tmp')
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temporary.replace(path)


@contextmanager
def report_lock(output):
    # Hold an OS lock only while saving reports. Leave its file in place so all
    # processes lock the same file, including after an interrupted invocation.
    with (output / '.report.lock').open('a+b') as handle:
        if os.name == 'nt':
            import msvcrt
        else:
            import fcntl
        deadline = time.monotonic() + 30
        while True:
            try:
                if os.name == 'nt':
                    handle.seek(0)
                    msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
                else:
                    fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except OSError as error:
                if error.errno not in (errno.EACCES, errno.EAGAIN, errno.EDEADLK):
                    raise
                if time.monotonic() >= deadline:
                    raise TimeoutError(f'timed out waiting for evidence lock in {output}') from error
                time.sleep(0.05)
        try:
            yield
        finally:
            if os.name == 'nt':
                handle.seek(0)
                msvcrt.locking(handle.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(handle, fcntl.LOCK_UN)


class Evidence:
    def __init__(self, group, output):
        self.output = output.resolve()
        self.output.mkdir(parents=True, exist_ok=True)
        timestamp = datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S.%fZ')
        self.folder = Path(tempfile.mkdtemp(prefix=f'{group}-{timestamp}-', dir=self.output))
        self.started = time.time()
        self.report = {
            'schema': 'mooncdf.host-evidence.v1', 'group': group,
            'started_at': utc_now(), 'status': 'running',
            'host': {'system': platform.system(), 'release': platform.release(),
                     'machine': platform.machine(), 'python': sys.version},
            'source_identity': {}, 'steps': [], 'artifacts': [],
            'planned_verification': [{'label': label, 'argv': argv} for label, argv in commands(group)],
        }
        self.save()

    def save(self):
        with report_lock(self.output):
            write_json(self.folder / 'report.json', self.report)
            runs = []
            for path in sorted(self.output.glob('*/report.json')):
                report = json.loads(path.read_text(encoding='utf-8'))
                if report.get('schema') == 'mooncdf.host-evidence.v1':
                    runs.append(report | {'report': path.relative_to(self.output).as_posix()})
            write_json(self.output / 'report.json', {'schema': 'mooncdf.host-evidence-index.v1', 'runs': runs})

    def begin(self, label, argv, phase='verification', overrides=None):
        prefix = f'{len(self.report["steps"]) + 1:02d}-{label}'
        step = {'label': label, 'phase': phase, 'argv': list(argv),
                'cwd': str(ROOT), 'started_at': utc_now(), 'status': 'running',
                'exit_code': None, 'stdout': prefix + '.stdout.log', 'stderr': prefix + '.stderr.log'}
        if overrides:
            # These two local browser settings are the only recorded overrides.
            step['browser_settings'] = overrides
        self.report['steps'].append(step)
        self.save()
        print('COMMAND ' + json.dumps(argv, ensure_ascii=True), flush=True)
        return step

    def launch(self, step, overrides=None):
        environment = os.environ.copy()
        environment.update(overrides or {})
        handles = []
        errors_lock = threading.Lock()
        stop_requested = threading.Event()

        def recording_error(stream, operation, error):
            with errors_lock:
                step.setdefault('recording_errors', []).append({
                    'stream': stream, 'operation': operation,
                    'type': type(error).__name__, 'message': str(error),
                })

        def close_stream(stream, handle):
            try:
                handle.close()
            except Exception as error:
                recording_error(stream, 'close', error)

        try:
            for name in ('stdout', 'stderr'):
                try:
                    handles.append(open(self.folder / step[name], 'wb'))
                except Exception as error:
                    recording_error(name, 'open', error)
                    raise
        except Exception:
            for name, handle in zip(('stdout', 'stderr'), handles):
                close_stream(name, handle)
            step.update(status='failed', finished_at=utc_now())
            self.save()
            raise RecordingFailed(step['label'])
        try:
            process = subprocess.Popen(step['argv'], cwd=ROOT, env=environment,
                                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        except OSError as error:
            for name, handle in zip(('stdout', 'stderr'), handles):
                close_stream(name, handle)
            step.update(status='failed', finished_at=utc_now(), error=str(error))
            self.save()
            if step.get('recording_errors'):
                raise RecordingFailed(step['label']) from error
            raise

        def pump(name, source, destination, console):
            writable = True
            try:
                while True:
                    try:
                        chunk = source.read(8192)
                    except Exception as error:
                        recording_error(name, 'read', error)
                        # A broken input pipe cannot be drained reliably. The
                        # controlling thread stops the child instead of waiting
                        # forever for a child blocked on this pipe.
                        stop_requested.set()
                        break
                    if not chunk:
                        break
                    if writable:
                        try:
                            destination.write(chunk)
                        except Exception as error:
                            recording_error(name, 'write', error)
                            writable = False
                        if writable:
                            try:
                                destination.flush()
                            except Exception as error:
                                recording_error(name, 'flush', error)
                                writable = False
                    # Continue draining after an output-log fault so a large
                    # stdout/stderr stream cannot deadlock the child.
                    try:
                        console.write(chunk.decode('utf-8', errors='replace'))
                        console.flush()
                    except Exception:
                        # Console encoding/closure must not truncate the raw log.
                        pass
            finally:
                close_stream(name + '-pipe', source)
                close_stream(name + '-log', destination)

        threads = [threading.Thread(target=pump, args=(name, source, handle, console), daemon=True)
                   for name, source, handle, console in zip(('stdout', 'stderr'),
                       (process.stdout, process.stderr), handles, (sys.stdout, sys.stderr))]
        for thread in threads:
            thread.start()
        return process, threads, stop_requested

    def finish(self, step, process, threads, expected_stop=False):
        for thread in threads:
            thread.join()
        step.update(exit_code=process.returncode, finished_at=utc_now(),
                    status='passed' if (expected_stop or process.returncode == 0) and not step.get('recording_errors') else 'failed')
        if expected_stop:
            step['stopped_by_recorder'] = True
        self.save()
        if step.get('recording_errors'):
            raise RecordingFailed(step['label'])
        return process.returncode

    def run(self, label, argv, phase='verification', overrides=None, required=True):
        step = self.begin(label, argv, phase, overrides)
        try:
            process, threads, stop_requested = self.launch(step, overrides)
        except OSError:
            if required:
                raise
            return step
        try:
            while True:
                try:
                    process.wait(timeout=0.2)
                    break
                except subprocess.TimeoutExpired:
                    if stop_requested.is_set():
                        stop_process(process)
                        break
        finally:
            if process.poll() is None:
                stop_process(process)
            self.finish(step, process, threads)
        if required and process.returncode != 0:
            raise GateFailed(label, process.returncode)
        return step

    def provenance(self):
        for label, argv in [
                ('node-version', ['node', '--version']),
                ('moon-toolchain', ['moon', 'version', '--all']),
                ('git-commit', ['git', 'rev-parse', 'HEAD']),
                ('git-status', ['git', 'status', '--porcelain=v1']),
                ('git-branch', ['git', 'branch', '--show-current'])]:
            self.run(label, argv, phase='provenance', required=False)
        steps = {step['label']: step for step in self.report['steps']}
        for label, key in [('git-commit', 'commit'), ('git-status', 'status_porcelain'), ('git-branch', 'branch')]:
            step = steps[label]
            self.report['source_identity'][key] = ((self.folder / step['stdout']).read_text(encoding='utf-8').rstrip('\r\n')
                                                    if step['exit_code'] == 0 else None)
        status = self.report['source_identity']['status_porcelain']
        self.report['source_identity']['dirty'] = status != '' if status is not None else None
        self.report['source_identity']['package_version'] = json.loads((ROOT / 'package.json').read_text(encoding='utf-8'))['version']
        self.save()

    def retain(self, relative):
        path = ROOT / relative
        # Failed runs must not present an earlier run's reports as fresh proof.
        if path.is_file() and path.stat().st_mtime >= self.started:
            destination = self.folder / 'artifacts' / relative
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, destination)
            self.report['artifacts'].append({'source': relative, 'path': destination.relative_to(self.folder).as_posix(),
                                             'sha256': hashlib.sha256(destination.read_bytes()).hexdigest()})


class GateFailed(RuntimeError):
    def __init__(self, label, code):
        super().__init__(f'{label} failed with exit code {code}')
        self.code = code


class RecordingFailed(RuntimeError):
    def __init__(self, label):
        super().__init__(f'{label}: host evidence recording failed; see recording_errors')


def stop_process(process):
    process.terminate()
    try:
        process.wait(timeout=10)
        return False
    except subprocess.TimeoutExpired:
        process.kill()
        process.wait()
        return True


def commands(group):
    python = sys.executable
    node_tests = [path.relative_to(ROOT).as_posix() for path in sorted((ROOT / 'tests').glob('*.test.mjs'))]
    return {
        'identity': [],
        'moon': [
            ('moon-version', ['moon', 'version', '--all']),
            ('moon-update', ['moon', 'update']),
            ('moon-format', ['moon', 'fmt', '--check']),
            ('moon-check', ['moon', 'check', '--target', 'all', '--deny-warn']),
            ('moon-tests', ['moon', 'test', '--target', 'all', '--deny-warn']),
            ('moon-demo', ['moon', 'run', 'cmd/demo']),
            ('moon-info', ['moon', 'info']),
            ('interface-diff', ['git', 'diff', '--exit-code', '--', '*.mbti']),
        ],
        'runtime': [
            ('host-evidence-regressions', [python, 'scripts/test-host-evidence.py']),
            ('build', ['node', 'scripts/build.mjs']),
            ('node-tests', ['node', '--test', *(node_tests or ['tests/*.test.mjs'])]),
            ('scenarios-js', ['node', 'examples/scenarios.mjs', 'js']),
            ('scenarios-wasm-gc', ['node', 'examples/scenarios.mjs', 'wasm-gc']),
            ('falsification', ['node', 'tests/falsification.mjs']),
            ('distribution-licenses', [python, 'scripts/verify-distribution-licenses.py']),
            ('license-negative-replays', [python, 'scripts/test-license-gate.py']),
        ],
        'references': [
            ('reference-dependencies', [python, '-m', 'pip', 'install', '-r', 'requirements-dev.txt']),
            ('reference-generation', [python, 'scripts/generate-reference-tests.py']),
            ('reference-format', ['moon', 'fmt']),
            ('reference-diff', ['git', 'diff', '--exit-code', '--', 'reference_wbtest.mbt']),
            ('external-references', [python, 'scripts/verify-external.py']),
            ('independent-float-fixtures', [python, 'scripts/verify-float-fixtures.py']),
            ('independent-numeric-oracle', [python, 'scripts/verify-numeric-oracle.py']),
            ('source-metrics', [python, 'scripts/source-metrics.py']),
            ('large-file-generation', [python, 'scripts/generate-large-file-tests.py']),
            ('large-file-tests', ['node', '--max-old-space-size=2048', 'tests/large-files.mjs']),
            ('moon-package', ['moon', 'package']),
            ('package-consumer', [python, 'scripts/test-package.py']),
            ('ecosystem-comparison', [python, 'scripts/compare-ecosystem.py']),
        ],
        'distribution': [
            ('distribution-build', ['node', 'scripts/build.mjs']),
            ('local-release-build', [python, 'scripts/build-local-release.py']),
            ('local-release-consumer', [python, 'scripts/test-local-release.py']),
        ],
        'registry': [
            ('registry-package-consumer', [python, 'scripts/test-package.py', '--registry']),
            ('registry-ecosystem-comparison', [python, 'scripts/compare-ecosystem.py', '--registry']),
        ],
        'windows-native': [
            ('msvc-identity', ['powershell', '-NoProfile', '-Command',
                '$ErrorActionPreference="Stop"; $compiler=Get-Item (Get-Command cl.exe -ErrorAction Stop).Source; '
                'if (-not $env:WindowsSdkDir) { throw "Windows SDK environment missing" }; '
                '@{compiler=$compiler.FullName; file_version=$compiler.VersionInfo.FileVersion; '
                'sdk=$env:WindowsSDKVersion; architecture=$env:VSCMD_ARG_TGT_ARCH} | ConvertTo-Json']),
            ('moon-version', ['moon', 'version', '--all']),
            ('moon-update', ['moon', 'update']),
            ('moon-format', ['moon', 'fmt', '--check']),
            ('native-check', ['moon', 'check', '--target', 'native', '--deny-warn']),
            ('native-tests', ['moon', 'test', '--target', 'native', '--deny-warn']),
            ('native-release-tests', ['moon', 'test', '--target', 'native', '--release', '--deny-warn']),
            ('native-demo', ['moon', 'run', 'cmd/demo', '--target', 'native']),
            ('native-release-demo', ['moon', 'run', 'cmd/demo', '--target', 'native', '--release']),
            ('moon-info', ['moon', 'info']),
            ('interface-diff', ['git', 'diff', '--exit-code', '--', '*.mbti']),
            ('moon-package', ['moon', 'package']),
            ('package-native-consumer', [python, 'scripts/test-package.py', '--native']),
        ],
        'windows-registry': [
            ('registry-native-consumer', [python, 'scripts/test-package.py', '--registry', '--native']),
        ],
    }.get(group, [])


def browser(evidence, port, install_browser):
    if install_browser:
        evidence.run('install-chromium', [sys.executable, '-m', 'playwright', 'install', '--with-deps', 'chromium'])
    # Refuse an occupied port, so the test cannot accidentally use another server.
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', port))
    settings = {'MOONCDF_PORT': str(port)}
    step = evidence.begin('browser-server', ['node', 'scripts/serve.mjs'], overrides=settings)
    process, threads, stop_requested = evidence.launch(step, settings)
    url = f'http://127.0.0.1:{port}'
    try:
        deadline = time.monotonic() + 30
        while True:
            if stop_requested.is_set():
                raise RecordingFailed(step['label'])
            if process.poll() is not None:
                raise RuntimeError('browser server exited before becoming ready')
            try:
                with urllib.request.urlopen(url, timeout=1) as response:
                    if response.status == 200:
                        break
            except (urllib.error.URLError, TimeoutError):
                pass
            if time.monotonic() >= deadline:
                raise RuntimeError('browser server did not become ready within 30 seconds')
            time.sleep(0.2)
        step['ready_at'] = utc_now()
        evidence.save()
        evidence.run('browser-tests', [sys.executable, 'tests/browser.py'], overrides={'MOONCDF_TEST_URL': url})
        if process.poll() is not None:
            raise RuntimeError('browser server exited during integration tests')
    finally:
        expected_stop = process.poll() is None
        if expected_stop:
            if stop_process(process):
                step['forced_kill'] = True
        evidence.finish(step, process, threads, expected_stop=expected_stop)


def main():
    for console in (sys.stdout, sys.stderr):
        if hasattr(console, 'reconfigure'):
            console.reconfigure(encoding='utf-8', errors='replace', newline='')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--group', required=True, choices=['identity', 'moon', 'runtime', 'references', 'distribution', 'registry', 'browser', 'windows-native', 'windows-registry'])
    parser.add_argument('--output-dir', type=Path, default=ROOT / 'generated/host-evidence')
    parser.add_argument('--port', type=int, default=8787)
    parser.add_argument('--install-browser', action='store_true', help='Run the original CI Chromium installation prerequisite')
    args = parser.parse_args()
    if args.group.startswith('windows-') and platform.system() != 'Windows':
        parser.error('Windows verification must execute on Windows')
    if not 1 <= args.port <= 65535:
        parser.error('--port must be between 1 and 65535')
    evidence = Evidence(args.group, args.output_dir)
    if args.group == 'browser':
        evidence.report['planned_verification'] = [
            *([{'label': 'install-chromium', 'argv': [sys.executable, '-m', 'playwright', 'install', '--with-deps', 'chromium']}] if args.install_browser else []),
            {'label': 'browser-server', 'argv': ['node', 'scripts/serve.mjs']},
            {'label': 'browser-tests', 'argv': [sys.executable, 'tests/browser.py']},
        ]
    code = 0
    try:
        evidence.provenance()
        if args.group == 'browser':
            browser(evidence, args.port, args.install_browser)
        else:
            for label, argv in commands(args.group):
                evidence.run(label, argv)
        evidence.report['status'] = 'passed'
    except (Exception, KeyboardInterrupt) as error:
        evidence.report.update(status='failed', error={'type': type(error).__name__, 'message': str(error)})
        code = error.code if isinstance(error, GateFailed) and error.code > 0 else 1
        print(str(error), file=sys.stderr, flush=True)
    finally:
        for path in RETAINED_ARTIFACTS.get(args.group, ()):
            evidence.retain(path)
        executed = {step['label'] for step in evidence.report['steps']}
        evidence.report['not_run'] = [step['label'] for step in evidence.report['planned_verification'] if step['label'] not in executed]
        evidence.report['finished_at'] = utc_now()
        evidence.save()
        print(f'Host evidence: {evidence.folder / "report.json"}', flush=True)
    return code


if __name__ == '__main__':
    sys.exit(main())
