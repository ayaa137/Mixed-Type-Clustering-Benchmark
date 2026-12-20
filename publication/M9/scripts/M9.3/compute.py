"""M9.3. Run python -B compute.py from a fresh M9.3 directory beside tables/."""
import os
for v in ['OPENBLAS_NUM_THREADS','MKL_NUM_THREADS','OMP_NUM_THREADS','NUMEXPR_NUM_THREADS','BLIS_NUM_THREADS']:
    os.environ[v]='1'
import sys,ctypes,hashlib,csv,json,itertools,platform
from pathlib import Path
D=Path(__file__).resolve().parent
R=D.parent
def sha(f):
    with f.open('rb') as h:return hashlib.file_digest(h,'sha256').hexdigest()
def ram():
    if os.name!="nt":return -1
    m=(ctypes.c_ulonglong*8)();m[0]=64
    if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m)):raise RuntimeError('RAM check')
    return m[2]//2**20
if not __debug__:raise RuntimeError('Assertions required')
initial=ram()
assert initial==-1 or initial>360,initial
import numpy as np, scipy
from scipy.stats import rankdata
A=['huang','gower_kproto','gower_pam']
E=['famd','umap']
F=['local','global_rank']
L=['pooled','between','within']
labels=list(itertools.product(L,A,E,F))
cols=[a+'_ari' for a in A]+[e+'_'+f for e in E for f in F]
seed=20261219092
B=10000
batch=32
def source():
    files=['protocol.md','tables/integrated.csv','freeze.json']
    pins={name:sha(R/name) for name in files}
    assert json.loads((R/'freeze.json').read_text())['protocol_sha256']==pins['protocol.md']
    with (R/files[1]).open(newline='',encoding='utf-8-sig') as h:
        records=sorted(csv.DictReader(h),key=lambda r:r['dataset_id'])
    assert len(records)==2400
    for j,r in enumerate(records):
        s='v2_s%03d'%(1+j//10)
        assert r['scenario_id']==s and int(r['repetition'])==j%10+1 and r['dataset_id']==s+'_r%02d'%(1+j%10)
    x=np.array([[float(r[c]) for c in cols] for r in records]).reshape(240,10,7)
    assert np.isfinite(x).all() and (abs(x)<=1).all()
    return x,{k:pins[k] for k in files}
def cross(x):
    z=x-x.mean(1,keepdims=True)
    with np.errstate(invalid='ignore',divide='ignore'):
        z/=np.sqrt((z*z).sum(1,keepdims=True))
    return (z[:,:,:3].transpose(0,2,1)@z[:,:,3:]).reshape(len(x),12)
def calc(x):
    pool=x.reshape(len(x),2400,7)
    between=x.mean(2)
    within=(x-between[:,:,None,:]).reshape(pool.shape)
    p=np.concatenate([cross(a) for a in (pool,between,within)],axis=1)
    # All ten observations are present, including repeated draws. Average ranks center at 5.5.
    r=np.concatenate([cross(rankdata(a,method='average',axis=1)) for a in (pool,between)]+
                     [cross((rankdata(x,method='average',axis=2)-5.5).reshape(pool.shape))],axis=1)
    return p,r
def comparisons():
    pairs=[]
    for j,axis,high,low in [(2,'embedding','umap','famd'),(1,'algorithm','gower_kproto','huang'),
                            (1,'algorithm','gower_pam','huang'),(3,'endpoint','local','global_rank'),
                            (0,'level','between','within')]:
        for i,k in enumerate(labels):
            if k[j]==high:
                other=list(k);other[j]=low
                pairs.append((axis,i,labels.index(tuple(other))))
    assert len(pairs)==72 and len(set(pairs))==72
    return pairs
def diffs(x):
    _,i,j=zip(*comparisons())
    return x[...,list(i)]-x[...,list(j)]
def cov_error(x):
    z=x.mean(1)
    cov=lambda t:np.cov(t.reshape(-1,7),rowvar=False,ddof=0)
    return float(np.max(abs(cov(x)-cov(z)-cov(x-z[:,None,:]))))
def simulate():
    x,pins=source()
    print('Inputs verified, RAM MiB',initial,flush=True)
    obs,rank=calc(x[None])
    err=cov_error(x)
    assert err<1e-12
    rng=np.random.Generator(np.random.PCG64(seed))
    h=hashlib.sha256()
    p=np.empty((B,36));r=np.empty_like(p)
    low=initial
    for j in range(0,B,batch):
        n=min(batch,B-j)
        draw=rng.integers(0,10,(n,240,10),dtype=np.uint8)
        h.update(draw.tobytes())
        y=x[np.arange(240)[None,:,None],draw]
        p[j:j+n],r[j:j+n]=calc(y)
        if j%1024==0:
            low=min(low,ram())
            print(j+n,flush=True)
    meta=dict(inputs=pins,python=platform.python_version(),numpy=np.__version__,scipy=scipy.__version__,
              rng='PCG64',seed=seed,shape=[B,240,10],schedule_sha256=h.hexdigest(),dtype='uint8 C order',
              workers=1,batch=batch,initial_MiB=initial,min_sampled_MiB=low,covariance_max_error=err)
    with (D/'bootstrap.npz').open('xb') as f:
        np.savez(f,pearson=p,spearman=r,point=obs[0],rank=rank[0],metadata=json.dumps(meta))
    print('Completed',B,'replicates',h.hexdigest())
if __name__=='__main__':simulate()