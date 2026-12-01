"""Consume a local archive or published registry module; never publish anything."""
from pathlib import Path
import argparse
import json
import re
import subprocess
import sys
import tempfile
import zipfile

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--registry',action='store_true',help='Install the manifest version from Mooncakes without local workspace overrides')
args=parser.parse_args()
manifest=(ROOT/'moon.mod').read_text(encoding='utf-8')
version=re.search(r'^version\s*=\s*"([^"]+)"',manifest,re.M)[1]
archive=ROOT/'_build/publish'/f'zhangbowen2006-mooncdf-{version}.zip'
module='zhangbowen2006/mooncdf'
parent=ROOT/'generated'/('registry-consumer' if args.registry else 'package-consumer')
parent.mkdir(parents=True,exist_ok=True)
folder=Path(tempfile.mkdtemp(prefix='check-',dir=parent))
source=folder/'source';consumer=folder/'consumer'
consumer.mkdir()
if args.registry:
    # Refuse an enclosing workspace rather than accidentally testing a local member.
    for ancestor in [consumer,*consumer.parents]:
        for filename in ['moon.work','moon.work.json']:
            assert not (ancestor/filename).exists(),f'registry test must not use a workspace: {ancestor/filename}'
    assert not source.exists()
    (consumer/'moon.mod').write_text('name = "mooncdf_release/consumer"\n',encoding='utf-8')
    subprocess.run(['moon','add',f'{module}@{version}'],cwd=consumer,check=True)
else:
    source.mkdir()
    with zipfile.ZipFile(archive) as package:
        names=package.namelist()
        for name in names:
            normalized=name.replace('\\','/')
            destination=(source/normalized).resolve()
            assert destination.is_relative_to(source.resolve()),name
            assert not set(Path(normalized).parts)&{'.git','.mooncakes','generated','node_modules','tests','web','sdk'},name
            destination.parent.mkdir(parents=True,exist_ok=True)
            if not name.endswith('/'):
                destination.write_bytes(package.read(name))
    for required in ['LICENSE','NOTICE','docs/licenses/Apache-2.0.txt','docs/licenses/Unicode-License.txt']:
        assert (source/required).is_file(),required
    (folder/'moon.work').write_text('members = ["source", "consumer"]\n',encoding='utf-8')
    (consumer/'moon.mod').write_text(f'name = "mooncdf_release/consumer"\nimport {{ "zhangbowen2006/mooncdf@{version}" }}\n',encoding='utf-8')
(consumer/'moon.pkg').write_text('import { "zhangbowen2006/mooncdf" @cdf } for "test"\n',encoding='utf-8')
(consumer/'consumer_test.mbt').write_text('''
test "public raw CDF-5 interface preserves the exact unsigned maximum" {
  let doc : @cdf.Document = {format:@cdf.Cdf5,dimensions:[],attributes:[],variables:[
    {name:"id",data_type:@cdf.UInt64,dimensions:[],attributes:[],values:[@cdf.Unsigned(18446744073709551615UL)]}]}
  let dataset = @cdf.open_bytes(@cdf.write_bytes(doc))
  assert_eq(dataset.values("id"),[@cdf.Unsigned(18446744073709551615UL)])
}
test "public text, CSV and numeric operations work without repository helpers" {
  let text = @cdf.encode_text([1L],["北京"],8)
  assert_eq(@cdf.decode_text(text).values,["北京"])
  let csv = @cdf.block_csv(text)
  assert_eq(@cdf.parse_block_csv(csv,@cdf.Char8,[1L,8L]).values,text.values)
  let histogram = @cdf.histogram_values([Some(1.0),Some(2.0),None],[0,1,2])
  assert_eq(histogram.counts,[0L,2L])
}
test "public CF calendar accepts real year-zero origins" {
  let units = @cdf.parse_time_units("days since 0000-1-1",calendar=@cdf.NoLeap)
  assert_eq(@cdf.decode_time(730000,units).format(),"2000-01-01T00:00:00.000000")
}
test "public packing rejects fill collisions at Float32 storage precision" {
  let attrs : Array[@cdf.Attribute] = [{name:"_FillValue",data_type:@cdf.Float32,values:[@cdf.Real(0.1)]}]
  assert_true(try {ignore(@cdf.pack_physical([Some(0.1)],@cdf.Float32,attrs));false} catch {_ => true})
  assert_eq(@cdf.pack_physical([None],@cdf.Float32,attrs).length(),1)
}
test "public moments retain extreme magnitudes and empty array reductions" {
  let summary = @cdf.summarize([Some(1.0e-200),Some(-1.0e-200)])
  assert_true(summary.population_stddev is Some(sd) && (sd / 1.0e-200 - 1.0).abs() < 1.0e-14)
  let reduced = @cdf.reduce_physical([2000000L,0L],[],[0],@cdf.Mean)
  assert_eq(reduced.shape,[0L])
  assert_eq(reduced.values,[])
}
''',encoding='utf-8')
targets=['js','wasm','wasm-gc']+(['native'] if sys.platform=='linux' else [])
checks=[]
for target in targets:
    result=subprocess.run(['moon','test','--target',target,'--deny-warn','-p','mooncdf_release/consumer'],cwd=consumer,
                          check=True,capture_output=True,text=True,encoding='utf-8')
    print(result.stdout,end='')
    assert 'Total tests: 5, passed: 5, failed: 0' in result.stdout+result.stderr
    checks.append({'target':target,'passed':5,'failed':0})
if args.registry:
    installed=consumer/'.mooncakes'/module
    installed_manifest=(installed/'moon.mod').read_text(encoding='utf-8')
    assert re.search(r'^version\s*=\s*"([^"]+)"',installed_manifest,re.M)[1]==version
    for required in ['LICENSE','NOTICE','docs/licenses/Apache-2.0.txt','docs/licenses/Unicode-License.txt']:
        assert (installed/required).is_file(),required
    report={'version':version,'module':module,'source':'published registry','checks':checks,
            'consumer':str(consumer),'local_source_override':False,'installed_manifest':str(installed/'moon.mod')}
else:
    report={'version':version,'local_archive':archive.name,'source':'unpublished local archive',
            'files':len(names),'checks':checks,'private_and_cache_directories_absent':True}
report_path=parent/'report.json'
report_path.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report))
print('Report: '+str(report_path))
