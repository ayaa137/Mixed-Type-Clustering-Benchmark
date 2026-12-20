from common import *
import itertools
begin("verification")
assert source()==[dict(source=r["source"],sha256=r["sha256"],entries=int(r["entries"])) for r in rows(out/"inputs.csv")]
U=rows(out/"datasets.csv")
ids=[r["dataset_id"] for r in U]
assert ids==guards.IDS
def check(x,y):
 assert abs(float(x)-float(y))<1e-10,(x,y)
def value(r):return tuple(float(r[k]) for k in scores)
for u,r in zip(U,stream(m/"screen_all.csv"),strict=True):
 for k in list(u)[:list(u).index("all_four")]:assert r[k]==u[k]
 for f in flags:assert int(u[f])==(r[f]=="True")
def asflags(v,cut):
 a,b,c,d=v;l=a<=cut[0] and b<=cut[1];h=c<=cut[2] and d<=cut[3]
 return (int(l and h),int(l),int(h),int(a>b),int((a>b and c<d) or (a<b and c>d)))
def lookup(name,cols):
 t=rows(out/(name+".csv"))
 ans={tuple(r[s] for s in cols.split()):r for r in t};assert len(ans)==len(t)
 return ans
cols="reference k tail_pct scope"
cuts=lookup("thresholds",cols);agg=lookup("screens",cols);over=lookup("overlap",cols+" flag")
assert len(cuts)==162 and len(agg)==108 and len(over)==540
cache={}
for r in stream(d/"unsupervised.csv"):
 if r["method"]=="famd":guard()
 k=(r["reference"],r["k"] if r["condition"]=="fixed" else "relative",r["method"])
 cache.setdefault(k,[]).append((r["dataset_id"],float(r["preservation"]),float(r["global"])))
for L in cache.values():assert [t[0] for t in L]==ids
frequency=[[0]*5 for _ in U]
membership=stream(out/"membership.csv")
for ref,k in itertools.product(refs,ks):
 data=[]
 for i,r in enumerate(U):
  _,a,c=cache[ref,k,"famd"][i];_,b,h=cache[ref,k,"umap"][i]
  if ref=="gower":
   c,h=value(r)[2:]
   if k=="15":a,b=value(r)[:2]
  data.append((a,b,c,h))
 for q in ["5","10","20"]:
  verified={}
  for scope in ("pooled","n100","n1000"):
   indexes=[i for i,r in enumerate(U) if scope=="pooled" or scope=="n"+r["n"]]
   tt=cuts[ref,k,q,scope];assert len(indexes)==int(tt["N"])
   quant=[]
   for j,s in enumerate(scores):
    ordered=sorted(data[i][j] for i in indexes)
    pos,rem=divmod((len(ordered)-1)*int(q),100)
    z=ordered[pos]+(ordered[pos+1]-ordered[pos])*(rem/100)
    check(z,tt[s]);quant.append(z)
   verified[scope]={i:asflags(data[i],quant) for i in indexes}
   for h,f in enumerate(flags):check(sum(x[h] for x in verified[scope].values()),tt[f])
  for scope,V in [("pooled",verified["pooled"]),("by_n",verified["n100"]|verified["n1000"])]:
   guard()
   key=(ref,k,q,scope);t=agg[key]
   for i,r in enumerate(U):
    z=next(membership)
    assert tuple(z[c] for c in cols.split())==key and z["dataset_id"]==ids[i]
    assert tuple(int(z[f]) for f in flags)==V[i],(key,i)
    if scope=="pooled" and q=="10":
     for j,x in enumerate(V[i]):frequency[i][j]+=x
    if key==("gower","15","10","by_n"):assert V[i]==tuple(int(r["by_n_"+f]) for f in flags)
   for j,f in enumerate(flags):
    A={i for i,r in enumerate(U) if int(r[f])};B={i for i,x in V.items() if x[j]}
    check(len(B),t[f]);z=over[key+(f,)]
    for s,w in zip(["retained","lost","added","jaccard"],[len(A&B),len(A-B),len(B-A),len(A&B)/len(A|B)]):check(w,z[s])
   for name,c in [("local_only",(1,0)),("global_only",(0,1)),("neither",(0,0))]:check(sum(z[1:3]==c for z in V.values()),t[name])
