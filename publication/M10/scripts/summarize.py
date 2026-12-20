"""Descriptive summaries. The dataset, not the pair, is the comparison unit."""
from select_design import D,read,write
from collections import defaultdict
from statistics import mean,median,stdev
from itertools import combinations
M=['huang','gower_kproto']
factors=['K','n','p','composition','BarOmega']
def stats(x,prefix=''):
    return {prefix+k:v for k,v in zip(('mean','median','sd','min','max','range'),(mean(x),median(x),stdev(x),min(x),max(x),max(x)-min(x)))}
def summaries():
    sel=read(D/'selection.csv');pairs=defaultdict(list);pam=defaultdict(list)
    for r in read(D/'pairwise.csv'):pairs[r['dataset_id'],r['method']].append(r)
    for r in read(D/'pam_agreement.csv'):pam[r['dataset_id'],r['method']].append(float(r['ari_vs_pam']))
    allrows=[];diff=[]
    for s in sel:
        i=s['dataset_id'];d={}
        for m in M:
            t=pairs[i,m];x=[float(r['ari']) for r in t];eq=sum(r['identical']=='TRUE' for r in t)
            if len(x)!=10 or len(pam[i,m])!=5:raise ValueError((i,m))
            d[m]=dict(**s,method=m,comparisons=10,**stats(x),identical_pairs=eq,identical_fraction=eq/10,
                       all_five_identical=int(eq==10),mean_agreement_with_pam=mean(pam[i,m]))
            allrows.append(d[m])
        diff.append(dict(**s,huang=d[M[0]]['mean'],gower_kproto=d[M[1]]['mean'],
             gower_minus_huang=d[M[1]]['mean']-d[M[0]]['mean']))
    methods=[];groups=[];paired=[]
    for f in ['overall']+factors:
        levels=['all'] if f=='overall' else sorted(set(r[f] for r in sel),key=str if f=='composition' else float)
        for level in levels:
            subs=[r for r in diff if f=='overall' or r[f]==level]
            delta=[r['gower_minus_huang'] for r in subs]
            paired.append(dict(factor=f,level=level,datasets=len(delta),**stats(delta),gower_higher=sum(x>1e-12 for x in delta),
                equal=sum(abs(x)<=1e-12 for x in delta),huang_higher=sum(x< -1e-12 for x in delta)))
            for m in M:
                t=[r for r in allrows if r['method']==m and (f=='overall' or r[f]==level)]
                vals=[r['mean'] for r in t]
                allpairs=[float(q['ari']) for r in t for q in pairs[r['dataset_id'],m]]
                count=sum(r['identical_pairs'] for r in t)
                rec=dict(factor=f,level=level,method=m,datasets=len(t),**stats(vals,'dataset_'),comparisons=len(allpairs),
                    **stats(allpairs,'pair_'),identical_pairs=count,identical_fraction=count/len(allpairs),
                    all_five_identical=sum(r['all_five_identical'] for r in t),mean_agreement_with_pam=mean(r['mean_agreement_with_pam'] for r in t))
                (methods if f=='overall' else groups).append(rec)
    return {'datasets.csv':allrows,'methods.csv':methods,'factors.csv':groups,'paired_datasets.csv':diff,'paired_summary.csv':paired}
if __name__=='__main__':
    for name,tab in summaries().items():write(name,tab)
    for r in read(D/'methods.csv'):print(r)
    print(read(D/'paired_summary.csv')[0])