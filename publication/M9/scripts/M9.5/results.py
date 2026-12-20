"""Run with the included sensitivity cache. Fixed masks are descriptive. Bootstrap recalibrates the pooled anchor only."""
from reconcile import *
def ranks(x,axis):
    # Stable midranks, missing observations excluded.
    a=np.moveaxis(x,axis,-1);shape=a.shape
    a=a.reshape(-1,shape[-1]);idx=a.argsort(axis=1,kind='stable')
    v=np.take_along_axis(a,idx,axis=1)
    first=np.maximum.accumulate(np.where(np.diff(v,axis=1,prepend=-np.inf)!=0,np.arange(shape[-1]),0),axis=1)
    last=np.minimum.accumulate(np.where(np.diff(v,axis=1,append=np.inf)!=0,np.arange(shape[-1]),shape[-1])[:,::-1],axis=1)[:,::-1]
    result=np.empty_like(a)
    np.put_along_axis(result,idx,(first+last)/2+1,axis=1)
    result[np.isnan(a)]=np.nan
    return np.moveaxis(result.reshape(shape),-1,axis)
def estimates(a,left):
    x=a.reshape(-1,10,a.shape[1])
    ok=np.isfinite(x[:,:,0]);assert ok.any(1).all()
    assert np.isfinite(x[ok]).all()
    mu=np.nanmean(x,1)
    co=lambda y:np.corrcoef(y.T)[:left,left:]
    p=np.stack([co(x[ok]),co(mu),co((x-mu[:,None,:])[ok])])
    w=ranks(x,1)-(ok.sum(1)[:,None,None]+1)/2
    s=np.stack([co(ranks(x[ok],0)),co(ranks(np.round(mu,12) if left==9 else mu,0)),co(w[ok])])
    assert np.isfinite(p).all() and np.isfinite(s).all()
    return int(ok.sum()),p,s
