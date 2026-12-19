"""Plot the phase-one tables. Output is a new directory."""
import os
for v in ("OMP_NUM_THREADS","OPENBLAS_NUM_THREADS","MKL_NUM_THREADS","NUMEXPR_NUM_THREADS"):
    os.environ[v]="1"
import sys, tempfile
from pathlib import Path
import psutil
import numpy as np
import pandas as pd
src,out=map(Path,sys.argv[1:])
out.mkdir()
cache=tempfile.TemporaryDirectory()
os.environ["MPLCONFIGDIR"]=cache.name
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
from matplotlib.lines import Line2D
ink="#182E42"; slate="#475F70"; blue="#156895"; gold="#BA480F"; teal="#187F72"
plt.rcParams.update({"font.size":10,"axes.spines.top":False,"axes.spines.right":False,
 "axes.edgecolor":"#9AADB4","text.color":ink,"axes.labelcolor":ink,"xtick.color":slate,
 "ytick.color":slate,"axes.titleweight":"bold","axes.titlecolor":ink,"pdf.fonttype":42,
 "axes.axisbelow":True,"lines.linewidth":2.1,"axes.titlepad":10})
d=pd.read_csv(src/"paired.csv")
s=pd.read_csv(src/"scenario_means.csv")
a=pd.read_csv(src/"scenario_stats.csv")
methods=["famd","umap"]
colors=[blue,gold]
names=["FAMD","Gower-UMAP"]
keys=["local","global_rank"]
titles=["Local fidelity","Global fidelity"]
units=["Top-15 neighbors retained (fraction)","Spearman rank correlation"]
tick=[.01,.03,.05,.075,.10]
styles=["o","s"]
def page(num,title,sub,rows=1,cols=2):
    if psutil.virtual_memory().available<350*2**20:raise RuntimeError("Low RAM")
    fig,ax=plt.subplots(rows,cols,figsize=(11,6.6 if rows==1 else 8.3),squeeze=False)
    fig.subplots_adjust(left=.085,right=.97,top=.75 if rows==1 else .74,bottom=.18 if rows==1 else .14,
                        wspace=.28,hspace=.53)
    fig.text(.055,.939,"MIXED-TYPE CLUSTERING    /    FIDELITY STUDY",size=9,color=teal,weight="bold")
    fig.text(.944,.939,f"{num:02d}",ha="right",weight="bold",color=teal)
    fig.text(.055,.867,title,size=19,weight="bold")
    fig.text(.055,.82,sub,size=10,color=slate)
    for x in ax.flat:x.grid(axis="y",color="#DFE8EC",lw=.75)
    return fig,ax
def save(fig,file,note,legend=True):
    if legend:
        fig.legend([Line2D([],[],color=c,marker=m) for c,m in zip(colors,styles)],names,
                   loc="lower right",bbox_to_anchor=(.976,.021),ncol=2,frameon=False)
    fig.text(.055,.045,note,size=9,color=slate)
    pdf.savefig(fig)
    fig.savefig(out/(file+".png"),dpi=300)
    plt.close(fig)
def lines(x,df,k):
    for m,c,mk in zip(methods,colors,styles):
        g=df.groupby("BarOmega")[m+"_"+k].mean()
        x.plot(g.index,g,color=c,marker=mk,ms=5)
    x.set_xticks(tick,[".01",".03",".05",".075",".10"])
    x.set_xlabel("Requested continuous overlap")
