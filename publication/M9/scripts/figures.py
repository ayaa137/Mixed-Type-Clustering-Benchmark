"""Build the two aggregate joint figures and the cross-method reference table from aggregate CSVs."""
import os
for t in ('OPENBLAS_NUM_THREADS','MKL_NUM_THREADS','OMP_NUM_THREADS','BLIS_NUM_THREADS'):os.environ[t]='1'
import sys,csv,tempfile
from pathlib import Path
import numpy as np
B=Path(__file__).resolve().parents[1]
out=Path(sys.argv[1]).resolve()
if out.is_relative_to(B.parents[1]):raise SystemExit('Choose a new directory outside the repository')
out.mkdir(exist_ok=False)
cache=tempfile.TemporaryDirectory(dir=out)
os.environ['MPLCONFIGDIR']=cache.name
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.colors import ListedColormap
plt.rcParams.update({'font.family':'DejaVu Sans','font.size':9,'axes.spines.top':False,'axes.spines.right':False,'axes.spines.left':False,'axes.spines.bottom':False,'axes.titleweight':'bold','axes.labelcolor':'#253746','text.color':'#152f41','xtick.color':'#294659','ytick.color':'#294659','pdf.fonttype':42,'axes.axisbelow':True})
source=Path(sys.argv[2]) if len(sys.argv)>2 else B/'results'
def read(f):
    with (source/f).open(newline='',encoding='utf-8-sig') as h:return list(csv.DictReader(h))
def save(fig,name):
    for fmt in ['pdf','png']:
        fig.savefig(out/(name+'.'+fmt),dpi=300,facecolor='white',metadata={'Creator':'M9 joint analysis'} if fmt=='pdf' else {})
    plt.close(fig)
A=['huang','gower_kproto','gower_pam'];names=['Huang','Gower k-prototypes','Gower PAM']
E=['famd','umap'];L=['pooled','between','within']
c=['#00726e','#bc4b20'];ink='#173549'
p=read('M9.3/associations.csv');m=read('M9.4/minority.csv')
allrows=[]
for r in p+[t for t in m if t['scope']=='primary']:
    allrows.append(dict(outcome=r.get('endpoint','minority_retention'),algorithm=r['algorithm'],embedding=r['embedding'],
        level=r['level'],datasets=r['datasets'],scenarios=r['scenarios'],numeric=r.get('metric','ari'),
        pearson=r.get('estimate',r.get('pearson')),sim95_low=r['sim95_low'],sim95_high=r['sim95_high'],
        marginal_low=r.get('marginal95_low',r.get('pearson_p025')),marginal_high=r.get('marginal95_high',r.get('pearson_p975')),
        spearman=r['spearman'],family_size=36 if 'endpoint' in r else 18))
with (out/'primary_joint.csv').open('x',newline='') as h:
    writer=csv.DictWriter(h,fieldnames=allrows[0],lineterminator='\n');writer.writeheader();writer.writerows(allrows)
lookup={(t['outcome'],t['level'],t['algorithm'],t['embedding']):t for t in allrows}
assert len(lookup)==54
fig,axes=plt.subplots(3,3,figsize=(10.2,7.3),sharex=True)
fig.subplots_adjust(left=.19,right=.98,top=.81,bottom=.115,hspace=.44,wspace=.10)
fig.text(.03,.942,'Clustering recovery and visual fidelity',weight='bold',size=17)
fig.text(.03,.897,'Pearson correlations with simultaneous 95% intervals',size=10)
for j,e in enumerate(['FAMD','UMAP']):
    fig.text(.745+.115*j,.899,('●  ' if j==0 else '◆  ')+e,color=c[j],weight='bold',size=10)
