import sys,os,time,csv,hashlib,math,json,shutil,itertools
from pathlib import Path
sys.path.insert(0,"scripts")
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
import psutil
out=Path(__file__).resolve().parent
base=Path("../VisualAnalysis-M63-final")
first=Path("../VisualAnalysis-M6-final")
def sha(p):
 h=hashlib.sha256()
 with p.open("rb") as f:
  for b in iter(lambda:f.read(262144),b""):h.update(b)
 return h.hexdigest()
def read(p):
 with p.open(encoding="utf-8-sig",newline="") as f:yield from csv.DictReader(f)
def save(p,rows):
 with p.open("x",newline="",encoding="utf8") as f:
  w=csv.DictWriter(f,fieldnames=list(rows[0]))
  w.writeheader();w.writerows(rows)
def start(name):
 global np,log,t0,last,bad,proc,phase
 phase=name
 t0=time.monotonic()
 q=driver.resources()
 assert sha(out/"protocol.md")=="de0d74e0cc8d4244a1aa845d2873ce5fa8bb781cebaF003d3df1931924652955".lower()
 log=(out/(name+"_monitor.csv")).open("x",newline="")
 log.write("seconds,available_mib,cpu,pagesin,pagesout,commit,peak_mib,free_gib,unsafe\n")
 proc=psutil.Process();bad=0;last=0
 sample(q[:5])
 import numpy as np
 assert np.__version__=="2.4.3"
def sample(q=None):
 global last,bad
 now=time.monotonic()
 if q is None and now-last<.5:return
 if q is None:q=guards.sample()
 assert None not in q
 last=now;bad=bad+1 if guards.unsafe(q) else 0
 peak=proc.memory_info().peak_wset/2**20
 free=shutil.disk_usage("..").free/2**30
 csv.writer(log).writerow([now-t0,*q,peak,free,int(guards.unsafe(q))]);log.flush()
 assert bad<4 and q[0]>=120 and free>22 and peak<512 and not (out/"STOP").exists()
def finish():
 time.sleep(.51);sample();log.close()
 print(phase,time.monotonic()-t0,proc.memory_info().peak_wset/2**20,flush=True)
