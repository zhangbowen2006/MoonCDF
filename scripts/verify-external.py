"""Independent differential checks against NetCDF-C, SciPy, NumPy and cftime.

Generate fixtures first; build SDK and run examples first. All datasets in this
suite are authored synthetic test inputs, not an established external benchmark.
"""
from pathlib import Path
import base64
import hashlib
import io
import json
import math
import random
import subprocess
import sys
from decimal import Decimal, localcontext
import cftime
import netCDF4
import numpy as np
import scipy
from scipy.io import netcdf_file

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'generated' / 'external'
OUT.mkdir(parents=True, exist_ok=True)
MANIFEST = json.loads((ROOT / 'generated/reference/manifest.json').read_text(encoding='utf-8'))
CHECKS = []


def encoded(data):
    return base64.b64encode(data).decode('ascii')


class Engine:
    def __init__(self, backend):
        self.backend = backend
        self.process = subprocess.Popen(['node', 'tests/reference-worker.mjs', backend], cwd=ROOT,
                                        stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                        stderr=sys.stderr, text=True, encoding='utf-8', bufsize=1)

    def request(self, **request):
        self.process.stdin.write(json.dumps(request, ensure_ascii=True) + '\n')
        self.process.stdin.flush()
        line = self.process.stdout.readline()
        if not line:
            raise AssertionError('MoonBit host terminated unexpectedly')
        result = json.loads(line)
        if not result['ok']:
            raise AssertionError(result['error'])
        return result['result']

    def file(self, **request):
        return base64.b64decode(self.request(**request)['file'])

    def close(self):
        self.process.stdin.close()
        if self.process.wait(timeout=10) != 0:
            raise AssertionError('host exited unsuccessfully')

    def check(self, name, action):
        action()
        CHECKS.append({'backend': self.backend, 'check': name, 'passed': True})


def snapshot(path):
    with netCDF4.Dataset(path) as dataset:
        dataset.set_auto_maskandscale(False)
        return {name: np.asarray(variable[:]).copy() for name, variable in dataset.variables.items()}


def assert_variables(expected, actual):
    assert expected.keys() == actual.keys()
    for name in expected:
        np.testing.assert_array_equal(expected[name], actual[name], err_msg=name)
        assert expected[name].dtype.kind == actual[name].dtype.kind, name
        assert expected[name].dtype.itemsize == actual[name].dtype.itemsize, name


