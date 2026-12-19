"""Windows serial supervisor. Run from the visual worktree with Python -B."""
import sys, hashlib, shutil, tempfile, msvcrt
import psutil, time, subprocess, pathlib, os, ctypes as C, csv, json
from ctypes import wintypes as W
P=pathlib.Path
pdh=C.WinDLL('pdh')
query=W.HANDLE()
if pdh.PdhOpenQueryW(None,0,C.byref(query)): raise RuntimeError("PDH")
counters=[]
for field in ('Pages Input/sec','Pages Output/sec','% Committed Bytes In Use'):
 c=W.HANDLE()
 if pdh.PdhAddEnglishCounterW(query,'\\Memory\\'+field,0,C.byref(c)): raise RuntimeError(field)
 counters.append(c)
class V(C.Structure):
 _fields_=[('s',W.DWORD),('v',C.c_double)]
def sample():
 pdh.PdhCollectQueryData(query)
 r=[]
 for c in counters:
  v=V()
  r.append(round(v.v,1) if pdh.PdhGetFormattedCounterValue(c,0x200,None,C.byref(v))==0 else None)
 return [round(psutil.virtual_memory().available/1048576),psutil.cpu_percent()]+r

if not __debug__: raise RuntimeError("Run without -O")
OUT=P('../VisualProduction')
ROOT=P('../CanonicalProduction')/'v2'
CFG=P('docs/visual_m4_candidate.json')
R=os.environ['RS_EXE']
IDS=['v2_s%03d_r%02d'%(s,r) for s in range(1,241) for r in range(1,11)]
def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def preflight():
    assert sha(CFG)=='a3ca33e6337c4538470894eab056dd4d05c5e778d8301ddec79b7b094f68f0ea'
    assert sha(P('docs/visual_m4_certification.md'))=='78a7bec0b5ead3a9db07ecff1241dd5ac39f84205de25f71bdf9c4cc0a5f14fb'
    cfg=json.loads(CFG.read_text())
    for name,pin in cfg['source'].items(): assert sha(P(name))==pin,name
    assert sha(P('renv.lock'))==cfg['lock_sha256']
    for group in ('reader','specifications'):
        for name,pin in cfg[group].items(): assert sha(ROOT/name)==pin,name
    for name,pin in cfg['plan'].items(): assert sha(ROOT/'config'/(name+'.csv'))==pin,name
    with (ROOT/'config/datasets.csv').open() as f:
        assert [x['dataset_id'] for x in csv.DictReader(f)]==IDS
    assert not os.environ.get('VISUAL_PRODUCTION_APPROVED')
    assert shutil.disk_usage('..').free>10*1024**3
    assert not any((p.info['name'] or '').lower()=='rscript.exe'
                   for p in psutil.process_iter(['name'])), 'Another Rscript is active'

WORKER=r"""
source('scripts/run_visual_v2_batch.R')
ctx <- visual_contract('../CanonicalProduction')
config <- visual_config(ctx)
frozen <- jsonlite::read_json('docs/visual_m4_candidate.json')
actual <- jsonlite::fromJSON(jsonlite::toJSON(config,auto_unbox=TRUE,null='null'),simplifyVector=FALSE)
stopifnot(identical(actual,frozen[names(actual)]))
run <- Sys.getenv('RUN_DIR')
action <- Sys.getenv('WORK')
out <- '../VisualProduction'
stopifnot(action %in% c('run','verify','test'))

connection <- file('stdin','r')
ids <- readLines(file.path(run,'ids.txt'))
for (id in ids) {
  token <- readLines(connection,n=1L,warn=FALSE)
  if (!identical(token,id)) stop('Supervisor stopped')
  dir <- file.path(out,'production',id)
  if (action=='run') {
    stopifnot(Sys.getenv('VISUAL_PRODUCTION_APPROVED')=='yes')
    logs <- function() list.files(file.path(out,'production'),pattern='^batch-.*[.]csv$')
    old <- logs()
    row <- visual_batch(ctx,out,'production',id,approved=TRUE)
    log <- setdiff(logs(),old)
    stopifnot(length(log)==1L)
    record <- read.csv(file.path(out,'production',log))
    stopifnot(nrow(record)==1L,record$dataset_id==id,record$status==row$status,
              row$status %in% c('success','resumed'))
  } else {
    stopifnot(!nzchar(Sys.getenv('VISUAL_PRODUCTION_APPROVED')))
    if (action=='verify') {
      input <- visual_input(ctx,id,'production')
      key <- digest::digest(list(config,input$identity),algo='sha256')
      visual_checkpoint(dir,key,input)
    }
    log <- action
  }
  cat(id,log,sum(gc()[,2]),sep=',',file=file.path(run,paste0(id,'.done')))
}
Sys.unsetenv('VISUAL_PRODUCTION_APPROVED')
"""
def unsafe(info):
    ram,cpu,reads,writes,commit=info
    return ram<250 or commit>=90 or (ram<400 and (writes>150 or reads>1500))

