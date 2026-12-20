"""After compute.py, run python -B finish.py. Outputs are created exclusively."""
from compute import *
import tempfile
def reference(x):
    # Independent orientation, correlation routine and ranking path.
    a=x.transpose(2,0,1)
    pool=a.reshape(7,-1)
    means=a.mean(2)
    res=(a-means[:,:,None]).reshape(7,-1)
    ranks=np.apply_along_axis(rankdata,2,a)
    ranks-=ranks.mean(2,keepdims=True)
    def corr(*args):
        return np.stack([np.corrcoef(t)[:3,3:] for t in args]).ravel()
    return corr(pool,means,res),corr(np.apply_along_axis(rankdata,1,pool),
        np.apply_along_axis(rankdata,1,means),ranks.reshape(7,-1))
def family(point,draws,z):
    ok=np.isfinite(draws).all(1)
    if z:ok&=(abs(draws)<1).all(1)
    assert ok.sum()>=9900 and np.isfinite(point).all() and (not z or (abs(point)<1).all())
    tr=np.arctanh if z else lambda x:x
    back=np.tanh if z else lambda x:x
    u=tr(draws[ok]);center=tr(point)
    sd=u.std(axis=0,ddof=1)
    assert np.all(sd>0)
    maxima=np.max(abs(u-center)/sd,axis=1)
    crit=np.quantile(maxima,.95,method='linear')
    lo,hi=back(center-crit*sd),back(center+crit*sd)
    lower,upper=np.quantile(draws[ok],[.025,.975],axis=0,method='linear')
    assert np.all((lo<=point)&(point<=hi)&(lower<=upper))
    covered=((draws[ok]>=lo)&(draws[ok]<=hi)).all(axis=1).mean()
    assert abs(covered-.95)<.001
    out=[dict(estimate=v,sim95_low=l,sim95_high=h,marginal95_low=q,marginal95_high=t,
              calibration_sd=s) for v,l,h,q,t,s in zip(point,lo,hi,lower,upper,sd)]
    return out,dict(size=len(point),scale='Fisher z' if z else 'raw difference',
            critical=float(crit),valid=int(ok.sum()),invalid=int((~ok).sum()),
            excluded_endpoints=0,empirical_joint_fraction=float(covered))
def write(name,items):
    with (D/name).open('x',encoding='utf-8',newline='') as f:
        w=csv.DictWriter(f,fieldnames=items[0].keys(),lineterminator='\n')
        w.writeheader();w.writerows(items)
    with (D/name).open() as f:
        assert list(csv.DictReader(f))==[{k:str(v) for k,v in x.items()} for x in items]
def figure(rows):
    with tempfile.TemporaryDirectory(dir=D) as tmp:
        os.environ['MPLCONFIGDIR']=tmp
        import matplotlib as mpl
        mpl.use('Agg')
        import matplotlib.pyplot as plt
        from PIL import Image
        fig,axes=plt.subplots(1,3,figsize=(11,6),sharex=True,sharey=True)
        left=min(-.2,np.floor(min(t['sim95_low'] for t in rows)*5)/5)
        for ax,lev,title in zip(axes,L,['Pooled','Between scenarios','Within scenarios']):
            ax.set_title(title,fontsize=12,weight='bold',pad=10)
            ax.axvline(0,color='#687580',lw=.9)
            ax.set_axisbelow(True);ax.grid(axis='x',color='#e4e9ec')
            for j in [3.5,7.5]:ax.axhline(j,color='#c8d1d6',lw=.8)
            for j,t in enumerate(x for x in rows if x['level']==lev):
                c='#006d72' if t['endpoint']=='local' else '#aa491c'
                ax.plot([t['sim95_low'],t['sim95_high']],[j,j],color=c,lw=2)
                ax.scatter(t['estimate'],j,s=33,facecolor=c,edgecolor='white',linewidth=.5,zorder=3)
            ax.spines[['left','top','right']].set_visible(False)
            ax.tick_params(axis='y',length=0,pad=7)
            ax.set(ylim=(11.65,-.65),xlim=(left-.03,1.03),xticks=np.round(np.arange(left,1.01,.2),1))
            ax.tick_params(axis='x',labelsize=9)
        names=['Huang','Gower k-prototypes','Gower PAM']
        axes[0].set_yticks(range(12),[f'{a}   /   {e}   /   {f}' for a in names for e in ('FAMD','UMAP') for f in ('Local','Global')],fontsize=9)
        fig.suptitle('Clustering agreement and visual fidelity',fontsize=16,weight='bold',y=.975)
        fig.supxlabel('Pearson correlation with ARI   ·   Simultaneous 95% intervals across 36 associations',fontsize=10,y=.035)
        fig.tight_layout(rect=(0,.06,1,.93))
        with (D/'associations.png').open('xb') as f:fig.savefig(f,format='png',dpi=160)
        plt.close(fig)
        with Image.open(D/'associations.png') as im:im.verify()
        return mpl.__version__
