import concurrent.futures, hashlib, json, pathlib, subprocess, sys, time
ROOT=pathlib.Path(__file__).resolve().parent
DATA=json.loads((ROOT/'upstream-models.json').read_text());OUT=ROOT/'release';OUT.mkdir(exist_ok=True)

def asset(a):
    name=a['file'].replace('/','--');f=OUT/name
    if not f.exists():
        candidates=[a['url'],*a.get('mirrors',[])];err=None
        for u in candidates:
            try:
                subprocess.run(['curl','--fail','--location','--retry','2','--connect-timeout','25','--max-time','1200','--silent','--show-error',u,'-o',str(f)+'.part'],check=True)
                pathlib.Path(str(f)+'.part').rename(f);break
            except Exception as e:err=e
        if not f.exists():raise RuntimeError(f'Download failed {name}: {err}')
    if f.stat().st_size!=a['bytes']:raise RuntimeError(f'Size mismatch {name}')
    with f.open('rb') as h:actual=hashlib.file_digest(h,'sha256').hexdigest()
    if actual!=a['sha256']:raise RuntimeError(f'Hash mismatch {name}')
    print('Verified',name,a['bytes'],flush=True);return f
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as p:files=list(p.map(asset,DATA))
print('All',len(files),'model assets verified; total',sum(f.stat().st_size for f in files),flush=True)
