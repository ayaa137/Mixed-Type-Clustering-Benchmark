"""Windows-only M6 diagnostic supervisor. Explicit launch or resume, no automatic retries."""
import os,sys,time,json,csv,subprocess,shutil,msvcrt,psutil,traceback
from pathlib import Path
import visual_m63_check as check
if not __debug__ or os.name!="nt": raise RuntimeError("Requires Windows and enabled assertions")
for var in ("OPENBLAS_NUM_THREADS","OMP_NUM_THREADS","MKL_NUM_THREADS","NUMEXPR_NUM_THREADS","BLIS_NUM_THREADS"):
    os.environ[var]="1"
os.environ["LC_ALL"]="C"
assert check.sha(check.M5)=="5583b7af66c22014ed5f6d1efaec4997167127557a753d9d4a259cd8fdb28e79"
import supervise_visual_production as guards

def write(path,obj):
    with path.open("x",encoding="ascii") as fp:
        json.dump(obj,fp,sort_keys=True)
        fp.flush()
        os.fsync(fp.fileno())

def resources():
    guards.preflight()
    assert Path(guards.R).is_file()
    guards.sample()
    time.sleep(1)
    info=guards.sample()
    free=shutil.disk_usage("..").free
    print("preflight",info,free,flush=True)
    assert None not in info and info[0]>=1024 and not guards.unsafe(info)
    assert free>22*2**30
    return info+[free]

def tree(pid):
    parent=psutil.Process(pid)
    samples=[]
    for p in [parent]+parent.children(recursive=True):
        try:samples.append(p.memory_info())
        except psutil.NoSuchProcess:pass
    if not samples:raise psutil.NoSuchProcess(pid)
    return max(samples,key=lambda v:v.peak_wset),len(samples),samples[0].peak_wset

