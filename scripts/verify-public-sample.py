"""Verify a real public CCSM sample, without redistributing third-party data.

The download is optional and stored only below generated/. Exact bytes are pinned
by SHA-256. Availability or future licensing cannot be inferred from this script.
"""
from pathlib import Path
import base64
import hashlib
import json
import subprocess
import urllib.request
import netCDF4
import numpy as np
import cftime

ROOT=Path(__file__).resolve().parents[1]
TARGET=ROOT/'generated/public-sample'
TARGET.mkdir(parents=True,exist_ok=True)
SOURCE='https://archive.unidata.ucar.edu/software/netcdf/examples/sresa1b_ncar_ccsm3-example.nc'
EXPECTED='2c2047ee329654f3bebf0a4b0d99eada50f1183728a3c7c129b0bc50d404511b'
path=TARGET/'ccsm.nc'
if not path.exists():
    with urllib.request.urlopen(SOURCE,timeout=60) as response:
        data=response.read(8*1024*1024+1)
    if len(data)>8*1024*1024: raise RuntimeError('sample download exceeds budget')
    path.write_bytes(data)
data=path.read_bytes()
assert hashlib.sha256(data).hexdigest()==EXPECTED,'public source changed: review before updating the hash'
encoded=base64.b64encode(data).decode('ascii')
results=[]
for backend in ['js','wasm-gc']:
    process=subprocess.Popen(['node','tests/reference-worker.mjs',backend],cwd=ROOT,stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE,text=True,encoding='utf-8',bufsize=1)
    def call(**request):
        process.stdin.write(json.dumps(request)+'\n');process.stdin.flush()
        response=json.loads(process.stdout.readline())
        assert response['ok'],response
        return response['result']
    try:
        metadata=call(op='inspect',file=encoded)['metadata']
        assert metadata['format']=='CDF-1'
        assert len(metadata['variables'])==12
        with netCDF4.Dataset(path) as reference:
            reference.set_auto_maskandscale(False)
            for name,variable in reference.variables.items():
                start=[0]*variable.ndim
                count=[min(3,n) for n in variable.shape]
                selection=tuple(slice(0,c) for c in count)
                actual=call(op='read',file=encoded,variable=name,start=start,count=count)['values']
                expected=np.asarray(variable[selection]).reshape(-1)
                if expected.dtype.kind in 'iu': assert actual==[str(int(v)) for v in expected]
                else: np.testing.assert_allclose(np.asarray(actual,dtype='f8'),expected,rtol=0,atol=0,equal_nan=True,err_msg=name)
                results.append({'backend':backend,'check':'public CCSM slice '+name,'passed':True})
            time=reference['time']
            expected=cftime.num2date(time[:],time.units,calendar=time.calendar)
            actual=call(op='times',file=encoded,variable='time')['values']
            assert actual==[d.strftime('%Y-%m-%dT%H:%M:%S.')+f'{d.microsecond:06d}' for d in expected]
            results.append({'backend':backend,'check':'real unpadded year-zero CF time','passed':True})
        # This historical sample has tas:coordinates="height", but no height
        # variable. Keep the default conservative: do not invent coordinates.
        temperature=next(v for v in metadata['variables'] if v['name']=='tas')
        coordinate_attribute=next(a for a in temperature['attributes'] if a['name']=='coordinates')
        assert bytes(coordinate_attribute['values']).rstrip(b'\0')==b'height'
        process.stdin.write(json.dumps({'op':'project','file':encoded,'names':['tas']})+'\n');process.stdin.flush()
        rejection=json.loads(process.stdout.readline())
        assert not rejection['ok'] and 'height' in rejection['error']['message']
        # Explicitly repair the dangling reference on an in-memory copy only.
        # Original data and its SHA-256 remain untouched.
        attributes=[a for a in temperature['attributes'] if a['name']!='coordinates']
        repaired=call(op='variable_attributes',file=encoded,variable='tas',attributes=attributes)['file']
        projected=call(op='project',file=repaired,names=['tas'])['file']
        subset=call(op='subset',file=projected,selections=[{'dimension':'lat','start':60,'count':4},{'dimension':'lon','start':120,'count':5}])['file']
        output=TARGET/(backend+'-temperature-region.nc')
        output.write_bytes(base64.b64decode(subset))
        with netCDF4.Dataset(path) as reference,netCDF4.Dataset(output) as actual:
            reference.set_auto_maskandscale(False);actual.set_auto_maskandscale(False)
            np.testing.assert_array_equal(actual['tas'][:],reference['tas'][:,60:64,120:125])
            assert all(name in actual.variables for name in ['lat','lon','time','lat_bnds','lon_bnds','time_bnds'])
        results.append({'backend':backend,'check':'public CCSM projection, dependency retention and region rewrite','passed':True})
    finally:
        process.stdin.close()
        assert process.wait(timeout=10)==0
report={'source':SOURCE,'sha256':EXPECTED,'bytes':len(data),'checks':results,'passed':len(results),'failed':0,
        'source_metadata_issue':'tas references an absent height coordinate. Default projection rejects it. Projection is verified after explicitly removing that dangling reference from an in-memory copy; the original file is unchanged.',
        'attribution':'Unidata public example from CCSM; original sample is not committed or included in distribution archives'}
(TARGET/'report.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps({k:v for k,v in report.items() if k!='checks'}))
