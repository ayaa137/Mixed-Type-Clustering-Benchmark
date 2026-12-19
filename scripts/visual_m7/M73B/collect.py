from production import *
import math
def write(name,L):
 with (out/name).open("x",newline="",encoding="utf-8") as f:
  w=csv.DictWriter(f,fieldnames=L[0].keys());w.writeheader();w.writerows(L)
def check():
 driver.resources()
 ids,J,P,B=registry()
 assert scan(fits,B)==240
 data=dict(P)
 for k in B:data[k]=list(rows(fits/k/"result.csv"))[0]
 assert len(data)==288 and set(data)==set(J)
 meta=list(rows(reg/"selection.csv"))
 selected={r["dataset_id"]:r for r in meta}
 d1=out.parent/"VisualAnalysis-M6-final";d2=out.parent/"VisualAnalysis-M63-final"
 for m,h,root in [(d1/"SHA256SUMS","32bd692d459a3adef9a0d6ac7c546d5c91dec5c7e7fceb18653f2c8319f8ed8a",d1),(out.parent/"VisualReport-M63-final"/"SHA256SUMS","4c221ea4b2e9173d365c25544aa852575fd609c1b7c8161ff8f1f439684bfb2d",out.parent)]:
  assert digest(m)==h
  for line in m.read_text().splitlines():
   sha,f=line.split(None,1)
   if (root/f) in (d1/"paired.csv",d2/"supervised.csv"):assert digest(root/f)==sha
 small={(r["dataset_id"],r["method"]):r for r in rows(d2/"supervised.csv") if r["dataset_id"] in selected and r["reference"]=="gower" and r["condition"]=="fixed" and r["k"]=="15"}
 ref=[]
 for r in rows(d1/"paired.csv"):
  id=r["dataset_id"]
  if id not in selected:continue
  for method in ["famd","umap"]:
   s=small[id,method]
   ref.append(dict(dataset_id=id,method=method,local=r[method+"_local"],global_rank=r[method+"_global_rank"],minority=s["minority"],coverage=s["coverage"],hash=r[method+"_coordinate_sha256"]))
 assert len(ref)==len(small)==48
 for k,r in data.items():
  id=r["dataset_id"];s=small[id,r["method"]]
  assert round(float(s["coverage"])*int(selected[id]["n"]))==int(r["eligible"])
  assert (s["minority"]=="NA")==(r["minority"]=="NA")
 write("reference.csv",ref)
 write("all_scores.csv",[data[k] for k in J])
 logs=[]
 for f in sorted(out.glob("v*_monitor.csv")):
  a=list(rows(f));run=f.name.split("_monitor")[0]
  def col(name):return [float(t[name]) for t in a]
  logs.append(dict(run=run,seconds=json.loads((out/(run+"_time.json")).read_text())["seconds"],peak_mib=max(col("peak_mib")),available=min(col("available")),commit=max(col("commit")),cpu=max(col("cpu")),pagesin=max(col("pagesin")),pagesout=max(col("pagesout")),free=min(col("free_gib")),unsafe=sum(col("unsafe"))))
 write("resources.csv",logs)
 print("240 new + 48 verified pilot keys, 48 baselines",sum(x["seconds"] for x in logs),flush=True)
 monitor("independent","audit.R")
 assert {r["key"] for r in rows(out/"independent.csv")}==set(J)
if __name__=="__main__":check()