def execute(folder,ids,action):
    preflight()
    folder.mkdir()
    (folder/'ids.txt').write_text(''.join(i+'\n' for i in ids))
    sample()
    time.sleep(1)
    first=sample()
    print(folder.name,action,ids[0],ids[-1],first,flush=True)
    assert None not in first and first[0]>=1024 and not unsafe(first)
    env=dict(os.environ,RUN_DIR=str(folder),WORK=action,LC_ALL='C',
             MKL_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1',OMP_NUM_THREADS='1')
    if action=='run':env['VISUAL_PRODUCTION_APPROVED']='yes'
    stopped=folder.parent/'STOP'
    assert not stopped.exists()
    with (folder/'monitor.csv').open('x',newline='') as fp,(folder/'worker.log').open('x') as log:
        w=csv.writer(fp)
        w.writerow(['time','id','rss','peak','available','cpu','pagesin','pagesout','commit'])
        script=folder/'worker.R'
        script.write_text(WORKER,encoding='utf8')
        child=subprocess.Popen([R,'--vanilla',str(script)],stdin=subprocess.PIPE,
                               stdout=log,stderr=subprocess.STDOUT,env=env)
        del env
        pressure=0
        try:
            for index,id in enumerate(ids,1):
                assert not stopped.exists()
                child.stdin.write((id+'\n').encode())
                child.stdin.flush()
                done=folder/(id+'.done')
                while True:
                    time.sleep(.5)
                    info=sample()
                    assert None not in info,'PDH unavailable'
                    try:
                        ps=psutil.Process(child.pid)
                        mem=max([p.memory_info() for p in [ps]+ps.children(recursive=True)],key=lambda x:x.peak_wset)
                        w.writerow([time.time(),id,mem.rss,mem.peak_wset,*info])
                        fp.flush()
                    except psutil.NoSuchProcess: pass
                    pressure=pressure+1 if unsafe(info) else 0
                    if pressure>=4 or info[0]<120 or stopped.exists():
                        stopped.touch(exist_ok=True)
                        raise RuntimeError('Controlled pause')
                    if done.exists() and done.stat().st_size: break
                    if child.poll() is not None: raise RuntimeError('Check worker.log')
                if index%10==0:print(index,id,info,flush=True)
        finally:
            child.stdin.close()
            code=child.wait()
            print(action,'exit',code,flush=True)
            if code: print((folder/'worker.log').read_text(errors='replace')[-600:])
        assert code==0 and not os.environ.get('VISUAL_PRODUCTION_APPROVED')
        assert len(list(folder.glob('*.done')))==len(ids)

def main():
    args=sys.argv[1:]
    if args==['test']:
        assert unsafe([200,0,0,0,50]) and unsafe([1100,0,0,0,91])
        assert unsafe([350,0,0,200,50]) and not unsafe([1200,0,0,0,60])
        assert IDS[49]=='v2_s005_r10' and IDS[50]=='v2_s006_r01'
        with tempfile.TemporaryDirectory() as d:
            execute(P(d)/'probe',IDS[:2],'test')
        return
    assert len(args)==3 and args[0]=='approved'
    lo,hi=map(int,args[1:])
    assert 1<=lo<=hi<=48
    OUT.mkdir(exist_ok=True)
    with (OUT/'supervisor.lock').open('a+b') as handle:
        handle.seek(0)
        msvcrt.locking(handle.fileno(),msvcrt.LK_NBLCK,1)
        for n in range(lo,hi+1):
            ids=IDS[(n-1)*50:n*50]
            assert len(ids)==50
            for action in ('run','verify'):
                path=OUT/('%02d-%s-%d'%(n,action,time.time_ns()))
                execute(path,ids,action)
if __name__=='__main__':main()