def main():
    x,pins=source()
    with np.load(D/'bootstrap.npz',allow_pickle=False) as pack:
        p,r,o,s=[pack[k] for k in ('pearson','spearman','point','rank')]
        meta=json.loads(str(pack['metadata']))
    assert meta['inputs']==pins and p.shape==r.shape==(B,36)
    rng=np.random.Generator(np.random.PCG64(seed))
    # NumPy bounded uint8 generation may discard buffered bytes at call boundaries.
    # Replay the recorded call sizes, then use the saved schedule for any later batching.
    schedule=np.empty((B,240,10),dtype=np.uint8)
    step=meta['batch']
    for start in range(0,B,step):
        block=schedule[start:start+step]
        block[:]=rng.integers(0,10,block.shape,dtype=np.uint8)
    assert sha_bytes(schedule)==meta['schedule_sha256']
    checks=[-1,0,31,32,4999,9999];error=0.
    for j in checks:
        y=x if j<0 else np.stack([a[t] for a,t in zip(x,schedule[j])])
        for actual,ref in zip((o,s) if j<0 else (p[j],r[j]),reference(y)):
            error=max(error,float(abs(actual-ref).max()))
            np.testing.assert_allclose(actual,ref,rtol=0,atol=2e-12)
    meta["schedule_replay_method"]="PCG64 uint8 calls of 32 replicates, final 16. Use schedule.npy for arbitrary downstream batching."
    assert np.isfinite(r).all() and np.isfinite(s).all()
    primary,meta['primary']=family(o,p,True)
    d=diffs(p);dp=diffs(o)
    contrasts,meta['contrasts']=family(dp,d,False)
    rows=[]
    for j,(l,a,e,f) in enumerate(labels):
        q=np.quantile(r[:,j],[.025,.975],method='linear')
        rows.append(dict(level=l,algorithm=a,embedding=e,endpoint=f,datasets=2400,scenarios=240,
            units=240 if l=='between' else 2400,**primary[j],spearman=s[j],
            spearman_descriptive_p025=q[0],spearman_descriptive_p975=q[1]))
    ct=[]
    for (axis,i,j),vals in zip(comparisons(),contrasts):
        assert sum(u!=v for u,v in zip(labels[i],labels[j]))==1
        ct.append(dict(axis=axis,**{prefix+key:v for prefix,k in [('first_',i),('second_',j)]
              for key,v in zip(('level','algorithm','embedding','endpoint'),labels[k])},**vals))
    assert CounterAxis(ct)=={'embedding':18,'algorithm':24,'endpoint':18,'level':12}
    meta.update(reference_draws_zero_based=checks[1:],checked_original=True,reference_max_error=error,
        schedule_replay=True,constant_original_variables=0,spearman_invalid=0,
        spearman_scope='descriptive only, marginal bootstrap quantiles',sd_ddof=1,quantile='linear',
        contrast_direction='first minus second',contrast_counts=CounterAxis(ct))
    print('ranges',[(l,round(min(o[j:j+12]),4),round(max(o[j:j+12]),4)) for j,l in zip(range(0,36,12),L)])
    print('max rank change',max(abs(s-o)),'error',error,'families',meta['primary'],meta['contrasts'])
    meta['matplotlib']=figure(rows)
    with (D/'schedule.npy').open('xb') as f:np.save(f,schedule,allow_pickle=False)
    assert sha_bytes(np.load(D/'schedule.npy',allow_pickle=False))==meta['schedule_sha256']
    write('associations.csv',rows);write('contrasts.csv',ct)
    with (D/'validation.json').open('x') as h:json.dump(meta,h,indent=2)
    names=['schedule.npy','compute.py','finish.py','bootstrap.npz','associations.csv','contrasts.csv','associations.png','validation.json']
    with (D/'SHA256SUMS').open('x',newline='\n') as h:
        for name in names:h.write(sha(D/name)+'  '+name+'\n')
    for line in (D/'SHA256SUMS').read_text().splitlines():assert sha(D/line[66:])==line[:64]
    print('Verified',len(names),sha(D/'SHA256SUMS'))
def CounterAxis(ct):
    from collections import Counter
    return dict(Counter(t['axis'] for t in ct))
def sha_bytes(schedule):return hashlib.sha256(schedule.tobytes()).hexdigest()
if __name__=='__main__':main()