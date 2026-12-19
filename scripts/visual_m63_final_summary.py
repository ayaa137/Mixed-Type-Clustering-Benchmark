"""Streaming descriptive summaries for the M6 grid. Use the audited table directory as argument."""
import csv,math,sys,json,collections,itertools,time,psutil
from pathlib import Path
sys.path.insert(0,"scripts")
import visual_m63_check as c
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
if not __debug__: raise RuntimeError("Assertions required")
driver.resources()
out=Path(sys.argv[1])
root=Path("../VisualDiagnostics-M63-production")
assert json.loads((out/"validation.json").read_text())["counts"]["primary"]==9600
rows=c.registry()
factors=["K","n","p","composition","BarOmega","PiLow"]
# Each paired cell accumulates valid pair count, means, sample SD of differences and sign counts.
class Cell:
    def __init__(self):
        self.n=self.miss=self.a=self.b=self.d=self.ss=self.w=self.l=0
    def add(self,a,b):
        if "NA" in (a,b):
            self.miss+=1
            return
        a,b=float(a),float(b)
        assert math.isfinite(a) and math.isfinite(b)
        self.n+=1;self.a+=a;self.b+=b
        x=b-a
        u=x-self.d;self.d+=u/self.n;self.ss+=u*(x-self.d)
        self.w+=int(x>0);self.l+=int(x<0)
    def report(self):
        n=self.n
        return [n,self.miss,self.a/n if n else "NA",self.b/n if n else "NA",self.d if n else "NA",
                math.sqrt(max(0,self.ss)/(n-1)) if n>1 else "NA",self.w,self.l,n-self.w-self.l]
last=time.monotonic()
pressure=0
def guard():
    global pressure,last
    if time.monotonic()-last<.5:return
    q=guards.sample()
    assert None not in q
    pressure=pressure+1 if guards.unsafe(q) else 0
    assert pressure<4 and q[0]>=120
    last=time.monotonic()
def groups(r):
    yield "overall","all"
    for f in factors:yield f,r[f]
    yield "n*p",r["n"]+"*"+r["p"]
    yield "composition*p",r["composition"]+"*"+r["p"]
    yield "n*PiLow",r["n"]+"*"+r["PiLow"]
    yield "min_count",("singleton" if int(r["min_count"])==1 else "2-5" if int(r["min_count"])<=5 else "6+")
head=["factor","level","reference","neighborhood","metric","valid_pairs","missing_pairs","famd","umap","delta","delta_sd","umap_greater","famd_greater","equal"]
def write(fp,data):
    for key,cell in sorted(data.items()):fp.writerow([*key,*cell.report()])
for kind,local,once in [("unsupervised","preservation adjusted trust continuity reference_tie map_tie","global"),
                        ("supervised","coverage macro minority","ref_ratio map_ratio change")]:
    pools=collections.defaultdict(Cell)
    scenarios=collections.defaultdict(Cell)
    seen=0
    with (out/("scenario_"+kind+".csv")).open("x",newline="") as fp:
        sc=csv.writer(fp);sc.writerow(head)
        for id,block in itertools.groupby(c.read(out/(kind+".csv")),lambda r:r["dataset_id"]):
            guard()
            row=rows[id]
            seen+=1
            data={(r["reference"],r["method"],r["condition"],int(r["k"])):r for r in block}
            assert len(data)==36
            for g in ("gower","rms","unordered"):
                for cond,k in [("fixed",k) for k in (5,10,15,20,30)]+[("relative",round(.05*(int(row["n"])-1)))]:
                    a,b=[data[g,m,cond,k] for m in ("famd","umap")]
                    label="k"+str(k) if cond=="fixed" else "relative_5pct"
                    for r in (a,b):
                        for metric in once.split():assert r[metric]==data[g,r["method"],"fixed",15][metric]
                        if cond=="relative" and k==5:
                            for metric in local.split():assert r[metric]==data[g,r["method"],"fixed",5][metric]
                    for metric in local.split()+(once.split() if k==15 else []):
                        key=(g,"all_k" if metric in once.split() else label,metric)
                        for fac,lev in groups(row):pools[fac,lev,*key].add(a[metric],b[metric])
                        scenarios["scenario_id",row["scenario_id"],*key].add(a[metric],b[metric])
            if seen%10==0:
                assert all(t.n+t.miss==10 for t in scenarios.values())
                write(sc,scenarios);scenarios.clear()
        assert seen==2400 and not scenarios
    with (out/("paired_"+kind+".csv")).open("x",newline="") as fp:
        w=csv.writer(fp);w.writerow(head);write(w,pools)
    assert all(t.n+t.miss==2400 for k,t in pools.items() if k[0]=="overall")
    print(kind,len(pools),flush=True)
resource=[]
workers={}
for q in sorted(root.glob("attempt-*")):
    ev=[json.loads(line) for line in (q/"events.jsonl").read_text().splitlines()]
    end=(q/"failure.log").stat().st_mtime if (q/"failure.log").exists() else ev[-1][0]
    v=dict(start_epoch=ev[0][0],end_epoch=end,action=ev[0][1],seconds=end-ev[0][0],published=sum(r[1]=="published" for r in ev),
           min_available_mib=1e9,max_commit=0,max_cpu=0,max_pagesin=0,max_pagesout=0,peak_process_mib=0,samples=0,unsafe_samples=0)
    for f in q.glob("*.csv"):
        guard()
        peak=0
        for r in c.read(f):
            v["samples"]+=1
            v["min_available_mib"]=min(v["min_available_mib"],int(r["available"]))
            for name in ("commit","cpu","pagesin","pagesout"):v["max_"+name]=max(v["max_"+name],float(r[name]))
            v["unsafe_samples"]+=int(guards.unsafe([float(r[k]) for k in ("available","cpu","pagesin","pagesout","commit")]))
            peak=max(peak,int(r["peak"])/2**20)
        v["peak_process_mib"]=max(v["peak_process_mib"],peak)
        if f.stem in rows:workers[f.stem]=peak
    resource.append(v)
assert len(workers)==2400
print(resource)
with (out/"resources.json").open("x") as f:json.dump(resource,f,indent=2)
with (out/"worker_peaks.csv").open("x",newline="") as f:
    w=csv.writer(f);w.writerow(["dataset_id","n","peak_mib"])
    for id in rows:w.writerow([id,rows[id]["n"],workers[id]])
print("Summary peak MiB",psutil.Process().memory_info().peak_wset/2**20)
