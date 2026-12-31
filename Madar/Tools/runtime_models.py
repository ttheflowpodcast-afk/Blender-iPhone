"""Developer utility. Download only explicit pins or check a local model folder. No model is bundled."""
import argparse,json,hashlib,subprocess,tempfile,shutil
from pathlib import Path
manifest=Path('Madar/Resources/RuntimeModels.json')
def sha(file):
    with file.open('rb') as stream:
        h=hashlib.sha256()
        for block in iter(lambda:stream.read(1048576),b''): h.update(block)
        return h.hexdigest()
def parts(folder):
    return [dict(name=p.relative_to(folder).as_posix(),sha256=sha(p),size=p.stat().st_size)
            for p in sorted(folder.rglob('*')) if p.is_file()]
if __name__=='__main__':
    cli=argparse.ArgumentParser()
    cli.add_argument('model',choices=['qwen','whisper','x2'])
    cli.add_argument('folder',type=Path)
    cli.add_argument('--fetch',action='store_true')
    cli.add_argument('--pin-converted',action='store_true',help='Only after --compare on Mac. Review and rebuild app.')
    args=cli.parse_args()
    rows=json.loads(manifest.read_text())
    m=next(x for x in rows if x['id']==args.model)
    root=args.folder
    if args.pin_converted:
        if args.model!='x2' or args.fetch:raise ValueError()
        current=parts(root)
        if {f['name'] for f in current}!={f['name'] for f in m['files']}:raise ValueError()
        m['files']=current
        manifest.write_text(json.dumps(rows,indent=2)+'\n')
    for part in m['files']:
        f=root/part['name']
        if args.fetch and not f.exists():
            if not part.get('source'):raise SystemExit('Use esrgan.py --convert, then --compare first')
            f.parent.mkdir(parents=True,exist_ok=True)
            with tempfile.TemporaryDirectory(dir=f.parent) as d:
                temp=Path(d)/'source'
                subprocess.run(['curl','--proto','=https','--proto-redir','=https','-fLsS','--retry','2','-o',str(temp),part['source']],check=True)
                if temp.stat().st_size!=part['size'] or sha(temp)!=part['sha256']:raise ValueError(f.name)
                with temp.open('rb') as a,f.open('xb') as b:shutil.copyfileobj(a,b)
        if f.is_symlink() or f.stat().st_size!=part['size'] or sha(f)!=part['sha256']:raise ValueError(f.name)
    print('RUNTIME_PINS_PASS',m['id'],len(m['files']),sum(f['size'] for f in m['files']))
