from diagnostics import *
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

a=pd.read_csv(D/'clusters.csv')
b=pd.read_csv(D/'covariance.csv')
p=pd.read_csv(T/'paired.csv')
focus=pd.read_csv(T/'S219_S220.csv')
contrasts=pd.read_csv(T/'contrasts.csv')
inter={f.stem:pd.read_csv(f) for f in R.glob('interaction_*.csv')}
assert len(contrasts)==771 and len(inter)==15 and len(focus)==20
assert set(focus.dataset_id)==set(p[p.scenario_id.isin(['v2_s219','v2_s220'])].dataset_id)
keys=['dataset_id','method']
metrics=['precision','recall','f1']
assert a[metrics].ge(0).all().all() and a[metrics].le(1).all().all()
assert not a.duplicated(keys+['true_cluster']).any()
s=a[a.smallest==1].groupby(keys).agg(min_count=('size','min'),minima=('size','size'),
    **{m:(m,'mean') for m in metrics}).reset_index()
s=s.merge(p[['dataset_id','scenario_id','K','PiLow','BarOmega','n','min_share']],validate='many_to_one')
assert len(s)==7200 and np.allclose(s.min_count/s.n,s.min_share)
s['tied']=s.minima>1
s['all_equal']=s.minima==s.K
save(s,'smallest')
def summarize(cols,df=s):
    return df.groupby(cols+['method']).agg(datasets=('minima','size'),tied=('tied','sum'),
        all_equal=('all_equal','sum'),mean_min_share=('min_share','mean'),
        **{m:(m,'mean') for m in metrics},sd_f1=('f1','std')).reset_index()
summary=pd.concat([summarize(['PiLow']+c) for c in [[],['K'],['BarOmega'],['K','BarOmega']]],ignore_index=True)
save(summary,'recovery')
f=s.merge(focus.melt(id_vars='dataset_id',value_vars=[m+'_ari' for m in M],value_name='ari').assign(
    method=lambda t:t.variable.str[:-4]).drop(columns='variable'),validate='one_to_one')
assert len(f)==60
save(f,'S219_S220_recovery')
g=summarize(['scenario_id'],f)
print(summary.iloc[:18].round(4).to_string(index=False),g.round(4).to_string(index=False),sep='\n')
print(f.groupby(['scenario_id','method']).f1.agg(['min','max']))
print('corr',b.mean_abs_rho.mean(),b.max_abs_rho.min(),b.max_abs_rho.median(),b.abs_rho_ge_0_5.sum()/b.pairs.sum())
print('ARI',inter['interaction_K_PiLow'].query("method=='gower_kproto'").mean_ari.tolist(),contrasts.iloc[0].delta)
fig,axes=plt.subplots(2,3,figsize=(9,5),sharex=True,sharey=True)
for axrow,k in zip(axes,[3,8]):
    for ax,m,title in zip(axrow,M,['Huang','Gower k-prototypes','Gower PAM']):
        for pi,color,marker,label in [(1,'#006B78','o','Balanced'),(.05,'#B44C17','s','Native imbalance')]:
            t=summary.query('K==@k and method==@m and PiLow==@pi').dropna(subset=['BarOmega']).sort_values('BarOmega')
            assert len(t)==5 and (t.datasets==120).all()
            ax.plot(t.BarOmega,t.f1,color=color,marker=marker,label=label,lw=2,ms=5)
        ax.set(ylim=(0,1),xticks=t.BarOmega,xticklabels=['.01','.03','.05','.075','.10'])
        ax.grid(axis='y',alpha=.25)
        ax.spines[['right','top']].set_visible(False)
        if k==3:ax.set_title(title,fontsize=11)
    axrow[0].set_ylabel(f'K = {k}    Mean F1')
fig.suptitle('Recovery of the smallest generating clusters',fontweight='bold',y=.99)
fig.legend(*axes[0,0].get_legend_handles_labels(),loc='upper center',bbox_to_anchor=(.5,.945),ncol=2,frameon=False)
fig.supxlabel('Target latent overlap (BarOmega)',fontsize=10,y=.025)
fig.tight_layout(rect=(0,.06,1,.87))
fig.savefig(D/'recovery.png',dpi=180)
