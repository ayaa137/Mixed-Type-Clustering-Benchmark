"""M9.5 shared readers for results.py. Use scripts/replay.py."""
import os
for t in ('OPENBLAS_NUM_THREADS','MKL_NUM_THREADS','OMP_NUM_THREADS','BLIS_NUM_THREADS','NUMEXPR_NUM_THREADS'):os.environ[t]='1'
import hashlib,ctypes,platform,csv,io,zipfile,json,itertools
from pathlib import Path
if not __debug__:raise RuntimeError('Assertions required')
def ram():
    if os.name!="nt":return -1
    m=(ctypes.c_ulonglong*8)();m[0]=64
    assert ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m[2]//2**20
initial=ram()
assert initial==-1 or initial>=190,initial
import numpy as np
D=Path(__file__).resolve().parent
R=D.parent
A=['huang','gower_kproto','gower_pam'];E=['famd','umap']
F=['f1','precision','recall'];L=['pooled','between','within']
G=['gower','rms','unordered'];K=['5','10','15','20','30','relative']
Q=[5,10,20];H=['pooled','by_n']
V=['famd_local','umap_local','famd_global_rank','umap_global_rank']
flags=['all_four','both_local','both_global_rank','famd_local_win','discordant']
C='VisualAnalysis-M63-final/';M='VisualAnalysis-M81/'
def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def read(p):
    with p.open(encoding='utf-8-sig',newline='') as f:return list(csv.DictReader(f))
def records(z,s):
    with z.open(s+'.csv') as f,io.TextIOWrapper(f,encoding='utf-8-sig',newline='') as t:yield from csv.DictReader(t)
def write(name,items):
    with (D/name).open('x',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=items[0],lineterminator='\n');w.writeheader()
        for row in items:w.writerow({k:'NA' if isinstance(v,float) and not np.isfinite(v) else v for k,v in row.items()})
def base():
    r=sorted(read(R/'tables/integrated.csv'),key=lambda x:x['dataset_id'])
    assert [x['dataset_id'] for x in r]==['v2_s%03d_r%02d'%(i//10+1,i%10+1) for i in range(2400)]
    return r,np.array([int(x['n']) for x in r]),np.array([[float(x[a+'_ari']) for a in A] for x in r])
def mask(x,c):
    low=x<=c
    l=low[...,:2].all(-1);g=low[...,2:].all(-1)
    dl=x[...,1]-x[...,0];dg=x[...,3]-x[...,2]
    return np.stack((l&g,l,g,dl<0,dl*dg<0),axis=-1)
def match(vals,group,w):
    den=np.bincount(group,weights=w,minlength=2400)
    out=np.stack([np.bincount(group,weights=np.where(w,v,0),minlength=2400)/np.where(den>0,den,np.nan) for v in vals.T],1)
    # Replicate M9.2's Python float summation for ties of three or more.
    for i in np.flatnonzero(den>=3):
        part=vals[w&(group==i)]
        out[i]=[sum(col.tolist())/len(col) for col in part.T]
    return out
