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
 assert sha(out/"protocol.md")=="b23b0e18ade429b9def506cb84ac8775b26611356463889bb936fac51c9820a7"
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
scores="famd_local umap_local famd_global_rank umap_global_rank".split()
flags="all_four both_local both_global_rank famd_local_win discordant".split()
factors="K n p composition BarOmega PiLow".split()
refs=["gower","rms","unordered"];ks=["5","10","15","20","30","relative"]
focus=["v2_s217","v2_s219","v2_s220"]
def source():
 pins=[manifest(m/"SHA256SUMS",m,"32bd692d459a3adef9a0d6ac7c546d5c91dec5c7e7fceb18653f2c8319f8ed8a"),
 manifest(root/"VisualReport-M63-final"/"SHA256SUMS",root,"4c221ea4b2e9173d365c25544aa852575fd609c1b7c8161ff8f1f439684bfb2d"),
 manifest(d/"AUDIT_SHA256SUMS",d,"48c4f0bb0ad8cbb5ea68f4ac055764f6258fd44bd8beafade91db38909d47e30"),
 manifest(root/"VisualAnalysis-M7-consolidated"/"SHA256SUMS",root/"VisualAnalysis-M7-consolidated","f01d8474a71949d263bb2c7fea598ec2812112f9fe1bbf47c6b317ca07dd53ea")]
 return pins
