"""Run with python -B from the visual worktree and a new output directory."""
import sys,os,time,json,csv,math,psutil,statistics,collections
from pathlib import Path
assert __debug__
sys.path.insert(0,"scripts")
import visual_m63_check as c
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
root=Path("../VisualDiagnostics-M63-production")
out=Path(sys.argv[1])
start=time.time()
info=driver.resources()
cfg=c.identity("production")
assert json.loads((root/"identity.json").read_text())==cfg
assert c.identity("cert")==json.loads(Path("../VisualCertification-M63B/identity.json").read_text())
rows=c.registry()
ids=list(rows)
assert sorted(p.name for p in (root/"completed").iterdir())==ids
attempts=sorted(root.glob("attempt-*"))
events=[[json.loads(line) for line in (q/"events.jsonl").read_text().splitlines()] for q in attempts]
published=[v for ev in events for v in ev if v[1]=="published"]
assert [v[2] for v in published]==ids
assert [v[1] for ev in events for v in ev if v[1] in rows and v[2]=="exit" and v[3]==0]==ids
assert events[-1][-1][1:]==["complete",2400]
assert len(list(root.glob("batch-*.json")))==48
assert not any(f.is_file() for q in attempts for f in q.glob("stage-*/**/*"))
out.mkdir()
def writer(file,fields):
    fp=(out/file).open("x",newline="")
    w=csv.writer(fp)
    w.writerow(fields)
    return fp,w
manifest,m=writer("checkpoint_inventory.csv",["dataset_id","file","bytes","sha256","data_rows"])
batch,bw=writer("batches.csv",["batch","first","last","datasets","receipt_sha256","verification_seconds","worker_seconds"])
factors="dataset_id scenario_id repetition K n p composition BarOmega PiLow min_count count_ratio".split()
writers={}
for kind in ("unsupervised","supervised","clusters"):
    writers[kind]=writer(kind+".csv",factors+c.keys[1:]+c.schema[kind+".csv"].split())
times={v[1]:v[-1] for ev in events for v in ev if v[2]=="exit"}
stats=collections.Counter()
dev=[0.,0.]
size=0
last=time.monotonic()
pressure=0
monitor,mon=writer("audit_monitor.csv",["time","rss","available","cpu","pagesin","pagesout","commit"])
for j,id in enumerate(ids):
    if j%50==0:
        num=j//50+1
        tag="batch-%03d"%num
        sub=ids[j:j+50]
        receipt=root/(tag+".json")
        hashes=json.loads(receipt.read_text())
        assert hashes=={v[2]:v[3] for v in published[j:j+50]}
        log,=[f for q in attempts for f in q.glob(tag+".log")]
        assert log.read_text().splitlines()==[i+" verified" for i in sub]
        bw.writerow([num,sub[0],sub[-1],len(sub),c.sha(receipt),times[tag],sum(times[i] for i in sub)])
    row=rows[id]
    d=root/"completed"/id
    assert c.sha(d/"seal.json")==hashes[id]
    c.sealed(d,row,cfg)
    c.validate(d,row)
    files=json.loads((d/"seal.json").read_text())["files"]
    files["seal.json"]=hashes[id]
    for f,h in files.items():
        p=d/f
        k=f.split(".")[0].split("_")[0]
        if f=="seal.json":n=0
        else:
            n=p.read_bytes().count(b"\n")-1
            assert n=={"points":6*int(row["n"]),"labels":6*int(row["n"]),"clusters":36*int(row["K"]),"supervised":36,"unsupervised":36}[k],(id,f,n)
            stats[k]+=n
        m.writerow([id,f,p.stat().st_size,h,n])
        size+=p.stat().st_size
    primary={r["method"]:r for r in c.read(Path("../VisualProduction/production")/id/"fidelity.csv")}
    assert set(primary)=={"famd","umap"}
    for kind,(_,w) in writers.items():
        for r in c.read(d/(kind+".csv")):
            assert r["dataset_id"]==id
            w.writerow([row[k] for k in factors]+list(r.values())[1:])
            if kind=="unsupervised" and r["reference"]=="gower" and r["condition"]=="fixed" and r["k"]=="15":
                src=primary[r["method"]]
                assert src["dataset_id"]==id and src["feature_sha256"]==row["feature_sha256"] and src["label_sha256"]==row["label_sha256"]
                for ix,(lhs,rhs) in enumerate([("preservation","mean_preservation"),("global","spearman")]):
                    diff=abs(float(r[lhs])-float(src[rhs]))
                    assert diff<1e-10
                    dev[ix]=max(dev[ix],diff)
                    stats["primary"]+=1
    if time.monotonic()-last>=.5:
        last=time.monotonic()
        q=guards.sample()
        assert None not in q
        pressure=pressure+1 if guards.unsafe(q) else 0
        mon.writerow([time.time(),psutil.Process().memory_info().rss,*q])
        assert pressure<4 and q[0]>=120
    if (j+1)%50==0:
        for fp in [monitor,batch,manifest]+[t[0] for t in writers.values()]:fp.flush()
        print("verified",j+1,round(time.time()-start,1),q[0],flush=True)
for fp in [monitor,batch,manifest]+[t[0] for t in writers.values()]:fp.close()
assert stats==dict(primary=9600,points=47520000,labels=47520000,clusters=475200,unsupervised=86400,supervised=86400)
result=dict(counts=stats,primary_max_absolute_error=dev,checkpoint_bytes=size,seconds=time.time()-start,peak_bytes=psutil.Process().memory_info().peak_wset)
with (out/"validation.json").open("x") as f:json.dump(result,f,indent=2)
print(result)
