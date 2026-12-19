from collect import *
import statistics
driver.resources()
assert len(list(rows(out/"independent.csv")))==288
import numpy as np
start=time.monotonic();last=start;pressure=0
fp=(out/"summary_monitor.csv").open("x",newline="")
writer=csv.writer(fp);writer.writerow(["seconds","available","cpu","pagesin","pagesout","commit","peak_mib","free_gib"])
def guard():
 global last,pressure
 now=time.monotonic()
 if now-last<.5:return
 q=guards.sample();last=now
 assert None not in q
 pressure=pressure+1 if guards.unsafe(q) else 0
 free=shutil.disk_usage("..").free/2**30
 writer.writerow([now-start,*q,psutil.Process().memory_info().peak_wset/2**20,free]);fp.flush()
 assert pressure<4 and q[0]>=120 and free>22 and not stop.exists()
S=list(rows(reg/"selection.csv"))
D={(r["dataset_id"],r["method"],r["seed"],r["condition"]):r for r in rows(out/"all_scores.csv")}
R={(r["dataset_id"],r["method"]):r for r in rows(out/"reference.csv")}
metrics=["local","global_rank","minority"]
conds=["nn5","nn30","md01","md30"]
units=[];rev=[];pairs=[]
def num(r,m):return float(r[m]) if r[m]!="NA" else np.nan
def unit(kind,level,metric,value):
 units.append(dict(dataset_id=id,n=s["n"],p=s["p"],composition=s["composition"],K=s["K"],quantity=kind,condition=level,metric=metric,value=value))
def wins(c,t,m,b,a):
 rev.append(dict(dataset_id=id,condition=c,seed=t,metric=m,before=b,after=a,flip=int(b*a<0) if np.isfinite(a+b) else "",tie=int(b==0 or a==0) if np.isfinite(a+b) else ""))
for s in S:
 id=s["dataset_id"]
 guard()
 for method in ["famd","umap"]:
  rr=R[id,method];new=[D[id,method,t,"default"] for t in ("1","2")]
  for m in metrics:
   values=[num(r,m) for r in [rr]+new]
   unit("seed_SD",method,m,np.std(values,ddof=1))
   unit("seed_change",method,m,np.mean(values[1:])-values[0])
  unit("seed_change",method,"residual",np.mean([num(r,"baseline_residual") for r in new]))
 for c in conds:
  changes=[]
  for t in ("1","2"):
   x=D[id,"umap",t,c];y=D[id,"umap",t,"default"]
   row=dict(dataset_id=id,seed=t,condition=c,residual=num(x,"matched_residual"))
   for m in metrics:
    row[m]=num(x,m)-num(y,m)
    fam=num(D[id,"famd",t,"default"],m)
    wins(c,t,m,num(y,m)-fam,num(x,m)-fam)
    if c=="nn5":wins("seed",t,m,num(R[id,"umap"],m)-num(R[id,"famd"],m),num(y,m)-fam)
   changes.append(row);pairs.append(row)
  for m in metrics+["residual"]:unit("parameter",c,m,np.mean([r[m] for r in changes]))
write("dataset_effects.csv",units);write("matched_effects.csv",pairs);write("winner_pairs.csv",rev)
for c in ["seed"]+conds:
 for m in metrics:
  for s in S:
   id=s["dataset_id"];q=[r for r in rev if r["condition"]==c and r["metric"]==m and r["dataset_id"]==id]
   assert len(q)==2
   unit("any_reversal",c,m,max(r["flip"] for r in q) if all(r["flip"]!="" for r in q) else np.nan)
assert len({(s["n"],s["p"]) for s in S})==4
assert all(len({(s["n"],s["p"]) for s in S[i:i+6]})==1 for i in range(0,24,6))
rng=np.random.default_rng(20261219073)
idx=rng.integers(0,6,(10000,4,6),dtype=np.int16)
summary=[];results={}
for k in sorted({(r["quantity"],r["condition"],r["metric"]) for r in units}):
 guard()
 g=[r for r in units if (r["quantity"],r["condition"],r["metric"])==k]
 assert [r["dataset_id"] for r in g]==[s["dataset_id"] for s in S]
 a=np.array([r["value"] for r in g]).reshape(4,6)
 assert np.isfinite(a).any(1).all()
 z=a[np.arange(4)[None,:,None],idx]
 count=np.isfinite(z).sum(2)
 b=(np.nansum(z,axis=2)/np.where(count>0,count,np.nan)).mean(1)
 lo,hi=np.nanquantile(b,[.025,.975])
 estimate=np.nanmean(a,axis=1).mean()
 res=dict(quantity=k[0],condition=k[1],metric=k[2],datasets=np.isfinite(a).sum(),mean=estimate,lower=lo,upper=hi,minimum=np.nanmin(a),maximum=np.nanmax(a),undefined=np.isnan(b).sum())
 summary.append(res);results[k]=res
