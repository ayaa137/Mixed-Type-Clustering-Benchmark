from common import *
begin("selection")
U=rows(out/"datasets.csv")
picked=[];trace=[];used=set();usedsc=set()
def pct(r):return [float(r["percentile_"+k]) for k in scores]
def gap(r,j):return float(r[scores[j+1]])-float(r[scores[j]])
def choose(role,test,criterion,priority=True):
 guard()
 candidates=[r for r in U if test(r) and r["dataset_id"] not in used]
 pool=[r for r in candidates if not priority or r["scenario_id"] not in usedsc]
 if not pool:pool=candidates
 ranked=sorted(pool,key=lambda r:(criterion(r),r["dataset_id"]))
 if not ranked:
  assert role=="famd_local_umap_global"
  write("unfilled.csv",[dict(role=role,eligible=0,reason="No strict reversal in this direction in the entire primary screen")])
  return
 for i,r in enumerate(ranked,1):trace.append(dict(role=role,rank=i,dataset_id=r["dataset_id"],ordering=str(criterion(r))))
 r=ranked[0]
 picked.append(dict(role=role,eligible=len(candidates),ranked=len(pool),reused_scenario=int(r["scenario_id"] in usedsc),ordering=str(criterion(r)),**r))
 used.add(r["dataset_id"]);usedsc.add(r["scenario_id"])
for sid in focus:
 choose(sid+"_low",lambda r:r["scenario_id"]==sid,lambda r:max(pct(r)),False)
 choose(sid+"_contrast",lambda r:r["scenario_id"]==sid,lambda r:-min(pct(r)),False)
for j in (1,2):choose("persistent_"+str(j),lambda r:r["all_four"]=="1" and r["scenario_id"] not in focus,lambda r:(-int(r["frequency_all_four"]),max(pct(r))))
for tag,f,j in [("local_only","both_local",0),("global_only","both_global_rank",2)]:
 choose(tag,lambda r:r[f]=="1" and r["all_four"]=="0",lambda r:max(pct(r)[j:j+2]))
for sign in (1,-1):choose("umap_local_famd_global" if sign==1 else "famd_local_umap_global",lambda r:r["discordant"]=="1" and sign*gap(r,0)>0,lambda r:-min(abs(gap(r,0)),abs(gap(r,2))))
choose("famd_local_win",lambda r:r["famd_local_win"]=="1",lambda r:gap(r,0))
for n in ["100","1000"]:choose("success_"+n,lambda r:r["n"]==n,lambda r:-min(pct(r)))
assert len(used)==14
write("cases.csv",picked);write("selection_trace.csv",trace)
print([(r["role"],r["dataset_id"],round(min(pct(r)),3)) for r in picked])