for backend in ['js', 'wasm-gc']:
    engine = Engine(backend)
    folder = OUT / backend
    folder.mkdir(exist_ok=True)
    try:
        numeric_cases = [
            ('tiny', [1e-200, -1e-200]),
            ('huge', [1e200, -1e200]),
            ('extrema', [sys.float_info.max, -sys.float_info.max]),
            ('large-offset', [1e16, 1e16+2, 1e16+4, 1e16+6]),
            ('tiny-constant', [1e-300, 1e-300, 1e-300]),
            ('missing', [None, 1e200, -1e200, 0, 1e200, -1e200]),
            ('zeros', [0, -0.0, None]),
            ('tiny-asymmetric', [1e-200, -1e-200, 3e-200, None]),
        ]
        for name, values in numeric_cases:
            def moment_check(values=values):
                with localcontext() as context:
                    context.prec = 800
                    present = [Decimal.from_float(float(v)) for v in values if v is not None]
                    mean = sum(present) / len(present)
                    expected_sd = float((sum((v-mean)**2 for v in present) / len(present)).sqrt())
                    expected_mean = float(mean)
                output = engine.file(op='encode', document={
                    'format':'CDF-2','dimensions':[{'name':'x','length':len(values)}],
                    'variables':[{'name':'v','dtype':'f8','dimensions':['x'],
                                  # Declare the intended full finite domain;
                                  # keep the independent Decimal oracle unchanged.
                                  'attributes':[{'name':'valid_range','dtype':'f8','values':[-sys.float_info.max,sys.float_info.max]}],
                                  'values':['NaN' if v is None else v for v in values]}]})
                source = encoded(output)
                summaries = [engine.request(op='stats',file=source,variable='v')['summary']]
                for tile_values in sorted({1, 2, len(values)}):
                    summaries.append(engine.request(op='scan',file=source,variable='v',tile_values=tile_values)['summary'])
                amplitude = max(abs(float(v)) for v in values if v is not None)
                for summary in summaries:
                    assert summary['count']==len(present)
                    assert summary['missing']==len(values)-len(present)
                    assert math.isclose(summary['population_stddev'],expected_sd,rel_tol=5e-14,abs_tol=0)
                    assert abs(summary['mean']-expected_mean) <= amplitude*5e-14
                reduced = engine.request(op='reduce',file=source,variable='v',axes=[0],reduction='stddev')
                assert math.isclose(reduced['values'][0],expected_sd,rel_tol=5e-14,abs_tol=0)
            engine.check('800-digit Decimal population moments: '+name,moment_check)
        for case in MANIFEST['cases']:
            original = ROOT / 'generated/reference' / case['file']
            data = original.read_bytes()
            assert hashlib.sha256(data).hexdigest() == case['sha256']

            def read_check(case=case, data=data):
                for name, expected in case['variables'].items():
                    actual = engine.request(op='read', file=encoded(data), variable=name)['values']
                    if expected['kind'] == 'real':
                        np.testing.assert_allclose(actual, expected['values'], rtol=0, atol=0)
                    else:
                        assert actual == expected['values'], (case['name'], name, actual)
            engine.check('independent read: ' + case['name'], read_check)

            def write_check(original=original, data=data, case=case):
                format_name = {'NETCDF3_CLASSIC': 'CDF-1', 'NETCDF3_64BIT_OFFSET': 'CDF-2', 'NETCDF3_64BIT_DATA': 'CDF-5'}[case['format']]
                transformed = engine.file(op='convert', file=encoded(data), format=format_name)
                path = folder / (case['name'] + '-rewritten.nc')
                path.write_bytes(transformed)
                assert_variables(snapshot(original), snapshot(path))
                if format_name != 'CDF-5':
                    with netcdf_file(io.BytesIO(transformed), 'r', mmap=False) as scipy_file:
                        expected = snapshot(path)
                        for name, variable in scipy_file.variables.items():
                            # SciPy's legacy reader decodes names as Latin-1;
                            # recover UTF-8 for the independently verified names.
                            canonical = name if name in expected else name.encode('latin-1').decode('utf-8')
                            np.testing.assert_array_equal(variable[:], expected[canonical])
            engine.check('NetCDF-C / SciPy writer: ' + case['name'], write_check)

        source = (ROOT / 'generated/reference/cdf2-records.nc').read_bytes()

        def append_check():
            output = engine.file(op='append', file=encoded(source), records=2,
                                 batches=[{'variable': 'quality', 'values': [7, 8]}])
            path = folder / 'appended.nc'
            path.write_bytes(output)
            values = snapshot(path)
            np.testing.assert_array_equal(values['quality'], [1, 2, -3, 7, 8])
            np.testing.assert_array_equal(values['temperature'][-2:], [[-999, -999], [-999, -999]])
            np.testing.assert_array_equal(values['height'], [50, 100])
        engine.check('NetCDF-C record append + omitted fill', append_check)

        def subset_check():
            output = engine.file(op='subset', file=encoded(source), selections=[
                {'dimension': 'time', 'start': 1, 'count': 2},
                {'dimension': 'station', 'start': 1, 'count': 1}])
            path = folder / 'subset.nc'
            path.write_bytes(output)
            actual = snapshot(path)
            np.testing.assert_array_equal(actual['temperature'], [[40], [60]])
            np.testing.assert_array_equal(actual['height'], [100])
            np.testing.assert_array_equal(actual['quality'], [2, -3])
        engine.check('NetCDF-C shared-dimension subset', subset_check)

        def concatenate_check():
            output = engine.file(op='concatenate', files=[encoded(source), encoded(source)])
            path = folder / 'concatenated.nc'
            path.write_bytes(output)
            actual = snapshot(path)
            original = snapshot(ROOT / 'generated/reference/cdf2-records.nc')
            for name in ['quality', 'temperature']:
                np.testing.assert_array_equal(actual[name], np.concatenate([original[name], original[name]]))
        engine.check('NetCDF-C concatenation', concatenate_check)

        def physical_check():
            result = engine.request(op='read', file=encoded(source), variable='temperature', physical=True)
            with netCDF4.Dataset(ROOT / 'generated/reference/cdf2-records.nc') as dataset:
                expected = dataset['temperature'][:].reshape(-1)
                assert result['values'] == [None if np.ma.is_masked(v) else float(v) for v in expected]
            output = engine.file(op='replace', file=encoded(source), variable='temperature',
                                 start=[1, 0], count=[1, 2], physical=True, values=[274.65, None])
            path = folder / 'packed.nc'
            path.write_bytes(output)
            actual = snapshot(path)['temperature']
            np.testing.assert_array_equal(actual[1], [15, -999])
        engine.check('NetCDF-C physical mask/scale and inverse packing', physical_check)

        for calendar in ['standard', 'proleptic_gregorian', 'julian', 'noleap', 'all_leap', '360_day']:
            def calendar_check(calendar=calendar):
                # Fractional seconds, negative offsets, different civil calendars,
                # positive timezone and leap transitions all use cftime as oracle.
                units = 'hours since 2000-02-28 00:00:00.123456 +02:30'
                values = [-100000, -25, -.25, 0, 1.25, 24, 48, 100000]
                expected = cftime.num2date(values, units, calendar=calendar)
                formatted = [d.strftime('%Y-%m-%dT%H:%M:%S.') + f'{d.microsecond:06d}' for d in expected]
                actual = engine.request(op='time', units=units, calendar=calendar, values=values)['values']
                assert actual == formatted, (calendar, actual, formatted)
            engine.check('cftime: ' + calendar, calendar_check)

        def cutover_check():
            values = [-1, 0, 1, 2, 10, 300]
            expected = cftime.num2date(values, 'days since 1582-10-04', calendar='standard')
            actual = engine.request(op='time', units='days since 1582-10-04', values=values)['values']
            assert actual == [d.strftime('%Y-%m-%dT%H:%M:%S.') + f'{d.microsecond:06d}' for d in expected]
        engine.check('cftime: Julian/Gregorian cutover', cutover_check)

        def examples_check():
            directory = ROOT / 'generated/examples' / backend
            with netCDF4.Dataset(directory / 'region.nc') as dataset:
                data = dataset['temperature'][:]
                np.testing.assert_allclose(data.filled(np.nan).reshape(-1), [np.nan, 46, 49, 50], equal_nan=True)
                np.testing.assert_array_equal(dataset['latitude'][:], [40, 30])
            with netCDF4.Dataset(directory / 'stations-appended.nc') as dataset:
                dataset.set_auto_maskandscale(False)
                assert len(dataset.dimensions['time']) == 3
                assert int(dataset['station_id'][1]) == 18446744073709551615
            with netCDF4.Dataset(directory / 'region-edited-cdf5.nc') as dataset:
                np.testing.assert_allclose(dataset['temperature'][:].filled(np.nan).reshape(-1), [42.5, np.nan, 44, 45], equal_nan=True)
        engine.check('all three example outputs independently readable', examples_check)

        def tiled_large_check():
            path=folder/'large-for-tiles.nc'
            raw=(np.arange(1200000,dtype='i4')%1000-500).astype('i2')
            raw[::10000]=-999
            with netCDF4.Dataset(path,'w',format='NETCDF3_64BIT_OFFSET') as ds:
                ds.createDimension('x',len(raw))
                variable=ds.createVariable('v','i2',('x',),fill_value=-999)
                variable.set_auto_maskandscale(False);variable[:]=raw
                variable.scale_factor=np.float64(.5);variable.add_offset=np.float64(10)
                variable.valid_range=np.asarray([-400,400],dtype='i2')
            source64=encoded(path.read_bytes())
            # A whole-array request must fail, while bounded tile operations work.
            engine.process.stdin.write(json.dumps({'op':'read','file':source64,'variable':'v'})+'\n');engine.process.stdin.flush()
            rejected=json.loads(engine.process.stdout.readline())
            assert not rejected['ok'] and rejected['error']['code']=='LIMIT'
            with netCDF4.Dataset(path) as ds:
                physical=ds['v'][:]
                expected=physical.compressed()
            summary=engine.request(op='scan',file=source64,variable='v',tile_values=4096)['summary']
            assert summary['count']==len(expected)
            assert summary['missing']==len(raw)-len(expected)
            np.testing.assert_allclose(summary['mean'],np.mean(expected),rtol=1e-12,atol=1e-10)
            np.testing.assert_allclose(summary['population_stddev'],np.std(expected),rtol=1e-12,atol=1e-10)
            edges=[-200,0,100,250]
            actual=engine.request(op='histogram',file=source64,variable='v',edges=edges,tile_values=8192)
            counts,_=np.histogram(expected,bins=edges)
            assert actual['counts']==[str(int(n)) for n in counts]
        engine.check('NetCDF-C 1.2M values: bounded scan and NumPy histogram beyond whole-array limit',tiled_large_check)

        def mutation_check():
            generator = random.Random(20261201)
            # A valid mutation may still parse. This check tests safe termination,
            # not whether arbitrary mutations ought to be rejected.
            for _ in range(250):
                mutated = bytearray(source[:generator.randrange(len(source)+1)])
                if mutated:
                    for _ in range(generator.randrange(1, 5)):
                        mutated[generator.randrange(len(mutated))] = generator.randrange(256)
                request = {'op': 'inspect', 'file': encoded(mutated)}
                engine.process.stdin.write(json.dumps(request) + '\n')
                engine.process.stdin.flush()
                response = json.loads(engine.process.stdout.readline())
                assert isinstance(response.get('ok'), bool)
        engine.check('250 deterministic truncated/mutated input requests terminate safely', mutation_check)
    finally:
        engine.close()

report = {'netCDF4_python': netCDF4.__version__, 'NetCDF_C': netCDF4.__netcdf4libversion__,
          'SciPy': scipy.__version__, 'NumPy': np.__version__, 'cftime': cftime.__version__,
          'checks': CHECKS, 'passed': len(CHECKS), 'failed': 0,
          'scope': 'synthetic independently encoded fixtures; not a claim of complete NetCDF conformance'}
(OUT / 'report.json').write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(json.dumps({k: v for k, v in report.items() if k != 'checks'}, ensure_ascii=False))