for row,metric in enumerate(['local','global_rank','minority_retention']):
    for col,level in enumerate(L):
        ax=axes[row,col];ax.set(xlim=(-.035,.85),ylim=(2.5,-.5),xticks=[0,.2,.4,.6,.8],yticks=[0,1,2])
        ax.grid(axis='x',color='#d3dee3',lw=.65);ax.axvline(0,color='#68818c',lw=.8)
        ax.tick_params(length=0,pad=4)
        ax.set_yticklabels(names if not col else [])
        if not row:ax.set_title(['Pooled','Between scenarios','Within scenarios'][col],pad=13,fontsize=11)
        if not col:ax.text(-.625,1.035,['A    ARI and local preservation','B    ARI and global fidelity','C    Minority F1 and retention'][row],transform=ax.transAxes,weight='bold',fontsize=9.5)
        for i,a in enumerate(A):
            for j,e in enumerate(E):
                t=lookup[metric,level,a,e];y=i+.14*(2*j-1)
                ax.plot([float(t['sim95_low']),float(t['sim95_high'])],[y,y],color=c[j],lw=1.6)
                ax.plot(float(t['pearson']),y,marker=['o','D'][j],color=c[j],ms=5,mec='white',mew=.45)
fig.text(.19,.035,'Gower reference, 15 neighbors   •   2,400 datasets for ARI, 2,393 for minority F1   •   240 scenarios',fontsize=9)
save(fig,'01_associations')
ag=read('M9.5/agreement.csv')
tab={(t['reference'],t['k'],t['algorithm'],t['visual_tail_pct'],t['scope']):t for t in ag if t['visual']=='all_four' and t['numerical_rule']=='quantile'}
summary=[]
for key,t in tab.items():
    if t['scope'] in ['pooled','by_n'] and (t['visual_tail_pct']=='10' or key[:2]==('gower','15')):summary.append(t)
with (out/'difficulty_joint.csv').open('x',newline='') as h:
    writer=csv.DictWriter(h,fieldnames=summary[0],lineterminator='\n');writer.writeheader();writer.writerows(summary)
fig,axes=plt.subplots(2,3,figsize=(10.3,5.9),gridspec_kw={'height_ratios':[1.1,1]})
fig.subplots_adjust(left=.176,right=.975,top=.78,bottom=.14,hspace=.72,wspace=.14)
fig.text(.025,.928,'When low ARI and low visual fidelity coincide',weight='bold',size=16)
fig.text(.025,.878,'Jaccard overlap of algorithm-specific low ARI with low scores on all four visual measures',size=10)
ks=['5','10','15','20','30','relative']
for j,g in enumerate(['gower','rms','unordered']):
    ax=axes[0,j]
    v=np.array([[float(tab[g,k,a,'10','pooled']['jaccard']) for k in ks] for a in A])
    ax.imshow(v,aspect='auto',cmap='Blues',vmin=0,vmax=.25)
    for (i,k),value in np.ndenumerate(v):ax.text(k,i,f'{value:.2f}',ha='center',va='center',fontsize=8,color='white' if value>.14 else ink)
    ax.set_xticks(range(6),ks[:-1]+['Rel.']);ax.set_yticks(range(3),names if not j else [])
    ax.set_title(['Gower','Ordered RMS','Unordered RMS'][j],fontsize=10,pad=8)
    ax.tick_params(length=0)
    ax=axes[1,j];ax.set_title(names[j],pad=7,fontsize=10)
    for b,scope in enumerate(['pooled','by_n']):
        y=[float(tab['gower','15',A[j],q,scope]['jaccard']) for q in ['5','10','20']]
        ax.plot([5,10,20],y,'-o' if not b else '--D',lw=1.6,color=c[b],ms=4.7)
    ax.set(xticks=[5,10,20],xticklabels=['5%','10%','20%'],ylim=(-.012,.47),yticks=[0,.1,.2,.3,.4])
    if j:ax.set_yticklabels([])
    else:ax.set_ylabel('Jaccard index')
    ax.tick_params(length=0);ax.grid(axis='y',color='#d3dee3',lw=.6)
fig.text(.024,.805,'A   Pooled 10%',weight='bold')
fig.text(.024,.43,'B   Gower, k = 15',weight='bold')
fig.text(.174,.038,'Tail calibration',weight='bold');fig.text(.32,.038,'●  Pooled',color=c[0]);fig.text(.43,.038,'◆  Within sample size',color=c[1])
fig.text(.663,.038,'Rel. = 5 or 50 neighbors by sample size',fontsize=8)
save(fig,'02_difficulty')
cache.cleanup()
