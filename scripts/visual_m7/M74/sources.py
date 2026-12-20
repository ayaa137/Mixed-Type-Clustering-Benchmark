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
g=root/"VisualAnalysis-M72"; a=root/"VisualAnalysis-M73A"; b=root/"VisualAnalysis-M73B"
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
if __name__=="__main__":
 value = os.getenv("M7_ARCHIVES", "").strip()
 if not value or not Path(value).is_absolute() or not Path(value).is_dir():
  raise SystemExit("Set M7_ARCHIVES to the absolute directory holding both original ZIPs")
 archives = Path(value)
 for name in ("Meriam-M5.1.zip", "Meriam-"+"V2.zip"):
  if not (archives/name).is_file():
   raise SystemExit(f"Missing M7 archive {name}")
 begin("sources")
 m6=root/"VisualAnalysis-M6-final"; m63=root/"VisualAnalysis-M63-final"
 checks=[manifest(t/"SHA256SUMS",t,h) for t,h in [(g,"9e75cd224ab1d82233bc31e8712f15315d4c8bbc553af89610e1ef7a320b841a"),(a,"2fd0bd35001c6237fe839fe431a126759572a08b5f5399ba65ce390a0b8a2638"),(b,"ac1bff16dae62da867c45de10e7f5874c5445426823eee9eb929a76c922a30ae"),(m6,"32bd692d459a3adef9a0d6ac7c546d5c91dec5c7e7fceb18653f2c8319f8ed8a")]]
 checks.append(manifest(root/"VisualReport-M63-final"/"SHA256SUMS",root,"4c221ea4b2e9173d365c25544aa852575fd609c1b7c8161ff8f1f439684bfb2d"))
 checks.append(manifest(m63/"AUDIT_SHA256SUMS",m63,"48c4f0bb0ad8cbb5ea68f4ac055764f6258fd44bd8beafade91db38909d47e30"))
 for t,name in [(a/"certified","registration.json"),(a/"certified","pilot_freeze.json"),(b,"certified.json")]:
  pins=json.loads((t/name).read_text())
  for k,h in pins.items():assert sha(t/k)==h,k
  checks.append(dict(source=t.relative_to(root).as_posix()+"/"+name,sha256=sha(t/name),entries=len(pins)))
 for name in ("PROTOCOL.md","INTERFACE.md","plan.R","config/streams.csv","config/datasets.csv"):
  checks.append(dict(source="canonical/"+name,sha256=sha(guards.ROOT/name),entries=1))
 for name,pin in [("Meriam-M5.1.zip","95f618ea90762561469b1070e606a1b8a584a97e7f983a19884f3287715927e5"),("Meriam-"+"V2.zip","5413bad166428101618bfc2da8f13d790bf189109fe1190e847914951572de68")]:
  path=archives/name
  assert sha(path)==pin
  with zipfile.ZipFile(path) as z:
   seen=set()
   for line in z.read("SHA256SUMS").decode().splitlines():
    h,k=line.split(None,1)
    with z.open(k) as f:assert k not in seen and hashlib.file_digest(f,"sha256").hexdigest()==h
    seen.add(k);guard()
   assert seen|{"SHA256SUMS"}==set(z.namelist())
   checks.append(dict(source=name,sha256=pin,entries=len(seen)))
   if "5.1" in name:
    with z.open("covariance.csv") as f:cov=list(csv.DictReader(io.TextIOWrapper(f)))
 assert len(cov)==13200 and len(set(r["dataset_id"] for r in cov))==2400
 assert [sum(int(r[k]) for r in cov) for k in ["pairs","abs_rho_gt_1e_12","abs_rho_ge_0_5"]]==[257400,257400,4020]
 def states(path):return [tuple(int(r["s"+str(i)]) for i in range(7)) for r in rows(path)]
 old=states(guards.ROOT/"config/streams.csv");new=states(a/"certified"/"states.csv")
 assert len(set(old))==16800 and len(set(new))==96 and len(set(old+new))==16896
 data=rows(m6/"paired.csv")
 assert len({r["feature_sha256"] for r in data})==2400 and set(collections.Counter(r["scenario_id"] for r in data).values())=={10}
 for r in data:
  assert tuple(json.loads(r["famd_state"]))==old[7*(guards.IDS.index(r["dataset_id"]))+5]
  assert tuple(json.loads(r["umap_state"]))==old[7*(guards.IDS.index(r["dataset_id"]))+6]
 write("sources.csv",checks)
 evidence=dict(mean_absolute=statistics.mean(float(r["mean_abs_rho"]) for r in cov),median_max=statistics.median(float(r["max_abs_rho"]) for r in cov),canonical_states=len(old),additional_states=len(new),feature_pairs=257400,components=len(cov),high_correlation=4020)
 write("generation.csv",[evidence]);print(evidence,[(r["source"],r["entries"]) for r in checks])
