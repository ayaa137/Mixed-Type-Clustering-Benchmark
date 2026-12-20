from sources import *
begin("reconciliation")
import numpy as np
T=rows(g/"intervals.csv");D=rows(g/"direction.csv");S=rows(b/"sensitivity.csv")
R=np.load(g/"full.npy",mmap_mode="r")
assert R.shape==(10000,173) and np.isnan(R).sum()==27
assert len(T)==173 and len(S)==45
assert collections.Counter(r["family"] for r in T)=={"primary":2,"contrasts":41,"pointwise":130}
err=[]
def eq(x,y):
 e=abs(float(x)-float(y));assert e<1e-10,(x,y);err.append(e)
def idx(L,k):
 d={tuple(r[v] for v in k.split()):r for r in L};assert len(d)==len(L);return d
C=collections.defaultdict(list)
for r in rows(g/"cells.csv"):C["/".join(r[t] for t in ["reference","neighborhood","metric"])].append(r)
assert len(C)==114 and all(len(q)==240 for q in C.values())
for i,r in enumerate(T):
 guard()
 key=r["target"];est=float(r["estimate"]);se=float(r["analytical_se"])
 if r["family"]!="contrasts":
  cells=C[key.removesuffix("/complete")]
  if key.endswith("/complete"):cells=[x for x in cells if int(x["valid_pairs"])==10]
  assert len(cells)==int(r["cells"])
  eq(est,statistics.mean(float(x["delta"]) for x in cells))
  eq(se,math.sqrt(sum(float(x["delta_sd"])**2/int(x["valid_pairs"]) for x in cells))/len(cells))
 jj=[j for j,t in enumerate(T) if j==i or (r["family"]!="pointwise" and t["family"]==r["family"])]
 score=np.max(np.abs(R[:,jj])/np.array([float(T[j]["analytical_se"]) for j in jj]),axis=1)
 assert np.isnan(score).sum()==int(r["undefined"])
 q=np.nanquantile(score,.95);eq(q,r["critical"]);eq(est-se*q,r["lower"]);eq(est+se*q,r["upper"])
 eq(np.nanstd(R[:,i],ddof=1),r["corrected_se"])
 if r["adjusted_p"]:eq((1+sum(score>=abs(est/se)))/10001,r["adjusted_p"])
for r in D:
 c=C["/".join(r[k] for k in ("reference","condition","metric"))]
 for k,l in [("valid","valid_pairs"),("umap","umap_greater"),("famd","famd_greater"),("ties","equal")]:eq(r[k],sum(int(t[l]) for t in c))
 eq(r["positive"],sum(float(t["delta"])>0 for t in c))
 eq(r["split"],sum(int(t["umap_greater"])>0 and int(t["famd_greater"])>0 for t in c))
key="dataset_id method seed condition"
A=idx([r for r in rows(a/"pilot_scores.csv") if r["seed"]!="0"],key)
B=idx(rows(b/"all_scores.csv"),key)
J=idx(rows(a/"certified"/"schedule.csv"),key)
assert len(A)==48 and B.keys()==J.keys() and len(B)==288
for k,t in B.items():
 guard()
 assert t["start"]==" ".join(J[k]["s"+str(i)] for i in range(7))
 if k in A:assert t==A[k]
 else:
  f=b/"fits"/"_".join(k)
  assert rows(f/"result.csv")==[t]
  assert (f/"seal").read_text().splitlines()==[sha(f/"coordinates.csv"),sha(f/"result.csv")]
  assert sha(f/"coordinates.csv")==t["coordinate_sha256"]
effects=rows(b/"dataset_effects.csv");flips=rows(b/"winner_pairs.csv")
assert len(effects)==len(flips)==720
for s in S:
 q,c,m=[s[k] for k in ["quantity","condition","metric"]]
 if q=="any_reversal":
  h=[r for r in flips if r["condition"]==c and r["metric"]==m]
  assert len(h)==48 and all(r["flip"]!="" for r in h)
  eq(len({r["dataset_id"] for r in h if r["flip"]=="1"})/24,s["mean"])
 else:
  vals=[float(r["value"]) for r in effects if (r["quantity"],r["condition"],r["metric"])==(q,c,m)]
  assert len(vals)==24;eq(statistics.mean(vals),s["mean"])
 assert int(s["datasets"])==24 and int(s["undefined"])==0
assert len(rows(b/"independent.csv"))==288
for r in rows(b/"independent.csv"):assert max(float(r[f]) for f in ["score_error","baseline_error","squared_residual_error"])<1e-10
for name,source in [("grid_intervals",g/"intervals.csv"),("directions",g/"direction.csv"),("sensitivity",b/"sensitivity.csv"),("reversals",b/"reversals.csv"),("design",a/"certified"/"selection.csv")]:
 target=out/(name+".csv")
 with target.open("xb") as f:f.write(source.read_bytes())
for name,path in [("geometry",g),("interactions",g),("neighborhood",g),("seeds",b),("parameters",b)]:
 for ext in [".pdf",".png"]:
  with (out/(name+ext)).open("xb") as f:f.write((path/(name+ext)).read_bytes())
guard()
write("reconciliation.csv",[dict(grid_targets=len(T),sensitivity_targets=len(S),fit_keys=len(B),pilot=len(A),new=len(B)-len(A),checks=len(err),max_error=max(err))])
print(len(err),max(err))
