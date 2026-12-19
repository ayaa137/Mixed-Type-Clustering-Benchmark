from sources import *
begin('figures')
import matplotlib as mpl
mpl.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.lines import Line2D
import numpy as np
mpl.rcParams.update({'pdf.fonttype':42,'font.size':10,'axes.edgecolor':'#8496a7','text.color':'#122f45','axes.labelcolor':'#234358','xtick.color':'#405667','ytick.color':'#405667'})
colors=['#0072B2','#D55E00','#009E73','#A54991','#D59A00','#50B9DF','#342F68','#7F8233']
dest=out/'figures';dest.mkdir()
limits=[]
for x,src in verify():
 guard()
 i=x['dataset_id'];y=[int(r['true_cluster']) for r in rows(src['labels'])]
 fig,axes=plt.subplots(1,2,figsize=(10,6))
 fig.subplots_adjust(left=.085,right=.977,top=.81,bottom=.18,wspace=.27)
 fig.suptitle(f"{i[3:].upper().replace('_',' · ')}     |     n = {len(y):,}     p = {x['p']}     K = {x['K']}",fontsize=15,weight='bold',y=.975)
 for ax,m,title in zip(axes,['famd','umap'],['FAMD','Gower–UMAP']):
  xy=np.array([[float(r[k]) for k in ('dim_1','dim_2')] for r in rows(src[m])])
  span=max(np.ptp(xy,axis=0))*.55
  cx,cy=(xy.min(axis=0)+xy.max(axis=0))/2
  ax.set(xlim=(cx-span,cx+span),ylim=(cy-span,cy+span),aspect='equal',xlabel='Dimension 1',ylabel='Dimension 2')
  ax.grid(color='#e2e8ee',lw=.55);ax.set_axisbelow(True)
  ax.scatter(*xy.T,c=[colors[t-1] for t in y],s=13 if len(y)>100 else 28,alpha=.78,edgecolors='white',linewidths=.22)
  ax.set_title(f"{title}     P₁₅ = {float(x[m+'_local']):.3f}     ρ = {float(x[m+'_global_rank']):.3f}",fontsize=11,pad=10)
  assert np.array_equal(ax.collections[0].get_offsets(),xy) and ax.get_aspect()==1
  limits.append(dict(dataset=i,method=m,n=len(y),cx=cx,cy=cy,half_span=span))
 fig.legend(handles=[Line2D([],[],marker='o',ls='',color=colors[j-1],label=f'C{j}') for j in sorted(set(y))],loc='lower center',ncol=8,frameon=False,handletextpad=.2,columnspacing=1.1,bbox_to_anchor=(.5,.008))
 for ext in ['pdf','png']:
  guard()
  with (dest/(i+'.'+ext)).open('xb') as f:fig.savefig(f,format=ext,dpi=320)
 plt.close(fig)
write('axes.csv',limits)
