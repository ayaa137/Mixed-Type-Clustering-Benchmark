from pathlib import Path
import sys,os,hashlib,time,csv,math,statistics,json,shutil,io,zipfile,collections
sys.path.insert(0,"scripts")
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
out=Path(__file__).resolve().parent
root=out.parent
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def rows(p):
 with p.open(encoding="utf-8-sig",newline="") as f:return list(csv.DictReader(f))
def write(name,L):
 with (out/name).open("x",encoding="utf8",newline="") as f:
  w=csv.DictWriter(f,fieldnames=L[0].keys());w.writeheader();w.writerows(L)
def begin(stage):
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

a=root/'VisualAnalysis-M81';b=root/'VisualAnalysis-M82'
pins=['879702d4f0f3dad6be9b2a378c46e1214b21864ae3520330f92f58a895fa4f74','7deb51bb1e0bcbf236f95e57a7d794b2e543f7b04fdc152696e4547e5c19b6b6']
def confirm():
 return [manifest(p/'SHA256SUMS',p,h) for p,h in zip([a,b],pins)]
if __name__=='__main__':
 begin('inputs')
 r=confirm();print(r);write('inputs.csv',r)
