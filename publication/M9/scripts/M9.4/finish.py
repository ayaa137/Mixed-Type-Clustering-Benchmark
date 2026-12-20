"""M9.4 output, independent checks and hash manifest. Run after analyze.py."""
from analyze import *
from collections import Counter
import zipfile
def direct(x,left):
    # Explicit expanded observations, standard midranks and correlation matrix.
    def co(v):return np.corrcoef(v.T)[:left,left:].ravel()
    mask=np.isfinite(x[:,:,0])
    assert mask.any(1).all()
    pool=x[mask];mu=np.nanmean(x,axis=1)
    res=(x-mu[:,None,:])[mask]
    rank=rankdata(np.where(mask[:,:,None],x,np.inf),axis=1,method='average')
    within=(rank-(mask.sum(1)[:,None,None]+1)/2)[mask]
    return np.array([np.concatenate([co(pool),co(mu),co(res)]),
                     np.concatenate([co(rankdata(pool,axis=0)),co(rankdata(np.round(mu,12) if left==9 else mu,axis=0)),co(within)])])
def confidence(pt,b):
    ids=[j for j,t in enumerate(labels) if t[1]=='f1']
    orig=pt[0,0,ids];draw=b[:,0,0,:][:,ids]
    valid=np.isfinite(draw).all(1)&(abs(draw)<1).all(1)
    assert valid.sum()>=9900 and (abs(orig)<1).all()
    z=np.arctanh(orig);zb=np.arctanh(draw[valid])
    sd=zb.std(0,ddof=1);assert (sd>0).all()
    mx=np.max(abs(zb-z)/sd,axis=1)
    q=np.quantile(mx,.95,method='linear')
    lo,hi=np.tanh(z-q*sd),np.tanh(z+q*sd)
    cover=((draw[valid]>=lo)&(draw[valid]<=hi)).all(1).mean()
    assert abs(cover-.95)<.001 and len(ids)==18
    return dict(zip(ids,zip(lo,hi,sd))),dict(size=18,scale='Fisher z',critical=float(q),ddof=1,valid=int(valid.sum()),invalid=int((~valid).sum()),boundary_or_constant_endpoints=0,joint_fraction=float(cover))
def outputs(pt,b,meta):
    ci,meta['matched_f1_family']=confidence(pt,b)
    out=[]
    for k,s in enumerate(S):
        ok=np.isfinite(b[:,k]).all((1,2))
        meta[s+'_descriptive_invalid_draws']=int((~ok).sum())
        assert ok.sum()>=9900
        low,high=np.quantile(b[ok,k],[.025,.975],axis=0,method='linear')
        for j,(l,f,a,e) in enumerate(labels):
            primary=k==0 and f=='f1'
            lo,hi,sd=ci[j] if primary else ('NA',)*3
            out.append(dict(sample=s,level=l,metric=f,algorithm=a,embedding=e,datasets=[2393,2390,2393][k],
               scenarios=240,scope='primary' if primary else 'descriptive',pearson=pt[k,0,j],
               sim95_low=lo,sim95_high=hi,fisher_sd=sd,pearson_p025=low[0,j],pearson_p975=high[0,j],
               spearman=pt[k,1,j],spearman_p025=low[1,j],spearman_p975=high[1,j]))
    return out
def strata(rows,dat,ari):
    el=[];tab=[]
    arilab=list(itertools.product(L,A,E,['local','global_rank']))
    ref=read(T/'associations.csv')
    allari=direct(ari,3)
    np.testing.assert_allclose(allari,[[float(t[key]) for t in ref] for key in ['estimate','spearman']],atol=2e-12,rtol=0)
    for count in range(3):
        for factors in itertools.combinations(G,count):
            groups={}
            for j,r in enumerate(rows[::10]):
                key=tuple(r[f] for f in factors)
                groups.setdefault(key,[]).append(j)
            assert sum(map(len,groups.values()))==240
            for key,idx in groups.items():
                group=[rows[10*j+h] for j in idx for h in range(10)]
                assert all(tuple(x[f] for f in factors)==key for x in group)
                info=dict(factor1=factors[0] if count else 'overall',value1=key[0] if count else 'all',
                          factor2=factors[1] if count==2 else '',value2=key[1] if count==2 else '',scenarios=len(idx))
                c=Counter(x['eligibility'] for x in group)
                n=len(group)-c['undefined']
                avg=lambda f:float(np.mean([float(r[f]) for r in group]))
                el.append(dict(**info,datasets=len(group),matched=n,complete=c['complete'],partial=c['partial'],undefined=c['undefined'],
                    tied_minima=sum(int(x['minima'])>1 for x in group),mean_min_share=avg('min_share'),mean_coverage=avg('coverage'),
                    minima=sum(int(x['minima']) for x in group),eligible_minima=sum(int(x['eligible_minima']) for x in group)))
                if not count:continue
                ar=direct(ari[idx],3);mi=direct(dat[idx],9)
                assert np.isfinite(ar).all() and np.isfinite(mi).all() and np.isfinite(dat[idx,:,0]).sum()==n
                for j,(l,a,e,f) in enumerate(arilab):
                    tab.append(dict(**info,level=l,metric='ari',algorithm=a,embedding=e,visual=f,datasets=len(group),pearson=ar[0,j],spearman=ar[1,j]))
                for j,(l,f,a,e) in enumerate(labels):
                    tab.append(dict(**info,level=l,metric=f,algorithm=a,embedding=e,visual='minority_retention',datasets=n,pearson=mi[0,j],spearman=mi[1,j]))
    assert len({(t['factor1'],t['factor2']) for t in el})==22 and len(tab)==90*(len(el)-1)
    return el,tab
