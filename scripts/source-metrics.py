"""Conservative runtime SLOC: exclude tests, generated code, declarations and assets."""
from pathlib import Path
import json
ROOT=Path(__file__).resolve().parents[1]
files=[]
for folder in [ROOT, ROOT/'api', ROOT/'bridge', ROOT/'sdk', ROOT/'web']:
    for path in sorted(folder.iterdir()):
        if not path.is_file() or path.suffix not in ['.mbt','.mjs']:
            continue
        if 'test' in path.name or 'generated' in path.name:
            continue
        in_comment=False
        count=0
        for line in path.read_text(encoding='utf-8-sig').splitlines():
            text=line.strip()
            if in_comment:
                if '*/' in text: in_comment=False
                continue
            if text.startswith('/*'):
                in_comment='*/' not in text
                continue
            if not text or text.startswith('//'): continue
            count+=1
        files.append({'path':path.relative_to(ROOT).as_posix(),'sloc':count,'language':'MoonBit' if path.suffix=='.mbt' else 'JavaScript'})
report={'method':'nonblank non-comment runtime source lines; braces count as source lines',
        'excluded':['tests','reference fixtures','generated files','type declaration files','dependencies','build scripts','examples','HTML/CSS','documentation'],
        'total':sum(f['sloc'] for f in files),'moonbit':sum(f['sloc'] for f in files if f['language']=='MoonBit'), 'files':files}
target=ROOT/'generated/source-metrics.json'
target.parent.mkdir(exist_ok=True)
target.write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report))
