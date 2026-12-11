"""Negative regressions for real child processes and failed evidence I/O."""
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import importlib.util
import io
import json
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('host_evidence_under_test', ROOT / 'scripts/verify-host-evidence.py')
recorder = importlib.util.module_from_spec(spec)
spec.loader.exec_module(recorder)


class FaultyStream:
    def __init__(self, stream, operation):
        self.stream, self.operation = stream, operation

    def __getattr__(self, name):
        return getattr(self.stream, name)

    def read(self, *args):
        if self.operation == 'read':
            raise OSError('injected pipe read failure')
        return self.stream.read(*args)

    def write(self, data):
        if self.operation == 'write':
            raise OSError('injected log write failure')
        return self.stream.write(data)

    def flush(self):
        if self.operation == 'flush':
            raise OSError('injected log flush failure')
        return self.stream.flush()

    def close(self):
        self.stream.close()
        if self.operation == 'close':
            raise OSError('injected stream close failure')


@contextmanager
def quiet():
    with patch.object(recorder.sys, 'stdout', io.StringIO()), patch.object(recorder.sys, 'stderr', io.StringIO()):
        yield


@contextmanager
def log_fault(operation, label='probe'):
    original_open = open

    def faulty_open(path, *args, **kwargs):
        if str(path).endswith(label + '.stdout.log'):
            if operation == 'open':
                raise OSError('injected log open failure')
            return FaultyStream(original_open(path, *args, **kwargs), operation)
        return original_open(path, *args, **kwargs)

    with patch('builtins.open', side_effect=faulty_open):
        yield