write("sensitivity.csv",summary)
counts=[]
for c in ["seed"]+conds:
 for m in metrics:
  q=[r for r in rev if r["condition"]==c and r["metric"]==m and r["flip"]!=""]
  counts.append(dict(condition=c,metric=m,valid_pairs=len(q),ties=sum(r["tie"] for r in q),to_umap=sum(r["before"]<0<r["after"] for r in q),to_famd=sum(r["before"]>0>r["after"] for r in q),datasets_with_flip=len({r["dataset_id"] for r in q if r["flip"]}),valid_datasets=len({r["dataset_id"] for r in q})))
write("reversals.csv",counts)
save(out/"bootstrap.json",dict(seed=20261219073,numpy=np.__version__,index_sha256=hashlib.sha256(idx.tobytes()).hexdigest()))
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
plt.rcParams.update({"font.family":"DejaVu Sans","pdf.fonttype":42,"font.size":10,"axes.spines.top":False,"axes.spines.right":False,"axes.spines.left":False,"axes.edgecolor":"#9AADB4","text.color":"#19354A","xtick.color":"#19354A","ytick.color":"#19354A"})
colors=["#006D77","#A34117","#51459B","#426783"]
labels=["5 neighbors","30 neighbors","Minimum distance 0.01","Minimum distance 0.30"]
def export(fig,name):
 for ext in ["pdf","png"]:
  guard()
  with (out/(name+"."+ext)).open("xb") as f:fig.savefig(f,dpi=320,format=ext,bbox_inches="tight")
 plt.close(fig)
def panel(ax,kind,levels,m,title,color,labs):
 for i,c in enumerate(levels):
  v=results[kind,c,m]
  vals=[r["value"] for r in units if (r["quantity"],r["condition"],r["metric"])==(kind,c,m)]
  ax.scatter(vals,i+np.linspace(-.14,.14,len(vals)),s=12,alpha=.32,edgecolor="none",color=color)
  ax.plot([v["lower"],v["upper"]],[i,i],color=color,lw=2.6)
  ax.scatter(v["mean"],i,s=55,marker="D",edgecolor="white",color=color,zorder=4)
 ax.set_yticks(range(len(levels)),labs);ax.tick_params(axis="y",length=0,pad=8)
 ax.set_ylim(len(levels)-.52,-.52);ax.axvline(0,color="#7B8E9A",lw=.8,ls="--")
 ax.grid(axis="x",alpha=.16);ax.set_title(title,loc="left",weight="bold",pad=12)
for kind in ["parameter","seed_SD"]:
 guard()
 param=kind=="parameter"
 fig,ax=plt.subplots(2,2,figsize=(11.8,6.6))
 fig.subplots_adjust(left=.18,right=.97,top=.81,bottom=.18,wspace=.61,hspace=.6)
 for i,(m,title) in enumerate(zip(metrics+["residual"],["Local preservation","Global Spearman agreement","Smallest-cluster retention","Procrustes residual"])):
  panel(ax.flat[i],kind if param or i<3 else "seed_change",conds if param else ["famd","umap"],m,title,colors[i],labels if param else ["FAMD","Gower-UMAP"])
 fig.suptitle("Matched changes in Gower-UMAP fidelity" if param else "Variation across three fitting seeds",x=.02,y=.97,ha="left",weight="bold",fontsize=16)
 fig.text(.02,.04,("Changes compare each alternative with its matched default. Residuals measure geometric displacement." if param else "Fidelity panels show within-dataset sample SD. Residuals compare additional seeds with production.")+"\nEach point represents one dataset. Diamonds show means with pointwise 95% dataset bootstrap intervals.",fontsize=9)
 export(fig,"parameters" if param else "seeds")
time.sleep(.52);guard();fp.close()