def write(name,items):
    with (D/name).open('x',encoding='utf-8',newline='') as h:
        w=csv.DictWriter(h,fieldnames=items[0].keys(),lineterminator='\n')
        w.writeheader();w.writerows(items)
    with (D/name).open() as h:
        rr=csv.DictReader(h)
        for t in items:assert next(rr)=={k:str(v) for k,v in t.items()}
        assert next(rr,None) is None
def run_all():
    rows,data,ari,schedule,pins=inputs()
    with np.load(D/'bootstrap.npz',allow_pickle=False) as z:
        pt,b,meta=z['observed'],z['bootstrap'],json.loads(str(z['metadata']))
    assert meta['inputs']==pins and b.shape==(10000,3,2,54)
    # Recompute only between-cell Spearman, normalizing arithmetic noise before midranks.
    # bootstrap.npz is the raw computation cache. The CSVs use the corrected ranks.
    changed=0
    def between(x,w):
        w=w[:,:,:,None]*np.isfinite(x[None,:,:,:1])
        tot=w.sum(2,keepdims=True)
        mu=(np.nan_to_num(x)[None]*w).sum(2,keepdims=True)/np.maximum(1,tot)
        r=corr(rankdata(np.round(mu,12),axis=1),np.ones_like(tot),9)
        r[(tot==0).any((1,2,3))]=np.nan
        return r
    for k,x in enumerate(data):
        pt[k,1,18:36]=between(x,np.ones((1,240,10)))[0]
    for j in range(0,10000,24):
        w=weights(schedule[j:j+24])
        for k,x in enumerate(data):
            target=b[j:j+len(w),k,1,18:36]
            corrected=between(x,w)
            changed+=int(np.sum(abs(target-corrected)>1e-12))
            target[:]=corrected
    meta.update(rank_rule='Minority between-scenario Spearman uses average ranks of means rounded to 12 decimal places to remove summation-order noise. finish.py corrects raw bootstrap.npz in memory before all exports.',rank_entries_adjusted=changed)
    error=0.
    tests=[-1,0,23,24,4999,9999]
    for j in tests:
        for k,x in enumerate(data):
            y=x if j<0 else x[np.arange(240)[:,None],schedule[j]]
            actual=pt[k] if j<0 else b[j,k]
            expected=direct(y,9)
            error=max(error,float(abs(actual-expected).max()))
            np.testing.assert_allclose(actual,expected,rtol=0,atol=2e-12)
    meta.update(max_reference_error=error,original_checked=True,checked_schedule_indices=tests[1:],factors=G,
         missing='Undefined retention remains NA in M9.2. No replacement. Complete excludes partial minima. Existing uses original all-minima numerical means.',
         inference='Only the 18 matched F1 Pearson intervals are simultaneous. Remaining quantiles and all factorial associations are descriptive. No additional tests.',
         factor_scope='All available ARI pairs and matched eligible minority pairs. Levels use scenario means, within-cell deviations and pooled data. Spearman uses average ranks.')

    minor=outputs(pt,b,meta)
    el,tab=strata(rows,data[0],ari)
    print('validation',error,meta['matched_f1_family'],len(minor),len(el),len(tab))
    meta.update(factor_counts=[6,15],strata=len(el)-1,heterogeneity_rows=len(tab),eligibility=el[0])
    write('minority.csv',minor);write('eligibility.csv',el);write('factors.csv',tab)
    with (D/'validation.json').open('x') as h:json.dump(meta,h,indent=2)
    names=['analyze.py','finish.py','bootstrap.npz','minority.csv','eligibility.csv','factors.csv','validation.json']
    with (D/'SHA256SUMS').open('x',newline='\n') as h:
        for name in names:h.write(sha(D/name)+'  '+name+'\n')
    for s in (D/'SHA256SUMS').read_text().splitlines():assert sha(D/s[66:])==s[:64]
    print('Verified',len(names),sha(D/'SHA256SUMS'))
if __name__=='__main__':run_all()