def assoc(rows,n,ari,x,mi):
    gold={(r['level'],'ari',r['algorithm'],r['embedding'],r['endpoint']):(float(r['estimate']),float(r['spearman'])) for r in read(R/'M9.3/associations.csv')}
    gold.update({(r['level'],r['metric'],r['algorithm'],r['embedding'],'retention'):(float(r['pearson']),float(r['spearman'])) for r in read(R/'M9.4/minority.csv') if r['sample']=='matched'})
    assert len(gold)==90
    errors=[];tab=[]
    comp=np.array([r['composition'] for r in rows])
    strata=[('all',n>0),('n100',n==100),('n1000',n==1000)]+[(s,comp==s) for s in 'CEO']
    for j in range(18):
        for sample,I in strata:
            assert (I.reshape(-1,10).min(1)==I.reshape(-1,10).max(1)).all()
            for h,scope in enumerate(['full','available','common_minima']):
                if h==0:
                    v=np.column_stack([ari[I],x[j,I]]);left=3
                    right=list(itertools.product(['local','global_rank'],E));metrics=['ari']
                else:
                    v=mi[j,h-1,I];left=9;right=[('retention',e) for e in E];metrics=F
                nn,p,s=estimates(v,left)
                for l,level in enumerate(L):
                    for u,(metric,a) in enumerate(itertools.product(metrics,A)):
                        for t,(endpoint,e) in enumerate(right):
                            if endpoint=='global_rank' and j%6!=2:continue
                            if j==2 and sample=='all' and h!=2:
                                target=gold[level,metric,a,e,endpoint]
                                errors.append(max(abs(p[l,u,t]-target[0]),abs(s[l,u,t]-target[1])))
                            tab.append(dict(reference=G[j//6],k='invariant' if endpoint=='global_rank' else K[j%6],sample=sample,
                                support=scope,level=level,metric=metric,algorithm=a,embedding=e,visual=endpoint,datasets=nn,
                                scenarios=len(v)//10,pearson=p[l,u,t],spearman=s[l,u,t]))
    assert len(errors)==90 and max(errors)<2e-10,max(errors)
    return tab,max(errors)
def ratio(a,b):return a/b if b else 'NA'
def counts(a,v):
    y=int(a.sum());z=int(v.sum());both=int((a&v).sum());union=y+z-both;N=len(a)
    assert 0<=both<=min(y,z) and union<=N
    return dict(N=N,numerical_low=y,visual_low=z,both=both,numerical_only=y-both,visual_only=z-both,neither=N-union,
            agreement=(N-union+both)/N,disagreement=(union-both)/N,visual_given_numerical=ratio(both,y),
            numerical_given_visual=ratio(both,z),jaccard=ratio(both,union))
def screens(n,ari,x,arch):
    tab=[];anchor=None
    for j in range(18):
        for qi,q in enumerate(Q):
            for scope,I,h in [('pooled',n>0,0),('n100',n==100,1),('n1000',n==1000,1),('by_n',n>0,1)]:
                groups=[n==100,n==1000] if scope=='by_n' else [I]
                low=np.zeros_like(ari,bool);vis=np.zeros_like(x[j],bool)
                for g in groups:
                    cut=np.quantile(ari[g],q/100,axis=0,method='linear')
                    low[g]=ari[g]<=cut
                    vis[g]=x[j,g]<=np.quantile(x[j,g],q/100,axis=0,method='linear')
                masks=np.column_stack([vis[I],arch[j,qi,h,I,:3]])
                assert np.array_equal(masks[:,:4].all(1),masks[:,4])
                if (j,q,scope)==(2,10,'pooled'):anchor=(low.copy(),masks.copy())
                for u,a in enumerate(A):
                    for mode,y in [('quantile',low[I,u]),('absolute',ari[I,u]<.10)]:
                        for k,endpoint in enumerate(V+flags[:3]):
                            if k in (2,3,6) and j%6!=2:continue
                            tab.append(dict(reference=G[j//6],k='invariant' if k in (2,3,6) else K[j%6],
                                visual_tail_pct=q,scope=scope,algorithm=a,numerical_rule=mode,
                                ari_cutoff=.10 if mode=='absolute' else ('see n100 and n1000' if scope=='by_n' else cut[u]),
                                visual=endpoint,**counts(y,masks[:,k])))
    pairs={}
    for r in tab:
        if r['scope']=='pooled':continue
        key=tuple(r[t] for t in ('reference','k','visual_tail_pct','algorithm','numerical_rule','visual'))
        pairs.setdefault(key,{})[r['scope']]=r
    for g in pairs.values():
        for k in ('N','both','neither','numerical_only','visual_only'):
            assert g['n100'][k]+g['n1000'][k]==g['by_n'][k]
    return tab,anchor
def uncertainty(ari,x,tab):
    # Paired resampling of the seven columns. All empirical cutoffs recalibrated per draw.
    sched=np.load(R/'M9.3/schedule.npy',mmap_mode='r')
    dat=np.column_stack([ari,x]).reshape(240,10,7)
    measures=['joint_rate','agreement','disagreement','visual_given_numerical','numerical_given_visual','jaccard']
    def calc(y):
        low=y<=np.quantile(y,.10,axis=1,method='linear')[:,None,:]
        a=low[:,:,:3];v=low[:,:,3:]
        masks=np.concatenate([v,v.all(2,keepdims=True),v[:,:,:2].all(2,keepdims=True),v[:,:,2:].all(2,keepdims=True)],2)
        both=a.transpose(0,2,1).astype(float)@masks.astype(float)
        yn=a.sum(1)[:,:,None];vn=masks.sum(1)[:,None,:];union=yn+vn-both
        diff=(union-both)/2400
        with np.errstate(divide='ignore',invalid='ignore'):
            return np.stack([both/2400,1-diff,diff,both/yn,both/vn,both/union],-1)
    original=calc(dat.reshape(1,2400,7))[0]
    boot=np.empty((10000,3,7,6))
    for j in range(0,10000,16):
        inds=sched[j:j+16]
        boot[j:j+len(inds)]=calc(dat[np.arange(240)[None,:,None],inds].reshape(len(inds),2400,7))
    out=[]
    for i,a in enumerate(A):
        for k,endpoint in enumerate(V+flags[:3]):
            t,=[r for r in tab if r['reference']=='gower' and r['k'] in ('15','invariant') and r['scope']=='pooled' and r['visual_tail_pct']==10 and r['algorithm']==a and r['visual']==endpoint and r['numerical_rule']=='quantile']
            for f,m in enumerate(measures):
                est=original[i,k,f];vv=boot[:,i,k,f];valid=np.isfinite(vv)
                target=t['both']/2400 if m=='joint_rate' else t[m]
                assert abs(target-est)<1e-12
                lo,hi=np.quantile(vv[valid],[.025,.975],method='linear') if valid.sum()>=9900 else (np.nan,np.nan)
                out.append(dict(algorithm=a,visual=endpoint,measure=m,estimate=est,valid=valid.sum(),undefined=(~valid).sum(),p025=lo,p975=hi))
    return out
def cases(rows,x,mi,ari,arch,anchor,z,meta):
    low,masks=anchor;out=[];summary=[]
    for s in (217,219,220):
        rr=range(10*(s-1),10*s)
        for i in rr:
            r=rows[i];selected=meta['m82_roles'].get(r['dataset_id'],'')
            d={k:r[k] for k in ('dataset_id','scenario_id','repetition','K','n','p','composition','BarOmega','PiLow','min_share')}
            d.update(m82_role=selected,eligible_points=int(z['counts'][i]),minimum_points=int(z['sizes'][i]),coverage=z['counts'][i]/z['sizes'][i],
                specifications_all_four=int(arch[:,1,0,i,0].sum()),visual_rank_reversal=int(arch[2,1,0,i,4]))
            for k,f in enumerate(V):d[f]=x[2,i,k]
            for k,f in enumerate(V+flags[:3]):d[f+'_low']=int(masks[i,k])
            for u,a in enumerate(A):
                d[a+'_ari']=ari[i,u];d[a+'_low']=int(low[i,u])
                d[a+'_vs_all_four']=['neither','visual_only','numerical_only','both'][2*int(low[i,u])+int(masks[i,4])]
                for k,f in enumerate(F):d[a+'_'+f]=mi[2,0,i,3*k+u]
            for k,e in enumerate(E):d[e+'_retention']=mi[2,0,i,9+k]
            out.append(d)
        for u,a in enumerate(A):
            for k,e in enumerate(E):
                I=list(rr)
                summary.append(dict(scenario=s,algorithm=a,embedding=e,mean_ari=ari[I,u].mean(),mean_f1=mi[2,0,I,u].mean(),
                    mean_precision=mi[2,0,I,3+u].mean(),mean_recall=mi[2,0,I,6+u].mean(),mean_local=x[2,I,k].mean(),
                    mean_global=x[2,I,2+k].mean(),mean_retention=mi[2,0,I,9+k].mean(),**counts(low[I,u],masks[I,4])))
    assert len(out)==30 and sum(bool(r['m82_role']) for r in out)==6 and sum(r['all_four_low'] for r in out)==24
    return out,summary
def run():
    rows,n,ari=base()
    with np.load(D/'inputs.npz',allow_pickle=False) as z:
        x,mi,arch=z['x'],z['mi'],z['flags'];meta=json.loads(str(z['metadata']))
        points=dict(counts=np.bincount(z['group'],weights=z['points'][2]),sizes=np.bincount(z['group'],weights=z['sizes']))
    ass,err=assoc(rows,n,ari,x,mi)
    tab,anchor=screens(n,ari,x,arch)
    unc=uncertainty(ari,x[2],tab)
    case,sm=cases(rows,x,mi,ari,arch,anchor,points,meta)
    meta.update(anchor_max_error=err,anchor_correlations_checked=90,bootstrap='Gower fixed 15 pooled 10% only. 10000 M9.3 paired draws, batch 16. Linear quantiles re-estimated per draw. Descriptive marginal percentiles, no tests. Withhold below 9900 valid.',
        rules='Inclusive empirical tails per algorithm and visual column. Absolute ARI strictly below .10. by_n combines n-specific masks. Global endpoints once per geometry. Relative k is 5 at n100, 50 at n1000. Fixed 5 duplicate at n100. No independent votes.',
        eligibility='Reference same-label neighbors required. Mean over eligible tied smallest clusters, common_minima intersects cluster IDs across all 18 settings. Missing values are NA. Ranks of minority scenario means use M9.4 rounding at 12 decimals.',
        interpretation='Descriptive only. Cases use pooled anchor cutoffs across 2400 datasets. Shared Gower geometry. M8 selection is outcome-informed. No refitting or use of M7 exploratory fits as extra datasets.',
        output_rows={},min_valid_bootstrap=int(min(r['valid'] for r in unc)))
    for f,items in [('associations',ass),('agreement',tab),('anchor_uncertainty',unc),('cases',case),('case_summary',sm)]:
        write(f+'.csv',items);meta['output_rows'][f]=len(items)
    print(meta['output_rows'],err,meta['min_valid_bootstrap'])
    with (D/'validation.json').open('x') as h:json.dump(meta,h,indent=2)
if __name__=='__main__':run()