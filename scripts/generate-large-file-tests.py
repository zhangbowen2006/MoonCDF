"""Generate legal boundary inputs with independent NetCDF-C, not MoonCDF.

The data are authored test vectors. They are not observations or third-party
samples. Run `node --max-old-space-size=2048 tests/large-files.mjs` afterwards.
"""
from pathlib import Path
import hashlib
import json
import sys

import netCDF4
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'generated' / 'large-files'
OUT.mkdir(parents=True, exist_ok=True)
LIMIT = 64 * 1024 * 1024


def write(name, count):
    path = OUT / name
    with netCDF4.Dataset(path, 'w', format='NETCDF3_64BIT_DATA') as dataset:
        dataset.createDimension('x', count)
        variable = dataset.createVariable('v', 'u1', ('x',))
        variable[65533:65541] = np.arange(11, 19, dtype='u1')
        variable[-8:] = np.arange(201, 209, dtype='u1')
    # Establish the expected values through the independent implementation.
    with netCDF4.Dataset(path) as dataset:
        dataset.set_auto_maskandscale(False)
        variable = dataset.variables['v']
        assert variable.dtype == np.dtype('u1')
        assert variable[-8:].tolist() == list(range(201, 209))
        assert variable[65533:65541].tolist() == list(range(11, 19))
    with path.open('rb') as stream:
        checksum = hashlib.file_digest(stream, 'sha256').hexdigest()
    return {
        'name': name, 'values': count, 'bytes': path.stat().st_size,
        'sha256': checksum,
        'tail_start': count - 8, 'tail_values': list(range(201, 209)),
        'cross_start': 65533, 'cross_values': list(range(11, 19)),
    }


reference = write('independent-20MiB.nc', 20 * 1024 * 1024)
header = reference['bytes'] - reference['values']
at_limit = write('independent-64MiB.nc', LIMIT - header)
over = write('independent-over64MiB.nc', LIMIT - header + 4)
assert at_limit['bytes'] == LIMIT
assert over['bytes'] == LIMIT + 4
report = {
    'generator': {
        'python': sys.version.split()[0],
        'netCDF4_python': netCDF4.__version__,
        'NetCDF_C': netCDF4.getlibversion(),
        'NumPy': np.__version__,
    },
    'scope': 'legal independent CDF-5 boundary vectors; whole-file in-memory mode, not streaming I/O',
    'file_limit_bytes': LIMIT,
    'files': [reference, at_limit, over],
}
(OUT / 'inputs.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
print(json.dumps(report))
