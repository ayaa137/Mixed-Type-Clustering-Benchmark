"""Recreate the publication figures from released aggregate tables in a fresh output directory."""
import os,sys,tempfile
for v in ('OPENBLAS_NUM_THREADS','MKL_NUM_THREADS','OMP_NUM_THREADS','BLIS_NUM_THREADS'):os.environ[v]='1'
from select_design import read
from pathlib import Path
D=Path(__file__).resolve().parents[1]
out=Path(sys.argv[1]).resolve()
if out.is_relative_to(D.parents[1]):raise SystemExit('Choose a new directory outside the repository')
out.mkdir(exist_ok=False)
cache=tempfile.TemporaryDirectory(dir=out);os.environ['MPLCONFIGDIR']=cache.name
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
import numpy as np
from PIL import Image
plt.rcParams.update({'font.family':'DejaVu Sans','font.size':9,'axes.spines.top':False,'axes.spines.right':False,'axes.spines.left':False,'axes.spines.bottom':False,'axes.axisbelow':True,'text.color':'#193647','xtick.color':'#36525f','ytick.color':'#193647','pdf.fonttype':42})
M=['huang','gower_kproto'];labels=['Huang','Gower k-prototypes'];colors=['#00726d','#aa451c'];markers=['o','D']
pairs=read(D/'results/paired_summary.csv');factors=read(D/'results/factors.csv')
def save(fig,name):
    for fmt in ['pdf','png']:
        f=out/(name+'.'+fmt)
        fig.savefig(f,format=fmt,dpi=300,metadata={'Creator':'M10 balanced stability'} if fmt=='pdf' else {})
        if fmt=='png':
            with Image.open(f) as im:im.verify()
    plt.close(fig)
def legend(fig,x,y):
    h=[Line2D([0],[0],label=l,color=c,marker=m,ls='none',ms=6) for l,c,m in zip(labels,colors,markers)]
    fig.legend(handles=h,loc='center left',bbox_to_anchor=(x,y),frameon=False,ncol=2,columnspacing=1.4,handletextpad=.3)
def headings(fig,title,sub):
    fig.text(.035,.937,title,fontsize=16,weight='bold')
    fig.text(.035,.89,sub,fontsize=9.6)
from matplotlib.patches import Patch
fig,ax=plt.subplots(figsize=(9.4,8.0))
fig.subplots_adjust(left=.245,right=.852,top=.788,bottom=.092)
headings(fig,'Which method was more stable on the same dataset?',
         'Each dataset contributes one comparison of the two mean pairwise ARIs per row.')
cols=[colors[0],'#dce4e8',colors[1]]
fig.legend(handles=[Patch(facecolor=c,label=l) for c,l in zip(cols,['Huang higher','Tied','Gower k-prototypes higher'])],
           frameon=False,loc='center left',bbox_to_anchor=(.025,.843),ncol=3)
titles={'overall':'All selected datasets','K':'K','n':'Sample size','p':'Features','composition':'Composition','BarOmega':'Target overlap'}
ys=[];names=[];prev=None;y=0
for r in pairs:
    f=r['factor']
    if prev is not None and f!=prev:
        ax.axhline(y-.22,color='#d9e3e7',lw=.8)
        y+=.56
    prev=f
    ys.append(y);names.append(titles[f] if f=='overall' else titles[f]+'   '+r['level'])
    n=int(r['datasets'])
    counts=[int(r[k]) for k in ('huang_higher','equal','gower_higher')]
    if sum(counts)!=n:raise ValueError('Unpaired group')
    start=0
    for j,value in enumerate(counts):
        if not value:continue
        fraction=value/n
        ax.barh(y,fraction,left=start,height=.69,color=cols[j],edgecolor='white',linewidth=.65)
        ax.text(start+fraction/2,y,str(value),ha='center',va='center',weight='bold',fontsize=9,
                color='#193647' if j==1 else 'white')
        start+=fraction
    ax.text(1.025,y,f'n = {n}',va='center',fontsize=9,color='#36525f')
    y+=1
ax.set(ylim=(ys[-1]+.65,-.65),xlim=(0,1))
ax.set_xticks([0,.25,.5,.75,1],['0%','25%','50%','75%','100%'])
ax.set_yticks(ys,names);ax.tick_params(length=0,pad=7)
ax.grid(axis='x',color='#d9e3e7',lw=.65)
fig.text(.035,.025,'Bar widths show shares. Numbers inside bars count datasets. Factor groups overlap across rows.',fontsize=9)
save(fig,'01_paired_comparisons')
left=0
fig,axes=plt.subplots(1,2,figsize=(10.7,8.1))
fig.subplots_adjust(left=.265,right=.97,top=.775,bottom=.11,wspace=.14)
headings(fig,'Stability by experimental setting','Each row summarizes the selected balanced datasets at one factor level. The same datasets contribute to several rows.')
legend(fig,.025,.842)
ys=[];names=[];y=0
for f,title in [('K','K'),('n','Sample size'),('p','Features'),('composition','Composition'),('BarOmega','Target overlap')]:
    group=[r for r in factors if r['factor']==f and r['method']==M[0]]
    for t in group:
        v=t['level'];ys.append(y);names.append(f"{title}   {v}     ({t['datasets']})")
        for j,m in enumerate(M):
            row,=[r for r in factors if r['factor']==f and r['level']==v and r['method']==m]
            y0=y+(j-.5)*.33
            for ax,key in zip(axes,['dataset_mean','identical_fraction']):
                point=float(row[key]);ax.plot(point,y0,marker=markers[j],color=colors[j],ms=5.4,mec='white',mew=.4)
                if key=='dataset_mean':ax.plot([float(row['dataset_min']),float(row['dataset_max'])],[y0,y0],lw=1.1,color=colors[j],alpha=.6,zorder=1)
        y+=1
    y+=.58
for j,ax in enumerate(axes):
    ax.set(ylim=(ys[-1]+.65,-.65),xlim=((min(0,left)-.035) if not j else -.035,1.035),xticks=np.arange(0,1.01,.2))
    ax.set_title(['Dataset mean ARI and observed range','Fraction of identical pairs'][j],weight='bold',fontsize=10,pad=10)
    ax.set_yticks(ys,names if not j else []);ax.tick_params(length=0,pad=6)
    ax.grid(axis='x',color='#d9e3e7',lw=.7)
    for a,b in zip(ys,ys[1:]):
        if b-a>1.3:ax.axhline((a+b)/2,lw=.7,color='#c5d5dc')
fig.text(.035,.04,'Parentheses show dataset counts. Lines span the minimum and maximum dataset means. Comparisons are descriptive.',fontsize=9)
save(fig,'02_factors')
cache.cleanup()