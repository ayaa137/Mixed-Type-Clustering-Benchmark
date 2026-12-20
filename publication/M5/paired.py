from audit import *
import numpy as np
from itertools import combinations
a=pd.read_csv(R/'run_summary.csv',float_precision='round_trip')
def table(name):return pd.read_csv(R/(name+'.csv'))
keys=['dataset_id','scenario_id','repetition','feature_sha256','label_sha256','manifest_sha256','K','n','p','composition','BarOmega','PiLow','pilot','stream_index','achieved_BarOmega','count_ratio','probability_ratio','min_share']
w=a[keys].drop_duplicates().set_index('dataset_id',verify_integrity=True)
for m in M:
 b=a[a.method.eq(m)].set_index('dataset_id')
 w=w.join(b[['ari','runtime_seconds','status']].add_prefix(m+'_'),validate='1:1')
assert len(w)==2400 and not w.isna().any().any() and w.groupby('scenario_id').size().eq(10).all()
assert (w.BarOmega-w.achieved_BarOmega).abs().max()<=1e-6
w.to_csv(T/'paired.csv')
A=w[[m+'_ari' for m in M]].copy();A.columns=M
w['mean_over_methods']=A.mean(axis=1);w['all_below_010']=A.max(axis=1)<.1
focus=w[w.scenario_id.isin(['v2_s219','v2_s220'])]
focus.to_csv(T/'S219_S220.csv')
print(focus.groupby('scenario_id').all_below_010.sum(),(A.loc[focus.index]<.1).groupby(focus.scenario_id).sum())
print(w.groupby('PiLow').count_ratio.median(),w.min_share.min(),w.all_below_010.sum(),(A.min(axis=1)<.1).sum())
print(w.groupby(['p','BarOmega']).all_below_010.sum())
print(w[w.scenario_id.isin(['v2_s211','v2_s212','v2_s217','v2_s218','v2_s219','v2_s220','v2_s229','v2_s230'])].groupby('scenario_id').mean_over_methods.mean())
out=[]
for u,v in combinations(M[::-1],2):
 if v==M[1]:u,v=v,u
 delta=A[u]-A[v]
 for fac in ['overall','composition','K','PiLow','p','n','BarOmega','scenario_id']:
  for lev,g in delta.groupby(w[fac] if fac!='overall' else pd.Series('all',index=w.index)):
   cell=g.groupby(w.loc[g.index,'scenario_id'])
   se=np.sqrt((cell.var()/cell.size()).sum())/cell.ngroups
   out.append([u,v,fac,lev,len(g),cell.ngroups,g.mean(),se,g.mean()-1.96*se,g.mean()+1.96*se,g.median(),sum(g>0),sum(g==0),sum(g<0)])
res=pd.DataFrame(out,columns='first second factor level datasets cells delta se lo95 hi95 median wins ties losses'.split())
res.to_csv(T/'contrasts.csv',index=False)
print(res[res.factor.eq('overall')].to_string(index=False))
for f in ['method_summary','method_comparison','accuracy_runtime_tradeoff','robustness','scenario_summary','scenario_difficulty','factor_summary','method_by_factor_summary']:
 t=table(f)
 for r in t.itertuples():
  b=a if not hasattr(r,'method') else a[a.method==r.method]
  if hasattr(r,'scenario_id'):b=b[b.scenario_id==r.scenario_id]
  if hasattr(r,'factor'):
   z=b[r.factor];b=b[z==(r.level if z.dtype==object else float(r.level))]
  assert abs(b.ari.mean()-r.mean_ari)<1e-12,(f,r)
  if hasattr(r,'mean_runtime'):assert abs(b.runtime_seconds.mean()-r.mean_runtime)<1e-10
assert len(table('low_ari_cases'))==sum(a.ari<.1)
print('tables OK')
