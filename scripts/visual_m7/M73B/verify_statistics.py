import statistics
from collect import *
import struct,itertools
driver.resources()
import numpy as np
rng=np.random.default_rng(20261219073)
idx=rng.integers(0,6,(10000,4,6),dtype=np.int16)
assert hashlib.sha256(idx.tobytes()).hexdigest()==json.loads((out/"bootstrap.json").read_text())["index_sha256"]
effects=list(rows(out/"dataset_effects.csv"))
flips=list(rows(out/"winner_pairs.csv"))
sel=list(rows(reg/"selection.csv"))
assert len(flips)==720 and len(effects)==720
assert len(list(rows(out/"matched_effects.csv")))==192
assert len(list(rows(out/"sensitivity.csv")))==45
rc=list(rows(out/"reversals.csv"))
X=list(rows(out/"all_scores.csv"));Y=list(rows(out/"reference.csv"))
last=time.monotonic();pressure=0
def guard():
 global last,pressure
 if time.monotonic()-last<.5:return
 q=guards.sample()
 assert None not in q
 pressure=pressure+1 if guards.unsafe(q) else 0
 assert not stop.exists() and q[0]>=120 and pressure<4 and shutil.disk_usage("..").free>22*2**30
 last=time.monotonic()
def f(r,k):
 return float(r[k]) if r[k]!="NA" else math.nan
def value(r,id):
 q,c,m=r["quantity"],r["condition"],r["metric"]
 def base(method):return next(z for z in Y if z["dataset_id"]==id and z["method"]==method)
 def fits0(method,setting):
  return sorted([z for z in X if z["dataset_id"]==id and z["method"]==method and z["condition"]==setting],key=lambda z:z["seed"])
 if q.startswith("seed_"):
  z=fits0(c,"default")
  if m=="residual":return statistics.mean(f(v,"baseline_residual") for v in z)
  a,b=[f(v,m) for v in z];s=f(base(c),m)
  if not math.isfinite(a+b+s):return math.nan
  return math.sqrt(((a-b)**2+(b-s)**2+(s-a)**2)/6) if q=="seed_SD" else (a+b)/2-s
 y=fits0("umap","default")
 z=fits0("umap",c) if c!="seed" else y
 if q=="parameter":
  return statistics.mean(f(b,"matched_residual") if m=="residual" else f(b,m)-f(a,m) for a,b in zip(y,z))
 flips0=[]
 for u,v,t in zip(y,z,fits0("famd","default")):
  before=f(base("umap"),m)-f(base("famd"),m) if c=="seed" else f(u,m)-f(t,m)
  after=f(v,m)-f(t,m)
  if not math.isfinite(before+after):return math.nan
  flips0.append((before<0<after) or (after<0<before))
 return int(any(flips0))
mx=0
for r in rows(out/"sensitivity.csv"):
 guard()
 values=np.array([value(r,t["dataset_id"]) for t in sel],dtype=float).reshape(4,6)
 assert np.isfinite(values).sum()==int(r["datasets"])
 point=np.nanmean(values,axis=1).mean()
 sampled=np.zeros(10000)
 for i in range(4):
  block=values[i,idx[:,i]]
  sampled+=np.nanmean(block,axis=1)/4
 assert int(r["undefined"])==np.isnan(sampled).sum()
 qs=statistics.quantiles(sampled[np.isfinite(sampled)].tolist(),n=40,method="inclusive")
 mx=max(mx,abs(point-float(r["mean"])),abs(qs[0]-float(r["lower"])),abs(qs[-1]-float(r["upper"])))
 if r["quantity"]=="any_reversal":
  summary=next(z for z in rc if z["metric"]==r["metric"] and z["condition"]==r["condition"])
  assert int(summary["datasets_with_flip"])==np.nansum(values)
assert mx<1e-10
for name in ["seeds","parameters"]:
 assert (out/(name+".pdf")).read_bytes().strip().endswith(b"%%EOF")
 assert (out/(name+".png")).read_bytes()[:4]==b"\x89PNG"
print("45 estimates and intervals",mx)
save(out/"statistical_checks.json",dict(max_error=mx,targets=45))
