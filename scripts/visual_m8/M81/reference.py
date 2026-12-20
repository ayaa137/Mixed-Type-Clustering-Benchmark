from common import *
begin("reference")
import itertools
U=rows(out/"datasets.csv")
ids={r["dataset_id"]:r for r in U}
err=[];data={}
for id,it in itertools.groupby(stream(d/"unsupervised.csv"),lambda r:r["dataset_id"]):
 guard()
 z={(r["reference"],r["method"]):(float(r["preservation"]),float(r["global"])) for r in it if r["condition"]=="fixed" and r["k"]=="15"}
 for method in ["famd","umap"]:
  if ids[id]["composition"]=="C":
   err.extend(abs(x-y) for x,y in zip(z["rms",method],z["unordered",method]))
 data[id]=z
assert max(err)<1e-10
details=[]
for t in stream(out/"membership.csv"):
 if (t["tail_pct"],t["scope"],t["k"])!=("10","pooled","15"):continue
 id=t["dataset_id"];ref=t["reference"]
 if t["all_four"]=="1":details.append(dict(reference=ref,dataset_id=id,composition=ids[id]["composition"],n=ids[id]["n"],anchor=ids[id]["all_four"]))
guard()
write("reference_cases.csv",details)
print("Nominal RMS max difference",max(err),"comparisons",len(err),collections.Counter((t["reference"],t["composition"]) for t in details))
