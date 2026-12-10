"""Regenerate independent floating CDF vectors; never change tracked expectations."""
from pathlib import Path
import hashlib
import json
import numpy as np
from scipy.io import netcdf_file

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'generated/float-validity'
OUTPUT.mkdir(parents=True, exist_ok=True)
vectors = json.loads((ROOT / 'tests/fixtures/float-validity.json').read_text(encoding='utf-8'))['cases']
for vector in vectors:
    path = OUTPUT / (vector['name'] + '.nc')
    with netcdf_file(path, 'w', version=2) as file:
        file.createDimension('x', len(vector['raw']))
        variable = file.createVariable('v', vector['dtype'], ('x',))
        if vector['fill'] is not None:
            variable._FillValue = np.array(vector['fill'], dtype=vector['dtype'])[()]
        if vector['explicit_full_range']:
            limit = np.finfo(vector['dtype']).max
            variable.valid_range = np.array([-limit, limit], dtype=vector['dtype'])
        variable[:] = np.array(vector['raw'], dtype=vector['dtype'])
    assert hashlib.sha256(path.read_bytes()).hexdigest() == vector['sha256'], vector['name']
    with netcdf_file(path, 'r', mmap=False) as file:
        expected = np.array(vector['raw'], dtype=vector['dtype'])
        np.testing.assert_array_equal(file.variables['v'][:], expected)
print(json.dumps({'status': 'passed', 'independent_CDF_vectors': len(vectors), 'encoder': 'SciPy netcdf_file', 'tracked_expectations_modified': False}))
