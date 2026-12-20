from common import *
begin("screen")
import itertools,numpy as np
pins=source()
meta=rows(m/"paired.csv")
assert [r["dataset_id"] for r in meta]==guards.IDS
assert len({r["seal"] for r in meta})==2400 and all(len(r["seal"])==64 for r in meta)
assert [r["dataset_id"] for r in stream(d/"checkpoint_inventory.csv") if r["file"]=="seal.json"]==guards.IDS
assert json.loads((d/"validation.json").read_text())["counts"]["primary"]==9600
assert sum(int(t["datasets"]) for t in rows(d/"batches.csv"))==2400
for t,r in zip(stream(guards.ROOT/"config"/"datasets.csv"),meta,strict=True):
 for k in ["dataset_id","scenario_id","repetition"]+factors:
  assert t[k]==r[k] or float(t[k])==float(r[k])
assert len({r["feature_sha256"] for r in meta})==2400
base=np.array([[float(r[k]) for k in scores] for r in meta])
n=np.array([int(r["n"]) for r in meta])
X=np.full((3,6,2400,4),np.nan)
for i,(id,block) in enumerate(itertools.groupby(stream(d/"unsupervised.csv"),lambda r:r["dataset_id"])):
 guard()
 assert id==guards.IDS[i]
 for r in block:
  assert all(r[k]==meta[i][k] for k in factors+["scenario_id","repetition"])
  a=refs.index(r["reference"]);j=["famd","umap"].index(r["method"])
  k=ks.index(r["k"] if r["condition"]=="fixed" else "relative")
  if k==5:assert r["condition"]=="relative" and int(r["k"])==round(.05*(n[i]-1))
  assert np.isnan(X[a,k,i,j])
  X[a,k,i,j::2]=[float(r["preservation"]),float(r["global"])]
assert np.isfinite(X).all() and np.isfinite(base).all()
assert (X[:,:,:,2:]==X[:,0:1,:,2:]).all()
assert (X[:,0,n==100,:]==X[:,5,n==100,:]).all()
error=abs(X[0,2]-base).max();assert error<1e-10
X[0,2]=base;X[0,:,:,2:]=base[:,2:]
def mask(x,c):
 low=x<=c
 L=low[:,0]&low[:,1];G=low[:,2]&low[:,3]
 F=x[:,0]>x[:,1];D=(x[:,1]-x[:,0])*(x[:,3]-x[:,2])<0
 return np.column_stack([L&G,L,G,F,D])
scope={"pooled":np.ones(2400,bool),"n100":n==100,"n1000":n==1000}
old={(r["scope"],int(float(r["q"])*100)):r for r in rows(m/"sensitivity.csv")}
for group,I in scope.items():
 prior=rows(m/("screen_"+("all" if group=="pooled" else group)+".csv"))
 assert [r["dataset_id"] for r in prior]==np.array(guards.IDS)[I].tolist()
 for q in (5,10,20):
  x=base[I];c=np.quantile(x,q/100,axis=0);z=mask(x,c)
  t=old[group,q]
  for j,k in enumerate(scores):
   assert abs(c[j]-float(t["cut_"+k]))<1e-10 and sum(x[:,j]<=c[j])==int(t["low_"+k]),(group,q,k)
  assert z.sum(0).tolist()==[int(t[f]) for f in flags],(group,q,z.sum(0))
  if q==10:
   assert z.tolist()==[[r[k]=="True" for k in flags] for r in prior]
anchor=mask(base,np.quantile(base,.10,axis=0))
assert anchor.sum(0).tolist()==[42,97,87,111,1407]
for i,r in enumerate(rows(m/"screen_by_scenario.csv")):
 assert r["scenario_id"]==meta[i*10]["scenario_id"] and anchor[i*10:i*10+10].sum(0).tolist()==[int(r[k]) for k in flags]
print("M6 masks and counts passed",error,flush=True)
write("inputs.csv",pins)
cuts=[];counts=[];overlap=[];freq=np.zeros_like(anchor,dtype=int)
with (out/"membership.csv").open("x",newline="") as fp:
 w=csv.writer(fp);w.writerow(["reference","k","tail_pct","scope","dataset_id",*flags])
 for a,ref in enumerate(refs):
  for j,k in enumerate(ks):
   x=X[a,j]
   for q in (5,10,20):
    strat=np.zeros_like(anchor)
    for group,I in scope.items():
     guard()
     c=np.quantile(x[I],q/100,axis=0);z=mask(x[I],c)
     cuts.append(dict(reference=ref,k=k,tail_pct=q,scope=group,N=sum(I),**dict(zip(scores,c)),**dict(zip(flags,z.sum(0)))))
     if group=="pooled":pool=z
     else:strat[I]=z
    for group,z in [("pooled",pool),("by_n",strat)]:
     key=dict(reference=ref,k=k,tail_pct=q,scope=group)
     if group=="pooled" and q==10:freq+=z
     w.writerows((*key.values(),id,*v) for id,v in zip(guards.IDS,z.astype(int)))
     counts.append(dict(**key,**dict(zip(flags,z.sum(0))),local_only=sum(z[:,1]&~z[:,2]),global_only=sum(z[:,2]&~z[:,1]),neither=sum(~z[:,1]&~z[:,2])))
     for h,f in enumerate(flags):
      x0=anchor[:,h];x1=z[:,h];union=sum(x0|x1);both=sum(x0&x1)
      overlap.append(dict(**key,flag=f,retained=both,lost=sum(x0&~x1),added=sum(x1&~x0),jaccard=both/union if union else "NA"))
     if (ref,k,q,group)==("gower","15",10,"by_n"):by_n=z.copy()
write("thresholds.csv",cuts);write("screens.csv",counts);write("overlap.csv",overlap)
def ranks(v):
 vals,cnt=np.unique(v,return_counts=True)
 return ((cnt.cumsum()-cnt*.5)/len(v))[np.searchsorted(vals,v)]
P=np.stack([ranks(x) for x in base.T],1)
units=[]
for i,r in enumerate(meta):
 u={k:r[k] for k in ["dataset_id","scenario_id","repetition",*factors,*scores,"feature_sha256","manifest_sha256","seal","famd_coordinate_sha256","umap_coordinate_sha256"]}
 for prefix,z in [("",anchor),("by_n_",by_n),("frequency_",freq)]:u.update({prefix+f:int(t) for f,t in zip(flags,z[i])})
 u.update({"percentile_"+f:v for f,v in zip(scores,P[i])})
 units.append(u)
write("datasets.csv",units)
write("focus.csv",[r for r in units if r["scenario_id"] in focus])
print("complete",len(counts),len(units))
