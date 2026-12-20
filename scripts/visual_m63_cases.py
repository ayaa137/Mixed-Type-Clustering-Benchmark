"""M6.3 supplementary cases only, one fresh process per dataset."""
import csv, hashlib, io, json, os, subprocess, sys, time, zipfile
from pathlib import Path
import psutil
if not __debug__: raise RuntimeError("Assertions required")
def worker_memory(pid):
    parent=psutil.Process(pid)
    samples=[]
    for process in [parent]+parent.children(recursive=True):
        try: samples.append(process.memory_info())
        except psutil.NoSuchProcess: pass
    if not samples:raise psutil.NoSuchProcess(pid)
    return max(samples,key=lambda item:item.peak_wset),len(samples),parent.memory_info().peak_wset
def digest(data):
    return hashlib.sha256(data).hexdigest()
supervisor=Path("scripts/supervise_visual_production.py")
assert digest(supervisor.read_bytes())=="5583b7af66c22014ed5f6d1efaec4997167127557a753d9d4a259cd8fdb28e79"
import supervise_visual_production as guards
worker=Path("scripts/visual_m63_certify.R")
assert digest(Path("scripts/visual_m6_diagnostics.R").read_bytes())=="9c77c63daa4ed3051c716e817bafa8496458c97edbb1ac4c170356b0d9e67f52"
archive=Path("../VisualBackup-M6-20261218-071022/production.zip")
paired=Path("../VisualAnalysis-M6-final/paired.csv")
assert hashlib.file_digest(archive.open("rb"),"sha256").hexdigest()=="2bd85ff41795d59c549c521c35e99be3d8d4bfa833797576931e5106686990a4"
assert digest(paired.read_bytes())=="070feea27895dccdecaf8c697e462bd5ef8780b16a6e1409c159e5b581a817f2"
cases=["v2_s001_r05","v2_s219_r01","v2_s187_r07"]
rows={r["dataset_id"]:r for r in csv.DictReader(paired.open()) if r["dataset_id"] in cases}
assert len(rows)==len({(r["n"],r["p"],r["composition"]) for r in rows.values()})==3
assert all(float(rows[i]["delta_local"])<0 for i in cases if "s219" not in i)
guards.preflight()
assert all(os.environ[k]=="1" for k in ("OMP_NUM_THREADS","OPENBLAS_NUM_THREADS","MKL_NUM_THREADS"))
assert not any(p.name().lower()=="rscript.exe" for p in psutil.process_iter())
guards.sample()
time.sleep(1)
first=guards.sample()
print("Preflight",first,flush=True)
assert None not in first and first[0]>=1024 and not guards.unsafe(first)
assert psutil.disk_usage("..").free>2**30
out=Path("../VisualSupplement-A-"+time.strftime("%Y%m%d-%H%M%S"))
out.mkdir()
print(out,flush=True)
def write(p,data):
    with p.open("xb") as f: f.write(data)
def read(p):
    with p.open() as f:return list(csv.DictReader(f))
write(out/"plan.json",json.dumps(rows,indent=2).encode())
with zipfile.ZipFile(archive) as z:
    for id,r in rows.items():
        dest=out/"inputs"/id
        dest.mkdir(parents=True)
        for f,key in (("features","feature"),("labels","label"),("famd","famd_coordinate"),("umap","umap_coordinate")):
            prefix="CanonicalProduction/"+"v2"+"/output/data/" if f in ("features","labels") else "VisualProduction/production/"
            data=z.read(prefix+id+"/"+f+".csv")
            assert digest(data)==r[key+"_sha256"]
            write(dest/(f+".csv"),data)
        assert digest(z.read("visual/R/benchmark_visualization.R"))==digest(Path("R/benchmark_visualization.R").read_bytes())
stop=out/"STOP"
start=time.monotonic()
pressure=0
with (out/"monitor.csv").open("x",newline="") as fp:
    w=csv.writer(fp)
    w.writerow(["time","id","rss","peak","available","cpu","pagesin","pagesout","commit","processes","launcher_peak","launcher_pid"])
    for id in cases:
        assert not stop.exists()
        t=time.monotonic()
        with (out/(id+".log")).open("x") as log:
            child=subprocess.Popen([os.environ["RS_EXE"],"--vanilla",str(worker),str(out),id],
                                   stdout=log,stderr=subprocess.STDOUT)
            try:
                while child.poll() is None:
                    time.sleep(.5)
                    info=guards.sample()
                    if None in info: raise RuntimeError("Missing monitor counter")
                    try: mem,count,parent_peak=worker_memory(child.pid)
                    except psutil.NoSuchProcess: break
                    w.writerow([time.time(),id,mem.rss,mem.peak_wset,*info,count,parent_peak,child.pid])
                    fp.flush()
                    pressure=pressure+1 if guards.unsafe(info) else 0
                    if pressure>=4 or info[0]<120 or stop.exists():
                        raise RuntimeError("Controlled pause at dataset boundary")
            finally: child.wait()
        if child.returncode:raise RuntimeError((out/(id+".log")).read_text(errors="replace")[-600:])
        assert not psutil.pid_exists(child.pid)
        assert any(r["id"]==id and int(r["processes"])>1 and int(r["peak"])>int(r["launcher_peak"]) for r in read(out/"monitor.csv"))
        u=read(out/id/"unsupervised.csv")
        assert len(u)==len(read(out/id/"supervised.csv"))==36
        for m in ("famd","umap"):
            q,=[v for v in u if v["method"]==m and v["reference"]=="gower" and v["k"]=="15"]
            for field,suffix in (("global","global_rank"),("preservation","local")):
                diff=abs(float(q[field])-float(rows[id][m+"_"+suffix]))
                assert diff<1e-10,(id,m,field,diff)
        elapsed=time.monotonic()-t
        write(out/(id+".done"),str(elapsed).encode())
        print(id,round(elapsed,2),flush=True)
print("seconds",time.monotonic()-start)
