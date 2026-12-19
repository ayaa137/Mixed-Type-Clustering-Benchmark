from common import *
begin("figures")
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.colors import LinearSegmentedColormap
plt.rcParams.update({"font.family":"DejaVu Sans","font.size":10,"pdf.fonttype":42,"axes.spines.top":False,"axes.spines.right":False,"axes.spines.left":False,"axes.edgecolor":"#9AADB4","text.color":"#19354A","xtick.color":"#19354A","ytick.color":"#19354A"})
teal,orange,blue,grey="#006D77","#AD461E","#244E7B","#D8E1E9"
def export(fig,name,title,note):
 fig.suptitle(title,x=.02,y=.98,ha="left",weight="bold",fontsize=15)
 fig.text(.02,.015,note,fontsize=9)
 for ext in ["pdf","png"]:
  guard()
  with (out/(name+"."+ext)).open("xb") as f:fig.savefig(f,dpi=320,format=ext,bbox_inches="tight")
 plt.close(fig)
C=rows(out/"screens.csv");O=rows(out/"overlap.csv");U=rows(out/"datasets.csv")
fig,axes=plt.subplots(1,3,figsize=(11,4.5));fig.subplots_adjust(top=.74,bottom=.22,wspace=.25)
for ax,k,title in zip(axes,flags[:3],["All four","Joint local","Joint global"]):
 for shift,scope,col in [(-.18,"pooled",teal),(.18,"by_n",orange)]:
  v=[int(r[k]) for r in C if r["reference"]=="gower" and r["k"]=="15" and r["scope"]==scope]
  bars=ax.bar(np.arange(3)+shift,v,width=.34,color=col,label="Pooled" if shift<0 else "Within sample size")
  ax.bar_label(bars,padding=3,fontsize=9)
 ax.set_xticks(range(3),["5%","10%","20%"]);ax.set_ylim(0,430);ax.grid(axis="y",alpha=.17);ax.set_axisbelow(True)
 ax.set_title(title,loc="left",weight="bold")
axes[0].set_ylabel("Datasets flagged")
fig.legend(*axes[0].get_legend_handles_labels(),loc="upper right",bbox_to_anchor=(.98,.91),ncol=2,frameon=False)
export(fig,"threshold_effects","How the tail definition changes the screen","Gower at 15 neighbors. Bars count distinct datasets among 2,400. The three panels overlap.")
fig,axes=plt.subplots(2,1,figsize=(10,6));fig.subplots_adjust(top=.82,hspace=.61,bottom=.18,left=.21)
for ax,metric,title in zip(axes,["retained","added"],["Original 42 retained","Additional datasets flagged"]):
 mat=np.array([[int(next(t[metric] for t in O if t["scope"]=="pooled" and t["tail_pct"]=="10" and t["flag"]=="all_four" and t["reference"]==r and t["k"]==k)) for k in ks] for r in refs])
 color=teal if metric=="retained" else orange
 ax.imshow(mat,aspect="auto",cmap=LinearSegmentedColormap.from_list("scale",["#F3F6F9",color]),vmin=0,vmax=mat.max())
 ax.set_xticks(range(6),["5","10","15","20","30","Relative"])
 ax.set_yticks(range(3),["Gower","Ordered RMS","Unordered RMS"])
 ax.set_title(title,loc="left",weight="bold",pad=10)
 ax.tick_params(length=0)
 for (i,j),v in np.ndenumerate(mat):ax.text(j,i,str(v),ha="center",va="center",color="white" if v>.58*mat.max() else "#17334A",weight="bold")
export(fig,"membership_changes","Do alternative screens identify the same datasets?","Pooled 10% tails. Columns specify evaluation neighborhoods. Each panel uses a separate count scale.\nRelative means 5 neighbors at n = 100 and 50 at n = 1,000.")
sc=sorted([r for r in rows(out/"scenarios.csv") if r["scope"]=="pooled" and int(r["all_four"])],key=lambda r:(-int(r["all_four"]),r["scenario_id"]))
fig,ax=plt.subplots(figsize=(10.5,5.3));fig.subplots_adjust(left=.18,top=.81,bottom=.2,right=.88)
for i,r in enumerate(sc):
 for j,u in enumerate([t for t in U if t["scenario_id"]==r["scenario_id"]]):
  ax.scatter(j,i,s=300,marker="s",c=teal if int(u["all_four"]) else grey)
  if int(u["by_n_all_four"]):ax.scatter(j,i,s=38,facecolor="white",edgecolor="#172E40",linewidth=.9)
 ax.text(9.7,i,r["all_four"]+" / 10",va="center")
ax.set_ylim(len(sc)-.5,-.5);ax.set_xlim(-.5,10.6);ax.set_yticks(range(len(sc)),[r["scenario_id"][3:].upper() for r in sc])
ax.set_xticks(range(10),range(1,11));ax.set_xlabel("Repetition within scenario");ax.tick_params(length=0)
export(fig,"repetitions","Concentration of joint difficulty across repetitions","Teal squares mark the pooled all-four screen. Circles mark the sample-size-stratified screen.\nRows show all nine scenarios with a pooled all-four case. Counts on the right use pooled thresholds.")
fig,axes=plt.subplots(1,2,figsize=(11,5.6));fig.subplots_adjust(top=.78,bottom=.21,wspace=.28)
for ax,j,title in zip(axes,[0,2],["Local preservation","Global Spearman agreement"]):
 x,y=[np.array([float(r[k]) for r in U]) for k in scores[j:j+2]]
 t=next(r for r in rows(out/"thresholds.csv") if (r["scope"],r["tail_pct"],r["reference"],r["k"])==("pooled","10","gower","15"))
 lo=min(x.min(),y.min())-.025;hi=max(x.max(),y.max())+.025
 ax.plot([lo,hi],[lo,hi],ls="--",lw=1,color="#718090")
 for cat,clr,s in [("other","#ADBBC6",6),("domain",blue,12),("all",orange,17)]:
  mask=np.array([("all" if int(r["all_four"]) else "domain" if int(r["both_local" if not j else "both_global_rank"]) else "other")==cat for r in U])
  ax.scatter(x[mask],y[mask],s=s,alpha=.72,color=clr,edgecolors="none",rasterized=True)
 ax.axvline(float(t[scores[j]]),color=teal,lw=1);ax.axhline(float(t[scores[j+1]]),color=teal,lw=1)
 ax.set(xlabel="FAMD",ylabel="Gower-UMAP",xlim=(lo,hi),ylim=(lo,hi));ax.set_title(title,loc="left",weight="bold")
export(fig,"paired_fidelity","Absolute fidelity and relative method ranking","Orange marks all-four cases. Blue marks joint difficulty in the displayed domain alone. Gray marks other datasets.\nTeal lines show the method-specific 10% cutoffs. The dashed line denotes equal scores.")
time.sleep(.55);guard()