with PdfPages(out/"visual_fidelity.pdf",metadata={"Title":"Visual fidelity across 240 scenarios"}) as pdf:
    fig,ax=page(1,"Fidelity distributions across the full benchmark","Each curve includes 2,400 datasets. The vertical axis gives the fraction at or below each score.")
    for j,k in enumerate(keys):
        x=ax[0,j]
        for m,c in zip(methods,colors):
            y=np.sort(d[m+"_"+k])
            x.step(y,np.arange(1,2401)/2400,where="post",color=c)
            x.scatter([np.median(y)],[.5],color=c,zorder=3)
        x.set(xlim=(0,1),ylim=(0,1.02),xlabel=units[j],ylabel="Cumulative fraction")
        x.set_title(titles[j],loc="left")
    save(fig,"01_distribution","Dots mark medians. Gower is the reference geometry for both scores.")
    fig,ax=page(2,"Within-dataset differences favor different methods","Positive differences favor Gower-UMAP. Each bin counts datasets, with the two methods paired within each dataset.")
    for j,k in enumerate(keys):
        x=ax[0,j]; vals=d["delta_"+k]
        x.hist(vals,bins=np.linspace(-.65,.65,53),color=teal,edgecolor="white",linewidth=.4)
        x.axvline(0,color=ink,lw=1.3);x.axvline(vals.mean(),color=gold,ls="--")
        x.set(xlabel="Gower-UMAP minus FAMD",ylabel="Dataset count",xlim=(-.65,.65))
        x.set_title(titles[j]+f"    /    mean {vals.mean():+.3f}",loc="left")
    save(fig,"02_paired","Solid line marks equality. Dashed line marks the mean paired difference in each metric's native units.",False)
    fig,ax=page(3,"Average fidelity declines as continuous overlap rises","Each point averages 480 datasets. The target controls the latent Gaussian mixture before discretization.")
    for j,k in enumerate(keys):
        x=ax[0,j];lines(x,d,k);x.set_ylim(.3,.72);x.set_ylabel(units[j]);x.set_title(titles[j],loc="left")
    save(fig,"03_overlap","Lines connect tested levels. They do not model unobserved values.")
    for num,factor,levels,labels in [(4,"composition",["C","O","E"],["Nominal","Ordinal","Mixed"]),
                                     (5,"p",[3,9],["3 features","9 features"])]:
        fig,ax=page(num,"Overlap response by "+("feature composition" if num==4 else "feature count"),
                    "Both methods use the same datasets. Each point averages "+("160" if num==4 else "240")+" datasets.",2,len(levels))
        for j,k in enumerate(keys):
            for i,(lev,label) in enumerate(zip(levels,labels)):
                x=ax[j,i];lines(x,d[d[factor]==lev],k)
                x.set_ylim(.1,.91);x.set_title(label,loc="left",fontsize=11)
                if i==0:x.set_ylabel(("Local fraction","Global Spearman")[j])
                if j==0:x.set_xlabel("")
        save(fig,f"{num:02d}_strata_{factor}","Every design includes one continuous feature.")
    fig,ax=page(6,"Fidelity varies across repetitions of the same scenario","Each point represents one method in one scenario. Means and sample standard deviations use ten repetitions.")
    for j,k in enumerate(keys):
        x=ax[0,j]
        for m,c,mk in zip(methods,colors,styles):
            v=a[a.measure==m+"_"+k]
            x.scatter(v["mean"],v["std"],s=17,c=c,alpha=.64,marker=mk,linewidths=0)
        x.set(xlim=(0,1),xlabel="Scenario mean",ylabel="Within-scenario SD",ylim=(0,None))
        x.set_title(titles[j],loc="left")
    save(fig,"06_variability","SD describes repetition variability, not uncertainty in the mean.")
    fig,ax=page(7,"Local preservation and global agreement can diverge","Each point is a dataset. Color indicates the number of features. Both panels use the same axes.")
    for j,m in enumerate(methods):
        x=ax[0,j]
        for p,c in [(3,blue),(9,gold)]:
            v=d[d.p==p]
            x.scatter(v[m+"_local"],v[m+"_global_rank"],s=9,color=c,alpha=.32,linewidths=0,label=f"p = {p}",rasterized=True)
        x.set(xlim=(0,1),ylim=(0,1),xlabel=units[0],ylabel=units[1])
        x.set_title(names[j],loc="left");x.legend(loc="lower right",frameon=False,markerscale=2)
    save(fig,"07_local_global","Local neighborhoods contain 15 observations at both sample sizes.",False)
    fig,ax=page(8,"Method advantages across experimental factors","Mean paired differences, weighted equally across datasets. Positive values favor Gower-UMAP.")
    labels=[]; data=[]
    for f in ["K","n","p","composition","BarOmega","PiLow"]:
        for lev,g in d.groupby(f):
            labels.append(f"{f} = {lev}")
            data.append([g["delta_"+k].mean() for k in keys])
    fig.subplots_adjust(left=.17,wspace=.55)
    for j,x in enumerate(ax.flat):
        v=np.array(data)[:,j]
        x.axvline(0,lw=1,color=ink)
        x.scatter(v,np.arange(len(v)),c=np.where(v>0,gold,blue),s=35,zorder=4)
        x.set_yticks(range(len(v)),labels,fontsize=8)
        x.invert_yaxis();x.set_xlim(-.16,.31)
        x.set_xlabel("Gower-UMAP minus FAMD");x.set_title(titles[j],loc="left")
    save(fig,"08_factors","C = nominal, O = ordinal, E = equal mix. BarOmega is the requested overlap. PiLow is a generation parameter.",False)
