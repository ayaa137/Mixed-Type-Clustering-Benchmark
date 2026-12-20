from pathlib import Path
import sys,os,hashlib,time,csv,math,statistics,json,shutil,io,zipfile,collections
sys.path.insert(0,"scripts")
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
out=Path(__file__).resolve().parent
configured = os.getenv("VISUAL_EVIDENCE_ROOT", "").strip()
root = Path(configured).resolve() if configured else out.parent
if configured and (not Path(configured).is_absolute() or not root.is_dir()):
 raise SystemExit("Set VISUAL_EVIDENCE_ROOT to an existing absolute directory")
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def rows(p):
 with p.open(encoding="utf-8-sig",newline="") as f:return list(csv.DictReader(f))
def write(name,L):
 with (out/name).open("x",encoding="utf8",newline="") as f:
  w=csv.DictWriter(f,fieldnames=L[0].keys());w.writeheader();w.writerows(L)
def begin(stage):
 assert sha(out/"protocol.md")=="1bac03559cd0b574dcecf13b0de8aee20c14ce44c8ad9f135edfa43c58d1ddf2"
 global last,bad,log
 q=driver.resources()
 log=(out/(stage+"_resources.csv")).open("x",newline="")
 csv.writer(log).writerow(["time","available","cpu","pagesin","pagesout","commit","free_gib"])
 last=time.monotonic();bad=0;csv.writer(log).writerow([time.time(),*q[:5],q[5]/2**30]);log.flush()
def guard():
 global last,bad
 if time.monotonic()-last<.5:return
 last=time.monotonic();q=guards.sample()
 assert None not in q
 free=shutil.disk_usage("..").free/2**30
 csv.writer(log).writerow([time.time(),*q,free]);log.flush()
 bad=bad+1 if guards.unsafe(q) else 0
 assert bad<4 and q[0]>=120 and free>22 and not (out/"STOP").exists()
def manifest(path,base,pin):
 assert sha(path)==pin,path.name
 seen=set()
 for line in path.read_text().splitlines():
  h,k=line.split(None,1);p=(base/k).resolve()
  assert p.is_relative_to(base.resolve()) and p not in seen and sha(p)==h,k
  seen.add(p);guard()
 return dict(source=path.parent.name+"/"+path.name,sha256=pin,entries=len(seen))
m=root/"VisualAnalysis-M6-final";d=root/"VisualAnalysis-M63-final"
def stream(p):
 with p.open(encoding="utf-8-sig",newline="") as f:yield from csv.DictReader(f)

import visual_m63_check as c
a=root/'VisualAnalysis-M81'
cases=rows(a/'cases.csv')
def diag(i):return root/'VisualDiagnostics-M63-production'/'completed'/i
def chosen(p,m):
 return [r for r in stream(p) if r['reference']=='gower' and r['method']==m and r['condition']=='fixed' and r['k']=='15']
def verify():
 assert sha(a/'SHA256SUMS')=='879702d4f0f3dad6be9b2a378c46e1214b21864ae3520330f92f58a895fa4f74'
 for p in (a/'cases.csv',a/'selection_trace.csv',a/'datasets.csv',a/'protocol.md'):
  assert sha(p)+'  '+p.name in (a/'SHA256SUMS').read_text().splitlines()
 assert sha(d/'checkpoint_inventory.csv')=='9bebda1e9a8619b73d91ed0b9a0c2a3381a66b4d7866fb707943aaa10cea6fd3'
 ids=[x['dataset_id'] for x in cases]
 assert len(ids)==len(set(ids))==14
 reg=c.registry();cfg=c.identity('production')
 trace=[(x['role'],x['dataset_id']) for x in stream(a/'selection_trace.csv') if x['rank']=='1']
 assert sorted(trace)==sorted((x['role'],x['dataset_id']) for x in cases)
 ds={x['dataset_id']:x for x in stream(a/'datasets.csv') if x['dataset_id'] in ids}
 inv=collections.defaultdict(list)
 for r in stream(d/'checkpoint_inventory.csv'):
  if r['dataset_id'] in ids:inv[r['dataset_id']].append(r)
 for x,i in zip(cases,ids):
  guard();r=reg[i];p=diag(i)
  for t in (ds[i],r):
   for k in x.keys()&t.keys():assert x[k]==t[k],(i,k)
  src=c.inputs(r)
  for f,h in [('metadata.yml','metadata'),('manifest.csv','manifest')]:assert sha(src['labels'].parent/f)==r[h+'_sha256']
  assert hashlib.sha256('\n'.join(r[k] for k in 'checkpoint_key famd_coordinate_sha256 umap_coordinate_sha256 fidelity_sha256 provenance_sha256'.split()).encode()).hexdigest()==r['seal']
  assert len(inv[i])==len(set(z['file'] for z in inv[i]))==16
  for z in inv[i]:assert sha(p/z['file'])==z['sha256']
  c.sealed(p,r,cfg)
  yield x,src
if __name__=='__main__':
 begin('identity')
 for x,s in verify():print(x['dataset_id'])
