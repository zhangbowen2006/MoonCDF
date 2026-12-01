"""Generate our synthetic Classic fixtures with the independent NetCDF-C library."""
from pathlib import Path
import hashlib
import json
import numpy as np
import netCDF4

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / 'generated' / 'reference'
TARGET.mkdir(parents=True, exist_ok=True)
CASES = []


def snapshot(name, build, format_name):
    path = TARGET / (name + '.nc')
    with netCDF4.Dataset(path, 'w', format=format_name) as dataset:
        build(dataset)
    with netCDF4.Dataset(path) as dataset:
        dataset.set_auto_maskandscale(False)
        expected = {}
        for key, variable in dataset.variables.items():
            array = np.asarray(variable[:]).reshape(-1)
            if array.dtype.kind == 'S':
                expected[key] = {'kind': 'char', 'values': [int(x) for x in array.view('u1')]}
            elif array.dtype.kind in 'iu':
                expected[key] = {'kind': 'signed' if array.dtype.kind == 'i' else 'unsigned',
                                 'values': [str(int(x)) for x in array]}
            else:
                expected[key] = {'kind': 'real', 'values': [float(x) for x in array]}
        record = {'name': name, 'file': path.name, 'format': format_name,
                  'bytes': path.stat().st_size,
                  'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                  'variables': expected}
        CASES.append(record)


def fixed(dataset):
    dataset.createDimension('x', 3)
    dataset.title = 'Independent NetCDF-C fixture'
    for name, dtype, values in [
        ('byte', 'i1', [-128, 0, 127]), ('short', 'i2', [-32768, 1, 32767]),
        ('integer', 'i4', [-2147483648, 42, 2147483647]),
        ('single', 'f4', [-1.5, 0, 3.25]), ('double', 'f8', [-0.125, 0, 1e50]),
        ('characters', 'S1', [b'a', b'\x00', b'z']),
    ]:
        dataset.createVariable(name, dtype, ('x',))[:] = np.asarray(values, dtype=dtype)
    if dataset.file_format == 'NETCDF3_64BIT_DATA':
        for name, dtype, values in [
            ('ubyte', 'u1', [0, 128, 255]), ('ushort', 'u2', [0, 32768, 65535]),
            ('uint', 'u4', [0, 2147483648, 4294967295]),
            ('int64', 'i8', [-9223372036854775807, 0, 9223372036854775807]),
            ('uint64', 'u8', [0, 9223372036854775808, 18446744073709551615]),
        ]:
            dataset.createVariable(name, dtype, ('x',))[:] = np.asarray(values, dtype=dtype)


def records(dataset):
    dataset.createDimension('time', None)
    dataset.createDimension('station', 2)
    dataset.createVariable('quality', 'i1', ('time',))[:] = [1, 2, -3]
    dataset.createVariable('height', 'f8', ('station',))[:] = [50, 100]
    temperature = dataset.createVariable('temperature', 'i2', ('time', 'station'), fill_value=-999)
    temperature.set_auto_maskandscale(False)
    temperature[:] = [[10, 20], [-999, 40], [50, 60]]
    temperature.scale_factor = np.float64(.1)
    temperature.add_offset = np.float64(273.15)
    temperature.units = 'K'


def single(dtype):
    def build(dataset):
        dataset.createDimension('time', None)
        variable = dataset.createVariable('v', dtype, ('time',))
        values = [b'a', b'b', b'c', b'd', b'e'] if dtype == 'S1' else [1, 2, 3, 4, 5]
        variable[:] = np.asarray(values, dtype=dtype)
    return build


def empty_records(dataset):
    dataset.createDimension('time', None)
    dataset.createDimension('x', 3)
    dataset.createVariable('quality', 'i1', ('time',))
    dataset.createVariable('value', 'f8', ('time', 'x'))


def unicode_names(dataset):
    dataset.createDimension('经度', 2)
    variable = dataset.createVariable('café', 'i4', ('经度',))
    variable.long_name = 'NFC names and UTF-8 metadata'
    variable[:] = [12, 34]


def mb_value(value, kind):
    if kind == 'signed':
        return 'Signed(' + value + 'L)'
    if kind == 'unsigned':
        return 'Unsigned(' + value + 'UL)'
    if kind == 'char':
        return f'Character({value})'
    text = repr(value)
    if 'e' in text:
        mantissa, exponent = text.split('e')
        if '.' not in mantissa:
            mantissa += '.0'
        text = mantissa + 'e' + exponent.lstrip('+')
    return 'Real(' + text + ')'


for format_name, prefix in [('NETCDF3_CLASSIC', 'cdf1'),
                            ('NETCDF3_64BIT_OFFSET', 'cdf2'),
                            ('NETCDF3_64BIT_DATA', 'cdf5')]:
    snapshot(prefix + '-empty', lambda _: None, format_name)
    snapshot(prefix + '-fixed', fixed, format_name)
    snapshot(prefix + '-records', records, format_name)
    for dtype in ['i1', 'i2', 'S1'] + (['u1', 'u2'] if prefix == 'cdf5' else []):
        snapshot(prefix + '-single-' + dtype, single(dtype), format_name)
    snapshot(prefix + '-empty-records', empty_records, format_name)
    snapshot(prefix + '-unicode', unicode_names, format_name)

out = ['///|', 'fn reference_hex(text : String) -> Bytes {',
       '  let digits = text.to_array()',
       '  fn nibble(c : Char) -> Int {',
       "    if c >= '0' && c <= '9' { c.to_int() - 48 } else { c.to_int() - 87 }",
       '  }',
       '  Bytes::makei(digits.length() / 2, fn(i) {',
       '    (nibble(digits[2 * i]) * 16 + nibble(digits[2 * i + 1])).to_byte()',
       '  })', '}', '']
for case in CASES:
    encoded = (TARGET / case['file']).read_bytes().hex()
    out.extend(['///|', f'test "NetCDF-C reference {case["name"]}" {{',
                '  let dataset = open_bytes(reference_hex("' + encoded + '"))'])
    if not case['variables']:
        out.append('  assert_eq(dataset.variables().length(), 0)')
    for name, expected in case['variables'].items():
        values = ', '.join(mb_value(v, expected['kind']) for v in expected['values'])
        out.append('  assert_eq(dataset.values(' + json.dumps(name, ensure_ascii=False) + '), [' + values + '])')
    out.extend(['}', ''])
(ROOT / 'reference_wbtest.mbt').write_text('\n'.join(out), encoding='utf-8', newline='\n')
(TARGET / 'manifest.json').write_text(json.dumps({
    'netCDF4_python': netCDF4.__version__, 'netCDF_C': netCDF4.__netcdf4libversion__,
    'numpy': np.__version__, 'cases': CASES,
    'scope': 'project-authored synthetic datasets independently encoded by NetCDF-C',
}, indent=2, ensure_ascii=False) + '\n', encoding='utf-8', newline='\n')
print(json.dumps({'independent_cases': len(CASES), 'NetCDF_C': netCDF4.__netcdf4libversion__}))
