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
def pilot():
 frozen=json.loads((out/"registration.json").read_text())
 assert all(digest(out/k)==v for k,v in frozen.items())
 assert digest(Path("scripts/visual_m6_diagnostics.R"))=="9c77c63daa4ed3051c716e817bafa8496458c97edbb1ac4c170356b0d9e67f52"
 ids=[r["dataset_id"] for r in rows(out/"selection.csv") if r["certify"]=="TRUE"]
 assert len(ids)==4
 m=Path("../VisualReport-M63-final/SHA256SUMS")
 assert digest(m)=="4c221ea4b2e9173d365c25544aa852575fd609c1b7c8161ff8f1f439684bfb2d"
 sup=Path("../VisualAnalysis-M63-final/supervised.csv")
 assert digest(sup)+"  "+sup.as_posix()[3:] in m.read_text().splitlines()
 expected=[r for r in rows(sup) if r["dataset_id"] in ids and r["reference"]=="gower" and r["condition"]=="fixed" and r["k"]=="15"]
 assert len(expected)==8
 with (out/"expected.csv").open("x",newline="") as f:
  w=csv.DictWriter(f,fieldnames=expected[0].keys());w.writeheader();w.writerows(expected)
 pins={f:digest(out/f) for f in ["pilot.R","supervisor.py","expected.csv",*frozen]}
 save(out/"pilot_freeze.json",pins)
 for id in ids:
  assert all(digest(out/k)==v for k,v in pins.items())
  monitor(id,"pilot.R",id)
  assert len(list(rows(out/id/"scores.csv")))==14
if __name__=="__main__":
 if sys.argv[1]=="register":
  monitor("register","register.R")
  save(out/"registration.json",{f:digest(out/f) for f in ["protocol.md","register.R","selection.csv","states.csv","schedule.csv"]})
 elif sys.argv[1]=="pilot":pilot()
 else:raise ValueError()
