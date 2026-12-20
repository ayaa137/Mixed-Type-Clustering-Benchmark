from pathlib import Path
import csv,sys,json,math,statistics,collections,os
root=Path(__file__).resolve().parent
p=root/"certified"
sys.path.insert(0,str(p))
from supervisor import digest,rows,save,driver,guards
driver.resources()
for f in ["registration.json","pilot_freeze.json"]:
 for k,v in json.loads((p/f).read_text()).items():assert digest(p/k)==v
selection=list(rows(p/"selection.csv"))
assert len(selection)==24
ids=[r["dataset_id"] for r in selection if r["certify"]=="TRUE"]
assert len(ids)==4
reg=guards.ROOT/"config"
D={r["dataset_id"]:r for r in rows(reg/"datasets.csv")}
def state(r):return " ".join(r["s"+str(i)] for i in range(7))
orig={(r["dataset_id"],r["stage"]):state(r) for r in rows(reg/"streams.csv")}
new={(r["dataset_id"],r["method"],r["seed"]):state(r) for r in rows(p/"states.csv")}
assert len(set(new.values())|set(orig.values()))==16896
for i,r in enumerate(selection):
 a,b,c,d=i//12,i//6%2,i//2%3,i%2
 assert all(r[k]==v for k,v in D[r["dataset_id"]].items())
 assert (int(r["n"]),int(r["p"]),r["composition"],int(r["K"]),float(r["BarOmega"]),float(r["PiLow"]),int(r["repetition"]))==((100,1000)[a],(3,9)[b],"COE"[c],(3,8)[d],[.01,.03,.05,.075,.1][(a+b+2*c+2*d)%5],[.05,1][(a+b+c)%2],1+7*i%10)
schedule={(r["dataset_id"],r["method"],r["seed"],r["condition"]):state(r) for r in rows(p/"schedule.csv")}
assert len(schedule)==288 and all(new[k[:3]]==v for k,v in schedule.items())
def write(name,L):
 with (root/name).open("x",newline="") as fp:
  w=csv.DictWriter(fp,fieldnames=L[0].keys());w.writeheader();w.writerows(L)
params={"default":(15,.1),"replay":(15,.1),"nn5":(5,.1),"nn30":(30,.1),"md01":(15,.01),"md30":(15,.30)}
allrows=[];diff=[];resources=[]
for id in ids:
 folder=p/id
 jobs=list(rows(folder/"scores.csv"))
 lookup={(r["method"],r["seed"],r["condition"]):r for r in jobs}
 assert len(lookup)==len(jobs)==14
 assert set(lookup)=={k[1:] for k in schedule if k[0]==id}|{(m,"0","replay") for m in ["famd","umap"]}
 for (m,s,c),r in lookup.items():
  tag="_".join((m,s,c))
  assert r==list(rows(folder/(tag+".result.csv")))[0]
  assert r["dataset_id"]==id and (int(r["neighbors"]),float(r["min_dist"]))==params[c]
  assert r["start"]==(orig[id,m] if s=="0" else new[id,m,s]) and r["start"]!=r["end"]
  coord=folder/(tag+".csv")
  assert digest(coord)==r["coordinate_sha256"]
  for i,t in enumerate(rows(coord),1):
   assert t["dataset_id"]==id and t["method"]==m and int(t["observation_id"])==i and all(math.isfinite(float(t[k])) for k in ("dim_1","dim_2"))
  assert i==int(D[id]["n"])
  if s=="0":
   assert digest(guards.OUT/"production"/id/(m+".csv"))==digest(coord)
   assert float(r["baseline_residual"])<1e-10
  else:
   default=c=="default"
   ref=lookup[m,"0","replay"] if default else lookup[m,s,"default"]
   assert all(r[k]==ref[k] for k in ["eligible","small_eligible","small_n"])
   q=dict(dataset_id=id,method=m,seed=s,condition=c,reference="production" if default else "matched",residual=r["baseline_residual" if default else "matched_residual"])
   for metric in ("local","global_rank","minority"):
    assert (r[metric]=="NA")==(ref[metric]=="NA")
    q[metric]=float(r[metric])-float(ref[metric]) if r[metric]!="NA" else "NA"
   diff.append(q)
  allrows.append(r)
 log=list(rows(p/(id+"_monitor.csv")))
 def col(k):return [float(t[k]) for t in log]
 assert max(col("unsafe"))==0
 resources.append(dict(id=id,seconds=json.loads((p/(id+"_time.json")).read_text())["seconds"],peak=max(col("peak_mib")),available=min(col("available")),commit=max(col("commit")),cpu=max(col("cpu")),pagesin=max(col("pagesin")),pagesout=max(col("pagesout")),free=min(col("free_gib")),heap=max(float(r["heap_mib"]) for r in jobs)))
 assert not (p/"STOP").exists()
assert len(diff)==48
write("pilot_scores.csv",allrows);write("paired_changes.csv",diff);write("resources.csv",resources)
for m,c in sorted(set((r["method"],r["condition"]) for r in diff)):
 vals=[r for r in diff if r["method"]==m and r["condition"]==c]
 print(m,c,[(k,round(min(t),8),round(statistics.mean(t),8),round(max(t),8)) for k in ("local","global_rank","residual") for t in [[float(r[k]) for r in vals]]])
print(resources)
print("remaining",5*sum(r["seconds"] for r in resources))
save(root/"verified.json",dict(replay=8,sensitivity=48,remaining=240,registry=96,canonical=16800,rows=56))