class Run:
    def __init__(self,root,config,folder,rows,trigger):
        self.root,self.config,self.folder,self.rows=root,config,folder,rows
        self.stop=folder/"STOP"
        self.trigger=trigger
        self.pressure=0
        self.pause=False

    def event(self,*items):
        print(*items,flush=True)
        with (self.folder/"events.jsonl").open("a") as f:
            f.write(json.dumps([time.time(),*items])+"\n")

    def boundary(self):
        if self.stop.exists() or self.pause:
            self.event("controlled stop")
            raise SystemExit(75)
        assert shutil.disk_usage("..").free>10*2**30

    def run(self,tag,cmd,is_r):
        self.boundary()
        t=time.monotonic()
        observed=False
        with (self.folder/(tag+".log")).open("x") as log, (self.folder/(tag+".csv")).open("x",newline="") as fp:
            w=csv.writer(fp)
            w.writerow("time pid rss peak processes launcher_peak available cpu pagesin pagesout commit".split())
            child=subprocess.Popen(cmd,stdout=log,stderr=subprocess.STDOUT,creationflags=subprocess.CREATE_NEW_PROCESS_GROUP)
            try:
                while child.poll() is None:
                    time.sleep(.5)
                    info=guards.sample()
                    if None in info:raise RuntimeError("Missing performance counter")
                    self.pressure=self.pressure+1 if guards.unsafe(info) else 0
                    if self.pressure>=4 or info[0]<120:
                        self.pause=True
                        if not self.stop.exists():write(self.stop,info)
                    if self.trigger and is_r and not self.stop.exists():
                        write(self.stop,"Part B controlled interruption")
                    try:mem,count,launcher=tree(child.pid)
                    except psutil.NoSuchProcess:
                        if child.poll() is None:raise
                        break
                    observed |= count>1 and mem.peak_wset>launcher
                    w.writerow([time.time(),child.pid,mem.rss,mem.peak_wset,count,launcher,*info])
                    fp.flush()
            finally:child.wait()
        self.event(tag,"exit",child.returncode,"seconds",round(time.monotonic()-t,3))
        if child.returncode:raise RuntimeError("Inspect "+tag+".log")
        if is_r and not observed:raise RuntimeError("Computational child not observed")

    def compute(self,id):
        row=self.rows[id]
        work=self.folder/("stage-"+id)
        inp=work/"inputs"/id
        inp.mkdir(parents=True)
        src=check.inputs(row)
        for f,p in src.items():
            dest=inp/(f+".csv")
            with dest.open("xb") as h:h.write(p.read_bytes())
            assert check.sha(dest)==check.sha(p)
        self.run(id,[guards.R,"--vanilla",str(check.RWORK),str(work),id],True)
        path=work/id
        assert {p.name for p in path.iterdir()}==set(check.schema)
        assert check.identity(self.config["mode"])==self.config
        check.validate(path,row)
        check.inputs(row)
        for f,p in src.items():
            dest=inp/(f+".csv")
            assert check.sha(dest)==check.sha(p)
            # Only disposable copies created by this invocation, in its exclusive stage.
            dest.unlink()
        for f in check.schema:
            with (path/f).open("r+b") as h:os.fsync(h.fileno())
        write(path/"seal.json",check.payload(path,row,self.config))
        check.sealed(path,row,self.config)
        target=self.root/"completed"/id
        assert not target.exists()
        path.rename(target)  # Same volume. Windows rename fails if destination already exists.
        self.event("published",id,check.sha(target/"seal.json"))
        self.boundary()

    def execute(self,ids,size):
        done=self.root/"completed"
        have={x.name for x in done.iterdir()}
        assert have==set(ids[:len(have)]),"Unexpected or non-prefix checkpoints"
        # Fail before any new work if an existing checkpoint has changed.
        for id in ids[:len(have)]:
            check.sealed(done/id,self.rows[id],self.config)
        for start in range(0,len(ids),size):
            self.boundary()
            batch=ids[start:start+size]
            tag="batch-%03d"%(start//size+1)
            receipt=self.root/(tag+".json")
            def hashes():return {id:check.sha(done/id/"seal.json") for id in batch}
            if receipt.exists():
                assert json.loads(receipt.read_text())==hashes()
                self.event("verified batch retained",tag)
                continue
            if start:self.event(tag,'batch preflight',resources())
            for id in batch:
                if id in have:self.event("retained",id)
                else:self.compute(id)
            self.event(tag,'verification preflight',resources())
            self.run(tag,[sys.executable,"-B",str(check.VERIFY),str(self.root),self.config["mode"],*batch],False)
            assert (self.folder/(tag+".log")).read_text().splitlines()==[id+" verified" for id in batch]
            tmp=self.folder/(tag+".pending")
            write(tmp,hashes())
            tmp.rename(receipt)
            self.event("batch verified",tag,len(batch))
            self.boundary()
        assert {p.name for p in done.iterdir()}==set(ids)
        self.event("complete",len(ids))

def main():
    action,=sys.argv[1:]
    assert action in ("cert-stop","cert-resume","approved-start","approved-resume")
    cert=action.startswith("cert")
    mode="cert" if cert else "production"
    root=Path("..")/("VisualCertification-M63B" if cert else "VisualDiagnostics-M63-production")
    resume=action.endswith("resume")
    rows=check.registry()
    ids=check.CASES if cert else list(rows)
    config=check.identity(mode)
    info=resources()
    if not resume:
        root.mkdir()
        (root/"completed").mkdir()
        write(root/"identity.json",config)
    assert json.loads((root/"identity.json").read_text())==config
    with (root/"supervisor.lock").open("a+b") as lock:
        lock.seek(0)
        msvcrt.locking(lock.fileno(),msvcrt.LK_NBLCK,1)
        folder=root/("attempt-"+str(time.time_ns()))
        folder.mkdir()
        print(folder,flush=True)
        run=Run(root,config,folder,rows,action=="cert-stop")
        run.event(action,info)
        try:run.execute(ids,2 if cert else 50)
        except Exception:
            with (folder/"failure.log").open("x") as f:traceback.print_exc(file=f)
            raise
if __name__=="__main__":main()
