from audit import *
import numpy as np
def tab(n):return pd.read_csv(R/(n+'.csv'),float_precision='round_trip')
w=pd.read_csv(T/'paired.csv',float_precision='round_trip').set_index('dataset_id')
a=w[[m+'_ari' for m in M]].copy();a.columns=M
def same(x,y):np.testing.assert_allclose(x,y,atol=1e-12,rtol=0)
for unit,b in [('dataset',a),('scenario',a.groupby(w.scenario_id).mean())]:
 z=tab(unit+'_method_winners').set_index(unit+'_id').loc[b.index]
 best=b.max(axis=1);win=b.eq(best,axis=0);nw=win.sum(axis=1)
 same(z.winning_ari,best);same(z.n_winners,nw);same(z.runner_up_ari,np.sort(b.values)[:,1])
 counts=tab('method_win_counts').query('unit==@unit').set_index('method')
 for m in M:
  assert counts.loc[m,'n_outright_wins']==(win[m]&(nw==1)).sum()
  assert counts.loc[m,'n_ties_for_first']==(win[m]&(nw>1)).sum()
p=tab('pairwise_ari_differences').set_index('dataset_id').loc[a.index]
for r in tab('pairwise_ari_difference_summary').itertuples():
 u,v=r.comparison.split('_minus_');d=a[u]-a[v]
 same(d,p[r.comparison]);same([d.mean(),d.median(),d.std(),100*(d==0).mean()],[r.mean_difference,r.median_difference,r.sd_difference,r.pct_exactly_tied])
for path in R.glob('interaction_*.csv'):
 t=tab(path.stem);g=list(t.columns[:3])
 same(t.mean_ari,tab('run_summary').groupby(g).ari.mean().loc[pd.MultiIndex.from_frame(t[g])])
print('Winner tables, contrasts and 15 interaction means verified')
