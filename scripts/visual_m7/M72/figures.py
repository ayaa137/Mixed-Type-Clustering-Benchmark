import analysis as a
a.start("figures")
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.ticker import MaxNLocator
from matplotlib.backends.backend_pdf import PdfPages
import textwrap
out=a.out
rows=list(a.read(out/"intervals.csv"))
T={r["target"]:r for r in rows}
assert len(T)==173
plt.rcParams.update({"font.family":"DejaVu Sans","font.size":10,"pdf.fonttype":42,"axes.spines.top":False,"axes.spines.right":False,"axes.spines.left":False,"axes.edgecolor":"#9AADB4","axes.labelcolor":"#18334A","text.color":"#18334A","xtick.color":"#18334A","ytick.color":"#18334A"})
colors=["#006D77","#A34117","#51459B"]
def vals(k):return [float(T[k][i]) for i in ("estimate","lower","upper")]
def panel(ax,keys,labels,title,c):
 for y,k in enumerate(keys):
  m,l,u=vals(k)
  ax.errorbar(m,y,xerr=[[m-l],[u-m]],fmt="o",ms=5,capsize=4,lw=1.6,color=c)
 ax.set_yticks(range(len(labels)),labels);ax.invert_yaxis()
 ax.axvline(0,color="#697981",ls="--",lw=.8);ax.tick_params(axis="y",length=0,pad=7)
 ax.grid(axis="x",alpha=.22);ax.set_axisbelow(True);ax.xaxis.set_major_locator(MaxNLocator(5))
 ax.set_title(title,loc="left",weight="bold",pad=16,fontsize=12)
 ax.margins(y=.16,x=.10)
def export(fig,name,title,foot):
 fig.suptitle(title,x=.035,y=.97,ha="left",fontsize=16,weight="bold")
 fig.text(.035,.035,foot,fontsize=9)
 for ext in ["pdf","png"]:
  a.sample()
  with (out/(name+"."+ext)).open("xb") as f:fig.savefig(f,format=ext,dpi=320,facecolor="white")
 plt.close(fig)
refs=["gower","rms","unordered"]
labels=["Gower","Ordered RMS","Unordered RMS"]
fig,axes=plt.subplots(2,2,figsize=(11,6.6),layout=None)
fig.subplots_adjust(left=.16,right=.97,top=.81,bottom=.15,wspace=.55,hspace=.74)
for i,(metric,title) in enumerate(zip(["k15/preservation","all_k/global","k15/trust","k15/continuity"],["Local preservation","Global rank agreement","Trustworthiness","Continuity"])):
 panel(axes.flat[i],[r+"/"+metric for r in refs],labels,title,colors[i%2])
export(fig,"geometry","Paired fidelity differences across reference geometries","Gower-UMAP minus FAMD. Local measures use k = 15. The two Gower primary intervals are simultaneous. Other intervals are pointwise (95%).")
fig,axes=plt.subplots(1,2,figsize=(11,6.4))
fig.subplots_adjust(left=.27,right=.97,top=.82,bottom=.17,wspace=.18)
names=["n*p","omega0.1*K","native*K","omega0.1*native","rms-gower*O-C","rms-gower*E-C","unordered-gower*O-C","unordered-gower*E-C","relative-k15*n"]
labels=["Sample size × dimension","Overlap × cluster count","Imbalance × cluster count","Overlap × imbalance","Ordered RMS × ordinal","Ordered RMS × mixed","Unordered RMS × ordinal","Unordered RMS × mixed","Relative neighborhood × size"]
for i,m in enumerate(["preservation","global"]):
 panel(axes[i],[m+"/"+s for s in names[:9-i]],labels if not i else [""]*8,["Local preservation","Global rank agreement"][i],colors[i])
 axes[i].set_ylim(8.7,-.7)
export(fig,"interactions","Factorial interactions in the paired method difference","Simultaneous 95% intervals across 41 contrasts. Reference and composition baselines are Gower and nominal.\nOverlap compares 0.10 with 0.01. Global agreement has no neighborhood parameter.")
fig,ax=plt.subplots(figsize=(9,5.3));fig.subplots_adjust(left=.13,right=.96,top=.82,bottom=.21)
for j,r in enumerate(refs):
 for x,k in enumerate(["k5","k10","k15","k20","k30","relative_5pct"]):
  m,l,u=vals(r+"/"+k+"/preservation")
  ax.errorbar(x+.19*(j-1),m,yerr=[[m-l],[u-m]],color=colors[j],fmt=["o","s","^"][j],capsize=3,label=["Gower","Ordered RMS","Unordered RMS"][j] if x==0 else None)
ax.set_xticks(range(6),["5","10","15","20","30","5% relative"])
ax.axvline(4.5,color="#9AADB4",ls="--");ax.grid(axis="y",alpha=.25);ax.set_ylim(0,.29)
ax.legend(ncol=3,loc="lower center",frameon=False);ax.set_ylabel("Preservation difference")
export(fig,"neighborhood","Local preservation across evaluation neighborhoods","Gower-UMAP minus FAMD with 95% intervals. Relative neighborhoods use 5 or 50 neighbors according to sample size.\nThe Gower interval at k = 15 belongs to the primary family. Other intervals are pointwise.")
a.finish()
