import sys,os,time,subprocess,csv,json,shutil,hashlib,psutil
from pathlib import Path
sys.path.insert(0,"scripts")
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
out=Path(__file__).resolve().parent
stop=out/"STOP"
def digest(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(262144),b""):h.update(b)
 return h.hexdigest()
def save(p,x):
 with p.open("x") as f:json.dump(x,f,indent=2)
def monitor(name,script,*args):
 assert not stop.exists()
 before=driver.resources()
 assert not stop.exists()
 t=time.monotonic();pressure=0
 with (out/(name+".log")).open("x") as log,(out/(name+"_monitor.csv")).open("x",newline="") as fp:
  w=csv.writer(fp);w.writerow(["seconds","rss_mib","peak_mib","processes","available","cpu","pagesin","pagesout","commit","free_gib","unsafe"])
  w.writerow([0,0,0,0,*before[:5],before[5]/2**30,0]);fp.flush()
  p=subprocess.Popen([guards.R,"--vanilla",str(out/script),str(out),*args],stdout=log,stderr=subprocess.STDOUT)
  try:
   while p.poll() is None:
    time.sleep(.5)
    q=guards.sample()
    assert None not in q
    free=shutil.disk_usage("..").free/2**30
    pressure=pressure+1 if guards.unsafe(q) else 0
    try:
     parent=psutil.Process(p.pid)
     mem=[v.memory_info() for v in [parent]+parent.children(recursive=True)]
     w.writerow([time.monotonic()-t,sum(v.rss for v in mem)/2**20,sum(v.peak_wset for v in mem)/2**20,len(mem),*q,free,int(guards.unsafe(q))]);fp.flush()
    except psutil.NoSuchProcess:pass
    if pressure>=4 or q[0]<120 or free<=22 or stop.exists():raise RuntimeError("controlled stop")
  except BaseException:
   if not stop.exists():save(stop,name)
   raise
  finally:p.wait()
 assert p.returncode==0 and not stop.exists(),(out/(name+".log")).read_text(errors="replace")[-800:]
 elapsed=time.monotonic()-t
 save(out/(name+"_time.json"),dict(seconds=elapsed))
 print(name,elapsed,flush=True)
def rows(path):
 with path.open(newline="") as f:yield from csv.DictReader(f)
pilot=out.parent/"VisualAnalysis-M73A"
reg=pilot/"certified"
fits=out/"fits"
def key(r):return "_".join(r[k] for k in ("dataset_id","method","seed","condition"))
def unique(records):
 d={}
 for r in records:
  k=key(r);assert k not in d,k
  d[k]=r
 return d
def validate(c,r,j):
 assert key(r)==key(j)
 assert r["start"]==" ".join(j["s"+str(i)] for i in range(7)) and r["start"]!=r["end"]
 assert (int(r["neighbors"]),float(r["min_dist"]))==dict(default=(15,.1),nn5=(5,.1),nn30=(30,.1),md01=(15,.01),md30=(15,.30))[r["condition"]]
 assert digest(c)==r["coordinate_sha256"]
 assert 0<=float(r["local"])<=1 and abs(float(r["global_rank"]))<=1
 assert r["minority"]=="NA" or 0<=float(r["minority"])<=1
def registry():
 m=pilot/"SHA256SUMS"
 assert digest(m)=="2fd0bd35001c6237fe839fe431a126759572a08b5f5399ba65ce390a0b8a2638"
 lines=m.read_text().splitlines();assert len(lines)==162
 for l in lines:
  h,f=l.split("  ",1);assert digest(pilot/f)==h,f
 for name in ("registration.json","pilot_freeze.json"):
  for f,h in json.loads((reg/name).read_text()).items():assert digest(reg/f)==h
 assert digest(Path("scripts/visual_m6_diagnostics.R"))=="9c77c63daa4ed3051c716e817bafa8496458c97edbb1ac4c170356b0d9e67f52"
 sel=list(rows(reg/"selection.csv"))
 ids=[r["dataset_id"] for r in sel if r["certify"]=="FALSE"]
 J=unique(rows(reg/"schedule.csv"))
 P=unique(r for r in rows(pilot/"pilot_scores.csv") if r["condition"]!="replay")
 assert len(ids)==20 and len(J)==288 and len(P)==48
 for k,r in P.items():
  id=r["dataset_id"];assert id not in ids
  tag=k[len(id)+1:]
  assert list(rows(reg/id/(tag+".result.csv")))==[r]
  validate(reg/id/(tag+".csv"),r,J[k])
 B={k:j for k,j in J.items() if j["dataset_id"] in ids}
 assert len(B)==240 and set(B)|set(P)==set(J)
 return ids,J,P,B
def scan(folder,B):
 names={p.name for p in folder.iterdir()}
 assert names==set(list(B)[:len(names)]),"unexpected or non-prefix checkpoint"
 for k in list(B)[:len(names)]:
  f=folder/k
  assert {p.name for p in f.iterdir()}=={"coordinates.csv","result.csv","seal"}
  c=f/"coordinates.csv";r=f/"result.csv"
  assert (f/"seal").read_text().splitlines()==[digest(c),digest(r)]
  data=list(rows(r));assert len(data)==1
  validate(c,data[0],B[k])
 return len(names)
def test():
 driver.resources()
 ids,J,P,B=registry()
 assert not fits.exists()
 t=out/"resume_tests";t.mkdir()
 k=next(iter(P));id=P[k]["dataset_id"];tag=k[len(id)+1:]
 def fixture(name,mode):
  f=t/name;f.mkdir()
  assert scan(f,{k:J[k] for k in P})==0
  b=f/(k if mode!="extra" else "unexpected");b.mkdir()
  c=b/"coordinates.csv";r=b/"result.csv"
  shutil.copyfile(reg/id/(tag+".csv"),c)
  shutil.copyfile(reg/id/(tag+".result.csv"),r)
  if mode!="incomplete":
   with (b/"seal").open("x") as fp:fp.write((digest(c) if mode!="bad" else "0"*64)+"\n"+digest(r)+"\n")
  return f
 good=fixture("valid","ok")
 assert scan(good,{k:J[k] for k in P})==1
 for mode in ("bad","incomplete","extra"):
  f=fixture(mode,mode)
  try:scan(f,{k:J[k] for k in P})
  except AssertionError:continue
  raise RuntimeError(mode)
 try:unique([P[k],P[k]])
 except AssertionError:pass
 else:raise RuntimeError("duplicate")
 subprocess.run([sys.executable,"-B",str(out/"production.py"),"check"],check=True)
 save(out/"certified.json",{f:digest(out/f) for f in ("protocol.md","production.py","worker.R")})
 print("PASS 162 pilot files, 48 keys, duplicate, incomplete, unexpected, corruption, fresh-process resume",flush=True)
def run(action):
 driver.resources()
 ids,J,P,B=registry()
 pins=json.loads((out/"certified.json").read_text())
 if action=="start":fits.mkdir()
 assert fits.is_dir() and not stop.exists()
 n=scan(fits,B)
 print("verified prefix",n,flush=True)
 for i,id in enumerate(ids):
  if n>=12*(i+1):continue
  assert all(digest(out/k)==v for k,v in pins.items())
  monitor(id+"_"+str(n),"worker.R",id)
  n=scan(fits,B);assert n==12*(i+1)
  print("verified",n,"of 240",flush=True)
if __name__=="__main__":
 action=sys.argv[1]
 if action=="test":test()
 elif action=="check":
  ids,J,P,B=registry()
  assert scan(out/"resume_tests"/"valid",{k:J[k] for k in P})==1
 elif action in ("start","resume"):run(action)
 else:raise ValueError()
