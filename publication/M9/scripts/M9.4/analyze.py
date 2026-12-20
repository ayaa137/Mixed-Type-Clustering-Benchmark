"""Run python -B analyze.py then python -B finish.py in a new sibling of M9.3."""
import os
for v in ('OPENBLAS_NUM_THREADS','MKL_NUM_THREADS','OMP_NUM_THREADS','NUMEXPR_NUM_THREADS','BLIS_NUM_THREADS'):
    os.environ[v]='1'
import json,csv,hashlib,ctypes,platform,itertools
from pathlib import Path
if not __debug__:raise RuntimeError('Assertions required')
D=Path(__file__).resolve().parent
R=D.parent
T=R/'M9.3'
def ram():
    if os.name!="nt":return -1
    m=(ctypes.c_ulonglong*8)();m[0]=64
    assert ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m[2]//2**20
start=ram()
assert start==-1 or start>=360,start
import numpy as np, scipy
from scipy.stats import rankdata
A=['huang','gower_kproto','gower_pam']
E=['famd','umap']
F=['f1','precision','recall']
L=['pooled','between','within']
S=['matched','complete','existing']
G=['K','n','p','composition','BarOmega','PiLow']
labels=list(itertools.product(L,F,A,E))
def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def read(p):
    with p.open(encoding='utf-8-sig',newline='') as f:return list(csv.DictReader(f))
def inputs():
    pins={name:sha(R/name) for name in ['protocol.md','tables/integrated.csv','tables/minority_matched.csv','M9.3/schedule.npy']}
    schedule=np.load(T/'schedule.npy',mmap_mode='r',allow_pickle=False)
    assert schedule.shape==(10000,240,10) and schedule.dtype==np.uint8 and schedule.max()<10
    assert hashlib.sha256(schedule).hexdigest()==json.loads((T/'validation.json').read_text())['schedule_sha256']
    rows=sorted(read(R/'tables/integrated.csv'),key=lambda r:r['dataset_id'])
    md=read(R/'tables/minority_matched.csv')
    m={(r['dataset_id'],r['algorithm']):r for r in md}
    assert len(rows)==2400 and len(m)==len(md)==7200
    data=np.full((3,2400,11),np.nan)
    for j,row in enumerate(rows):
        i=row['dataset_id']
        assert i=='v2_s%03d_r%02d'%(1+j//10,1+j%10)
        group=[m[i,a] for a in A];first=group[0]
        for k in ['eligibility','coverage','minima','min_count','eligible_minima','famd_retention','umap_retention']:
            assert len({r[k] for r in group})==1
            row[k]=first[k]
        for ix,mode in enumerate(S):
            if first['eligibility']=='undefined' or (mode=='complete' and first['eligibility']!='complete'):continue
            prefix='all_minima_' if mode=='existing' else 'matched_'
            data[ix,j]=[float(q[prefix+f]) for f in F for q in group]+[float(first[e+'_retention']) for e in E]
    assert np.isfinite(data[:,:,0]).sum(1).tolist()==[2393,2390,2393]
    assert np.array_equal(np.isnan(data),np.broadcast_to(np.isnan(data[:,:,:1]),data.shape))
    ari=np.array([[float(r[a+'_ari']) for a in A]+[float(r[e+'_'+f]) for e in E for f in ('local','global_rank')] for r in rows])
    return rows,data.reshape(3,240,10,11),ari.reshape(240,10,7),schedule,pins

def corr(z,w,nleft):
    # z and w have shape batch x cell x repetition x variable (singleton for weights).
    mu=(z*w).sum((1,2),keepdims=True)/w.sum((1,2),keepdims=True)
    t=((z-mu)*np.sqrt(w)).reshape(len(z),-1,z.shape[-1])
    with np.errstate(divide='ignore',invalid='ignore'):
        t/=np.sqrt(np.einsum('bij,bij->bj',t,t))[:,None,:]
    return (t[:,:,:nleft].transpose(0,2,1)@t[:,:,nleft:]).reshape(len(t),-1)

def rankspec(x):
    # Tied value groups are fixed across resamples. Zero-weight groups contribute no mass.
    z=np.nan_to_num(x,nan=2.).reshape(-1,x.shape[-1]).T
    pool=np.stack([np.unique(col,return_inverse=True)[1] for col in z])
    local=np.argsort(np.argsort(z.reshape(len(z),-1,10),axis=2,kind='stable'),axis=2,kind='stable')
    # replace ordinal positions by the first position of a tie
    vals=np.sort(z.reshape(len(z),-1,10),axis=2)
    first=np.maximum.accumulate(np.where(np.diff(vals,prepend=-np.inf,axis=2)!=0,np.arange(10),0),axis=2)
    local=np.take_along_axis(first,local,axis=2)+10*np.arange(x.shape[0])[None,:,None]
    return pool,local.reshape(len(z),-1)
def weighted_rank(w,spec,local):
    n=w.shape[1]*10;b=len(w)
    out=np.empty((b,n,len(spec)))
    offset=(np.arange(b)*n)[:,None]
    mass=w.reshape(-1)
    for j,groups in enumerate(spec):
        idx=(groups[None,:]+offset).ravel()
        freq=np.bincount(idx,weights=mass,minlength=b*n).reshape(-1,10 if local else n)
        mid=freq.cumsum(1)-.5*freq+.5
        out[:,:,j]=mid.ravel()[idx].reshape(b,n)
    return out.reshape(b,-1,10,len(spec))
def calculate(x,weight,left=9,spec=None):
    if spec is None:spec=rankspec(x)
    w=weight[:,:,:,None]*np.isfinite(x[None,:,:,:1])
    v=np.nan_to_num(x)[None]
    total=w.sum(2,keepdims=True)
    bad=(total==0).any((1,2,3))
    mu=(w*v).sum(2,keepdims=True)/np.maximum(total,1)
    unit=np.ones_like(total)
    pear=[corr(v+np.zeros_like(w),w,left),corr(mu,unit,left),corr(v-mu,w,left)]
    rank=[corr(weighted_rank(w,spec[0],False),w,left),corr(rankdata(mu,axis=1),unit,left),
          corr(weighted_rank(w,spec[1],True)-(total+1)/2,w,left)]
    both=np.stack([np.concatenate(z,1) for z in [pear,rank]],1)
    both[bad]=np.nan
    return both
def weights(draw):
    b=len(draw)
    return np.bincount((draw+10*np.arange(b*240).reshape(b,240,1)).ravel(),minlength=b*2400).reshape(b,240,10)
def run():
    rows,data,ari,schedule,pins=inputs()
    print('Verified inputs and schedule. RAM MiB',start,flush=True)
    specs=[rankspec(x) for x in data]
    observed=np.stack([calculate(x,np.ones((1,240,10)))[0] for x in data])
    boot=np.empty((10000,3,2,54))
    low=start
    for j in range(0,10000,24):
        w=weights(schedule[j:j+24])
        for k,x in enumerate(data):
            boot[j:j+len(w),k]=calculate(x,w,spec=specs[k])
        if j%2016==0:
            low=min(low,ram());print(j+len(w),flush=True)
    meta=dict(inputs=pins,python=platform.python_version(),scipy=scipy.__version__,numpy=np.__version__,workers=1,batch=24,initial_MiB=start,min_sampled_MiB=low,axes=['replicate',S,['Pearson','Spearman'],'level x metric x algorithm x embedding'],labels=labels)
    with (D/'bootstrap.npz').open('xb') as f:np.savez(f,observed=observed,bootstrap=boot,metadata=json.dumps(meta))
    print('10000 done')
if __name__=='__main__':run()