assert next(membership,None) is None
for i,r in enumerate(U):assert frequency[i]==[int(r["frequency_"+f]) for f in flags]
assert [r for r in U if r["scenario_id"] in focus]==rows(out/"focus.csv")
def count(L,scope,f):return sum(int(u[("" if scope=="pooled" else "by_n_")+f]) for u in L)
def sub(**kw):return [u for u in U if all(u[k]==v for k,v in kw.items())]
for name in ["factors","factor_pairs","scenarios"]:
 for r in rows(out/(name+".csv")):
  guard()
  if name=="factors":L=sub(**{r["factor"]:r["level"]})
  elif name=="factor_pairs":L=sub(**{r["factor1"]:r["level1"],r["factor2"]:r["level2"]})
  else:L=U[10*(int(r["scenario_id"][-3:])-1):10*int(r["scenario_id"][-3:])]
  check(len(L),r["N"])
  for f in flags:
   x=count(L,r["scope"],f);check(x,r[f]);check(x/len(L),r[f+"_rate"])
  if name=="scenarios":
   assert all(all(u[f]==r[f] for f in ["scenario_id"]+factors) for u in L)
   for s in scores+["delta_local","delta_global"]:
    j=0 if s=="delta_local" else 2
    v=[float(u[s]) if s in scores else value(u)[j+1]-value(u)[j] for u in L]
    check(sum(v)/10,r[s+"_mean"]);check(math.sqrt(sum((x-sum(v)/10)**2 for x in v)/9),r[s+"_sd"])
for r in rows(out/"interactions.csv"):
 guard()
 def rate(x,y):
  t=sub(**{r["factor1"]:r[x+"1"],r["factor2"]:r[y+"2"]})
  return count(t,r["scope"],r["flag"])/len(t)
 for suffix in ["high","low"]:check(rate("high",suffix)-rate("low",suffix),r["difference_"+suffix])
 check((rate("high","high")+rate("low","low")-rate("low","high")-rate("high","low"))*100,r["interaction_pp"])
for r in rows(out/"concentration.csv"):
 c=[count(U[i:i+10],r["scope"],r["flag"]) for i in range(0,2400,10)]
 for f,v in zip(["total","occupied","mixed","unanimous","top3_cases","top3_share"],[sum(c),240-c.count(0),240-c.count(0)-c.count(10),c.count(10),sum(sorted(c)[-3:]),sum(sorted(c)[-3:])/sum(c)]):check(r[f],v)
 assert r["top3"].split()==[U[i*10]["scenario_id"] for i in sorted(range(240),key=lambda j:-c[j])[:3]]
import bisect
for k in scores:
 v=sorted(float(r[k]) for r in U)
 for u in U:
  x=float(u[k]);check((bisect.bisect_left(v,x)+bisect.bisect_right(v,x))/4800,u["percentile_"+k])
used=set();cell=set();cases=rows(out/"cases.csv")
trace=collections.defaultdict(list)
for r in stream(out/"selection_trace.csv"):trace[r["role"]].append(r["dataset_id"])
assert len(cases)==14 and not any(int(r["discordant"]) and int(r["famd_local_win"]) for r in U)
assert rows(out/"unfilled.csv")[0]["role"]=="famd_local_umap_global"
for selected in cases:
 guard()
 role=selected["role"];pool=[]
 for u in U:
  if u["dataset_id"] in used:continue
  p=[float(u["percentile_"+k]) for k in scores];a,b,c,d0=value(u)
  if role.startswith("v2_"):
   if not role.startswith(u["scenario_id"]):continue
   v=max(p) if role.endswith("low") else -min(p)
  elif role.startswith("persistent"):
   if not int(u["all_four"]) or u["scenario_id"] in focus:continue
   v=(-frequency[ids.index(u["dataset_id"])][0],max(p))
  elif role.endswith("_only"):
   which=role.split("_")[0]
   if int(u["all_four"]) or not int(u["both_local" if which=="local" else "both_global_rank"]):continue
   v=max(p[:2] if which=="local" else p[2:])
  elif role.startswith("success"):
   if role!="success_"+u["n"]:continue
   v=-min(p)
  elif role=="famd_local_win":
   if a<=b:continue
   v=b-a
  else:
   if not (a<b and c>d0):continue
   v=-min(b-a,c-d0)
  pool.append((v,u["dataset_id"],u["scenario_id"]))
 fresh=[x for x in pool if x[2] not in cell]
 ranked=sorted(fresh or pool)
 assert len(pool)==int(selected["eligible"]) and len(ranked)==int(selected["ranked"])
 assert [t[1] for t in ranked]==trace[role]
 assert ranked[0][1]==selected["dataset_id"]
 assert all(selected[k]==v for k,v in U[ids.index(selected["dataset_id"])].items())
 used.add(selected["dataset_id"]);cell.add(selected["scenario_id"])
print("PASS: 259200 masks, 162 cut sets, 540 overlaps, profiles, interactions, scenarios, concentration, selection")
write("verified.csv",[dict(masks=259200,threshold_sets=162,overlaps=540,scenarios=240,cases=14,empty_slots=1)])