class HostEvidenceTests(unittest.TestCase):
    def setUp(self):
        generated = ROOT / 'generated'
        generated.mkdir(exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(prefix='host-evidence-test-', dir=generated)
        self.addCleanup(self.temporary.cleanup)
        self.output = Path(self.temporary.name)

    def evidence(self):
        return recorder.Evidence('identity', self.output)

    def test_concurrent_recorders_keep_all_finished_reports(self):
        command = [sys.executable, str(ROOT / 'scripts/verify-host-evidence.py'),
                   '--group', 'identity', '--output-dir', str(self.output)]

        def run(_):
            return subprocess.run(command, cwd=ROOT, capture_output=True, timeout=45)

        with ThreadPoolExecutor(max_workers=8) as workers:
            results = list(workers.map(run, range(8)))
        failures = [(result.returncode, result.stderr.decode('utf-8', errors='replace'))
                    for result in results if result.returncode]
        self.assertEqual(failures, [])
        index = json.loads((self.output / 'report.json').read_text(encoding='utf-8'))
        reports = sorted(path.relative_to(self.output).as_posix()
                         for path in self.output.glob('identity-*/report.json'))
        self.assertEqual(len(reports), len(results))
        self.assertEqual([run['report'] for run in index['runs']], reports)
        for run in index['runs']:
            path = self.output / run['report']
            self.assertEqual(run['status'], 'passed')
            self.assertEqual(run, json.loads(path.read_text(encoding='utf-8')) | {'report': run['report']})

    def test_success_keeps_complete_stdout_stderr_and_zero(self):
        evidence = self.evidence()
        with quiet():
            step = evidence.run('probe', [sys.executable, '-c', 'import sys; print("stdout proof"); print("stderr proof", file=sys.stderr)'])
        self.assertEqual(step['status'], 'passed')
        self.assertEqual(step['exit_code'], 0)
        self.assertEqual((evidence.folder / step['stdout']).read_bytes().splitlines(), [b'stdout proof'])
        self.assertEqual((evidence.folder / step['stderr']).read_bytes().splitlines(), [b'stderr proof'])

    def test_real_nonzero_exit_is_preserved(self):
        evidence = self.evidence()
        with quiet(), self.assertRaises(recorder.GateFailed) as error:
            evidence.run('probe', [sys.executable, '-c', 'import sys; print("failure proof"); sys.exit(7)'])
        self.assertEqual(error.exception.code, 7)
        self.assertEqual(evidence.report['steps'][-1]['exit_code'], 7)
        self.assertEqual(evidence.report['steps'][-1]['status'], 'failed')

    def check_output_fault(self, operation):
        evidence = self.evidence()
        # Both pipes exceed typical OS pipe capacities. The child can finish
        # with exit 0 only if failed log writes do not stop draining its output.
        code = 'import sys; sys.stdout.buffer.write(b"x" * 2097152); sys.stdout.flush(); sys.stderr.buffer.write(b"y" * 2097152)'
        with quiet(), log_fault(operation), self.assertRaises(recorder.RecordingFailed):
            evidence.run('probe', [sys.executable, '-c', code], required=False)
        step = evidence.report['steps'][-1]
        self.assertEqual(step['exit_code'], 0, 'recording failure must not overwrite the real successful child exit')
        self.assertEqual(step['status'], 'failed')
        self.assertIn(operation, json.dumps(step['recording_errors']))

    def test_write_failure_drains_large_pipes_and_fails_optional_step(self):
        self.check_output_fault('write')

    def test_flush_failure_drains_large_pipes_and_fails_optional_step(self):
        self.check_output_fault('flush')

    def test_log_close_failure_keeps_child_zero_but_fails_recording(self):
        self.check_output_fault('close')

    def test_open_failure_is_not_ignored_for_optional_provenance(self):
        evidence = self.evidence()
        with quiet(), log_fault('open'), self.assertRaises(recorder.RecordingFailed):
            evidence.run('probe', [sys.executable, '-c', 'print("not launched")'], required=False)
        step = evidence.report['steps'][-1]
        self.assertIsNone(step['exit_code'])
        self.assertEqual(step['status'], 'failed')
        self.assertIn('open', json.dumps(step['recording_errors']))

    def test_pipe_read_failure_stops_live_child_and_fails_recording(self):
        evidence = self.evidence()
        original_popen = subprocess.Popen
        children = []

        def faulty_popen(*args, **kwargs):
            process = original_popen(*args, **kwargs)
            process.stdout = FaultyStream(process.stdout, 'read')
            children.append(process)
            return process

        with quiet(), patch.object(recorder.subprocess, 'Popen', side_effect=faulty_popen), self.assertRaises(recorder.RecordingFailed):
            evidence.run('probe', [sys.executable, '-c', 'import sys,time; sys.stdout.buffer.write(b"x" * 2097152); sys.stdout.flush(); time.sleep(60)'])
        self.assertIsNotNone(children[0].poll(), 'read failure must stop a child that could block on a full pipe')
        step = evidence.report['steps'][-1]
        self.assertEqual(step['exit_code'], children[0].returncode)
        self.assertIn('read', json.dumps(step['recording_errors']))

    def test_pipe_close_failure_is_reported(self):
        evidence = self.evidence()
        original_popen = subprocess.Popen

        def faulty_popen(*args, **kwargs):
            process = original_popen(*args, **kwargs)
            process.stdout = FaultyStream(process.stdout, 'close')
            return process

        with quiet(), patch.object(recorder.subprocess, 'Popen', side_effect=faulty_popen), self.assertRaises(recorder.RecordingFailed):
            evidence.run('probe', [sys.executable, '-c', 'print("complete child output")'])
        step = evidence.report['steps'][-1]
        self.assertEqual(step['exit_code'], 0)
        self.assertIn('stdout-pipe', json.dumps(step['recording_errors']))

    def test_optional_provenance_recording_failure_fails_and_persists_group(self):
        def optional_provenance(evidence):
            evidence.run('probe', [sys.executable, '-c', 'print("version proof")'], phase='provenance', required=False)

        argv = ['verify-host-evidence.py', '--group', 'identity', '--output-dir', str(self.output)]
        with quiet(), log_fault('write'), patch.object(recorder.Evidence, 'provenance', optional_provenance), patch.object(sys, 'argv', argv):
            code = recorder.main()
        self.assertNotEqual(code, 0)
        report = json.loads(next(self.output.glob('identity-*/report.json')).read_text(encoding='utf-8'))
        self.assertEqual(report['status'], 'failed')
        self.assertEqual(report['steps'][-1]['exit_code'], 0)
        self.assertTrue(report['steps'][-1]['recording_errors'])

    def test_browser_finally_log_failure_fails_group_and_stops_server(self):
        with socket.socket() as probe:
            probe.bind(('127.0.0.1', 0))
            port = probe.getsockname()[1]
        original_begin = recorder.Evidence.begin
        original_run = recorder.Evidence.run
        original_launch = recorder.Evidence.launch
        server_processes = []
        server_code = ('import http.server; print("server proof", flush=True); '
                       f'http.server.HTTPServer(("127.0.0.1", {port}), http.server.SimpleHTTPRequestHandler).serve_forever()')

        def begin(evidence, label, argv, *args, **kwargs):
            if label == 'browser-server':
                argv = [sys.executable, '-u', '-c', server_code]
            return original_begin(evidence, label, argv, *args, **kwargs)

        def run(evidence, label, argv, **kwargs):
            if label == 'browser-tests':
                argv = [sys.executable, '-c', 'print("successful browser-test child")']
            return original_run(evidence, label, argv, **kwargs)

        def launch(evidence, step, *args, **kwargs):
            result = original_launch(evidence, step, *args, **kwargs)
            if step['label'] == 'browser-server':
                server_processes.append(result[0])
            return result

        argv = ['verify-host-evidence.py', '--group', 'browser', '--port', str(port), '--output-dir', str(self.output)]
        with quiet(), log_fault('write', 'browser-server'), patch.object(recorder.Evidence, 'provenance', lambda evidence: None), patch.object(recorder.Evidence, 'begin', begin), patch.object(recorder.Evidence, 'run', run), patch.object(recorder.Evidence, 'launch', launch), patch.object(sys, 'argv', argv):
            code = recorder.main()
        self.assertNotEqual(code, 0)
        report = json.loads(next(self.output.glob('browser-*/report.json')).read_text(encoding='utf-8'))
        self.assertEqual(report['status'], 'failed')
        server = next(step for step in report['steps'] if step['label'] == 'browser-server')
        child = next(step for step in report['steps'] if step['label'] == 'browser-tests')
        self.assertEqual(child['exit_code'], 0)
        self.assertTrue(server['stopped_by_recorder'])
        self.assertEqual(server['status'], 'failed')
        self.assertTrue(server['recording_errors'])
        self.assertEqual(len(server_processes), 1)
        self.assertIsNotNone(server_processes[0].poll(), 'server child must actually exit')
        self.assertEqual(server['exit_code'], server_processes[0].returncode)
        # An immediate bind can fail on Linux TIME_WAIT after a successful HTTP
        # probe even when the server is dead. Test the lifecycle and listener,
        # without weakening the recording-failure or child-exit assertions.
        with socket.socket() as probe:
            probe.settimeout(1)
            self.assertNotEqual(probe.connect_ex(('127.0.0.1', port)), 0,
                                'terminated server must not accept connections')


if __name__ == '__main__':
    unittest.main(verbosity=2)