def source():
 pins=[(first/"SHA256SUMS",first,"32bd692d459a3adef9a0d6ac7c546d5c91dec5c7e7fceb18653f2c8319f8ed8a"),
 (Path("../VisualReport-M63-final/SHA256SUMS"),Path(".."),"4c221ea4b2e9173d365c25544aa852575fd609c1b7c8161ff8f1f439684bfb2d")]
 checks=0
 for p,root,h in pins:
  assert sha(p)==h,(p,sha(p))
  for line in p.read_text().splitlines():
   a,b=line.split(None,1);assert sha(root/b)==a,b
   sample();checks+=1
 print("M6 payloads",checks)
 meta=list(read(first/"paired.csv"))
 assert [r["dataset_id"] for r in meta]==guards.IDS
 fac="n p K composition BarOmega PiLow".split()
 factors={f:np.array([r[f] for r in meta[::10]]) for f in fac}
 assert len(set(zip(*factors.values())))==240
 raw={};err=0
 for kind,metrics,once in [("unsupervised","preservation adjusted trust continuity","global"),("supervised","macro minority","change")]:
  for i,(id,block) in enumerate(itertools.groupby(read(base/(kind+".csv")),lambda r:r["dataset_id"])):
   sample();m=meta[i];assert id==m["dataset_id"]
   for r in block:
    assert all(r[f]==m[f]==meta[i//10*10][f] for f in fac+["scenario_id"]) and r["repetition"]==m["repetition"]
    k="k"+r["k"] if r["condition"]=="fixed" else "relative_5pct"
    j=["famd","umap"].index(r["method"])
    for metric in metrics.split()+([once] if k=="k15" else []):
     key=(r["reference"],"all_k" if metric==once else k,metric)
     if key not in raw:raw[key]=np.full((2,2400),np.inf)
     a=raw[key];assert a[j,i]==np.inf
     a[j,i]=float(r[metric]) if r[metric]!="NA" else np.nan
     if key[0]=="gower" and k=="k15" and metric in ("preservation","global"):
      err=max(err,abs(a[j,i]-float(m[r["method"]+("_local" if metric=="preservation" else "_global_rank")])))
  assert i==2399
 assert len(raw)==114 and err<1e-10
 print("primary error",err)
 scenarios=[];directions=[];data={}
 def check(r,a):
  nonlocal err
  mask=np.isfinite(a).all(axis=0);x,y=a[:,mask];d=y-x
  assert [int(r[f]) for f in "valid_pairs missing_pairs umap_greater famd_greater equal".split()]==[len(d),len(mask)-len(d),sum(d>0),sum(d<0),sum(d==0)]
  for f,v in zip(["famd","umap","delta","delta_sd"],[x.mean(),y.mean(),d.mean(),d.std(ddof=1)]):
   if np.isfinite(v):err=max(err,abs(v-float(r[f])))
   else:assert r[f]=="NA"
 for kind in ("unsupervised","supervised"):
  for scope in ("paired","scenario"):
   for r in read(base/(scope+"_"+kind+".csv")):
    key=tuple(r[t] for t in ("reference","neighborhood","metric"))
    if key not in raw:continue
    a=raw[key];assert not np.isinf(a).any()
    if scope=="scenario":
     i=int(r["level"][-3:])-1;check(r,a[:,i*10:i*10+10]);scenarios.append(r)
    elif r["factor"]=="overall":check(r,a)
    elif r["factor"] in factors:check(r,a[:,np.repeat(factors[r["factor"]]==r["level"],10)])
    sample()
 assert len(scenarios)==114*240 and err<1e-10
 for key,(a,b) in raw.items():
  d=(b-a).reshape(240,10);data[key]=d
  m=np.isfinite(d).sum(1);mu=np.nanmean(d,1)
  directions.append(dict(reference=key[0],condition=key[1],metric=key[2],valid=m.sum(),minimum=m.min(),complete=sum(m==10),umap=sum(b>a),famd=sum(a>b),ties=sum(a==b),positive=sum(mu>0),negative=sum(mu<0),zero=sum(mu==0),all_umap=sum((d>0).all(1)),all_famd=sum((d<0).all(1)),split=sum((d>0).any(1)&(d<0).any(1)),pooled=np.nanmean(d)))
 print("reconciled",len(scenarios),err,"minimum",min(r["minimum"] for r in directions),flush=True)
 if phase=="full":
  save(out/"direction.csv",directions);save(out/"cells.csv",scenarios)
 return data,factors
def design(data,F):
 targets=[]
 def add(label,d,w=None,family="pointwise"):
  if w is None:w=np.ones(240)/240
  targets.append((label,d,w,family))
 for key,d in sorted(data.items()):
  name="/".join(key)
  add(name,d,family="primary" if name in ("gower/k15/preservation","gower/all_k/global") else "pointwise")
  if key[2]=="minority":
   complete=np.isfinite(d).all(1);add(name+"/complete",d,complete/complete.sum())
 def compare(f,a,b):
  v=F[f]
  if f!="composition":v=v.astype(float);a=float(a);b=float(b)
  x=v==a;y=v==b
  assert x.any() and y.any()
  return x/x.sum()-y/y.sum()
 W={"n":compare("n",1000,100),"p":compare("p",9,3),"K":compare("K",8,3),"native":compare("PiLow",.05,1)}
 for a in [.03,.05,.075,.1]:W["omega"+str(a)]=compare("BarOmega",a,.01)
 for a in "OE":W[a+"-C"]=compare("composition",a,"C")
 for a,b in [("n","p"),("omega0.1","K"),("native","K"),("omega0.1","native")]:W[a+"*"+b]=240*W[a]*W[b]
 for metric,k in [("preservation","k15"),("global","all_k")]:
  d=data["gower",k,metric]
  def contrast(name,x,w=None):add(metric+"/"+name,x,w,"contrasts")
  for name,w in W.items():contrast(name,d,w)
  for ref in ["rms","unordered"]:
   x=data[ref,k,metric]-d
   contrast(ref+"-gower",x)
   for a in ["O-C","E-C"]:contrast(ref+"-gower*"+a,x,W[a])
  if k=="k15":contrast("relative-k15*n",data["gower","relative_5pct",metric]-d,W["n"])
 return targets
def matrices(T):
 X=np.stack([d for _,d,w,f in T],axis=2)
 W=np.stack([w for _,d,w,f in T],axis=1)
 M=np.isfinite(X).sum(1)
 valid=(M>=2)|(W==0)
 mu=np.nanmean(X,1)
 Z=np.nan_to_num(X-mu[:,None,:])
 est=(np.nan_to_num(mu)*W).sum(0)
 se=np.sqrt(((Z**2).sum(1)*W**2/(M*np.maximum(1,M-1)).clip(min=1)).sum(0))
 assert np.all(se>0)
 return X,W,M,Z,est,se,valid.all(0)
def run(mode):
 start(mode)
 data,F=source();T=design(data,F)
 X,W,M,Z,est,se,ok=matrices(T)
 print("targets",len(T),"ineligible",sum(~ok))
 B=100 if mode=="pilot" else 10000
 rng=np.random.Generator(np.random.PCG64(20261219072))
 R=np.zeros((B,len(T)));unc=R.copy()
 flat=(Z*W[:,None,:]/10).reshape(2400,-1).copy()
 si,ti=np.where((M<10)&(W!=0))
 flat.reshape(Z.shape)[si,:,ti]=0
 h=hashlib.sha256()
 for i in range(0,B,50):
  sample()
  ix=rng.integers(10,size=(50,240,10),dtype=np.uint8)
  h.update(ix.tobytes())
  cnt=np.bincount((ix+10*np.arange(50*240)[:,None].reshape(50,240,1)).ravel(),minlength=120000).reshape(50,2400)
  U=cnt@flat
  V=U*math.sqrt(10/9)
  if len(si):
   C=cnt.reshape(50,240,10)[:,si,:]
   den=(C*np.isfinite(X[si,:,ti])).sum(2)
   vals=(C*Z[si,:,ti]).sum(2)*W[si,ti]/np.where(den,den,np.nan)
   corr=np.sqrt(M[si,ti]/np.maximum(1,M[si,ti]-1))
   np.add.at(U.T,ti,vals.T);np.add.at(V.T,ti,vals.T*corr[:,None])
  unc[i:i+50]=U;R[i:i+50]=V
  if i==50 and mode=="full":
   assert h.hexdigest()==(out/"pilot_rng.txt").read_text()
   assert np.allclose(R[:100],np.load(out/"pilot.npy"),equal_nan=True,atol=1e-13,rtol=0)
 with (out/(mode+"_rng.txt")).open("x") as f:f.write(h.hexdigest())
 with (out/(mode+".npy")).open("xb") as f:np.save(f,R)
 print("rng",h.hexdigest(),flush=True)
 if mode=="full":
  rows=[];fam=np.array([t[3] for t in T])
  for j,(label,d,w,f) in enumerate(T):
   sample()
   score=abs(R[:,j]/se[j]) if f=="pointwise" else np.max(abs(R[:,fam==f]/se[fam==f]),axis=1)
   missing=np.isnan(score).sum()
   q=np.nanquantile(score,.95) if ok[j] and missing<=100 else np.nan
   p=(1+sum(score>=abs(est[j]/se[j])))/(B+1) if f!="pointwise" else ""
   bs=np.nanstd(R[:,j],ddof=1)
   if (M[w!=0,j]==10).all():assert abs(bs/se[j]-1)<.05,label
   rows.append(dict(target=label,family=f,cells=sum(w!=0),valid_pairs=M[w!=0,j].sum(),estimate=est[j] if ok[j] else np.nan,analytical_se=se[j],raw_se=np.nanstd(unc[:,j],ddof=1),corrected_se=bs,critical=q,lower=est[j]-q*se[j],upper=est[j]+q*se[j],adjusted_p=p,undefined=missing))
  save(out/"intervals.csv",rows)
 finish()
if __name__=="__main__":run(sys.argv[1])
