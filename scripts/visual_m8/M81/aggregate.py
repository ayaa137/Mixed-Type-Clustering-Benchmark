from common import *
begin("profiles")
import itertools
U=rows(out/"datasets.csv")
ids=[r["dataset_id"] for r in U]
levels={f:sorted({r[f] for r in U},key=str if f=="composition" else float,reverse=f=="PiLow") for f in factors}
profiles=[];pair=[];inter=[];sc=[];con=[]
def grouped(ff):
 groups=collections.defaultdict(list)
 for r in U:groups[tuple(r[f] for f in ff)].append(r)
 return groups
for group,prefix in [("pooled",""),("by_n","by_n_")]:
 def sums(L):return dict(N=len(L),**{f:sum(int(r[prefix+f]) for r in L) for f in flags})
 for f in factors:
  for (v,),L in grouped([f]).items():
   x=sums(L)
   profiles.append(dict(scope=group,factor=f,level=v,**x,**{k+"_rate":x[k]/len(L) for k in flags}))
 for f,g in itertools.combinations(factors,2):
  guard()
  h={key:sums(L) for key,L in grouped([f,g]).items()}
  for (v,w),x in h.items():pair.append(dict(scope=group,factor1=f,level1=v,factor2=g,level2=w,**x,**{k+"_rate":x[k]/x["N"] for k in flags}))
  def lv(f):return levels[f][1:] if f=="composition" else levels[f][-1:]
  for v,w in itertools.product(lv(f),lv(g)):
   for flag in flags:
    v0=levels[f][0];w0=levels[g][0]
    def rate(a,b):return h[a,b][flag]/h[a,b]["N"]
    x=rate(v,w)-rate(v0,w);y=rate(v,w0)-rate(v0,w0)
    inter.append(dict(scope=group,flag=flag,factor1=f,high1=v,low1=v0,factor2=g,high2=w,low2=w0,difference_high=x,difference_low=y,interaction_pp=100*(x-y)))
 cells=[]
 for (sid,),L in grouped(["scenario_id"]).items():
  assert len(L)==10
  x=dict(scope=group,scenario_id=sid,**{f:L[0][f] for f in factors},**sums(L))
  for k in flags:x[k+"_rate"]=x[k]/10
  for k in scores+["delta_local","delta_global"]:
   if k in scores:v=[float(r[k]) for r in L]
   else:
    j=0 if k=="delta_local" else 2
    v=[float(r[scores[j+1]])-float(r[scores[j]]) for r in L]
   x[k+"_mean"]=statistics.mean(v);x[k+"_sd"]=statistics.stdev(v)
  cells.append(x)
 sc.extend(cells)
 for flag in flags:
  Y=sorted(cells,key=lambda x:(-x[flag],x["scenario_id"]))
  v=[x[flag] for x in Y];top=sum(v[:3])
  con.append(dict(scope=group,flag=flag,total=sum(v),occupied=sum(t>0 for t in v),mixed=sum(0<t<10 for t in v),unanimous=v.count(10),top3=" ".join(x["scenario_id"] for x in Y[:3]),top3_cases=top,top3_share=top/sum(v)))
write("factors.csv",profiles);write("factor_pairs.csv",pair);write("interactions.csv",inter)
write("scenarios.csv",sc);write("concentration.csv",con)
