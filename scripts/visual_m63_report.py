"""Run from the visual worktree. Argument is a fresh report directory."""
import sys,os,time,gc,json,itertools,math,psutil
sys.path.insert(0,"scripts")
import supervise_visual_diagnostics as driver
import supervise_visual_production as guards
import visual_m63_check as c
driver.resources()
from pathlib import Path
import csv,statistics as st
o=Path("../VisualAnalysis-M63-final")
def read(n):
 with (o/(n+".csv")).open() as f:yield from csv.DictReader(f)
data={(r["factor"],r["level"],r["reference"],r["neighborhood"],r["metric"]):r for kind in ("unsupervised","supervised") for r in read("paired_"+kind)}
def val(metric,g="gower",k="k15",fac="overall",level="all"):
 return data[fac,level,g,k,metric]
def show(r):
 return " ".join(str(round(float(r[q]),4)) if r[q]!="NA" else "NA" for q in ["famd","umap","delta","delta_sd"])+ " "+ " ".join(r[q] for q in ("umap_greater","famd_greater","equal","missing_pairs"))

for line in (o/"AUDIT_SHA256SUMS").read_text().splitlines():
 h,n=line.split("  ")
 assert c.sha(o/n)==h
dest=Path(sys.argv[1])
dest.mkdir()
os.environ["MPLBACKEND"]="Agg"
import matplotlib as mpl
import matplotlib.pyplot as plt
from matplotlib.backends.backend_pdf import PdfPages
from matplotlib.lines import Line2D
import numpy as np
pressure=0
def guard():
 global pressure
 info=guards.sample()
 assert None not in info
 pressure=pressure+1 if guards.unsafe(info) else 0
 assert pressure<4 and info[0]>=120
# Check the pooled paired statistics independently from streamed consolidated rows.
import collections
glist=["gower","rms","unordered"]
gnames=["Gower","Ordered RMS","Unordered RMS"]
methods=["famd","umap"]
grid=["k5","k10","k15","k20","k30","relative_5pct"]
sums=collections.defaultdict(list)
for kind,metrics,once in [("unsupervised","preservation trust continuity adjusted","global"),("supervised","minority macro coverage","map_ratio ref_ratio change")]:
 for j,(id,block) in enumerate(itertools.groupby(read(kind),lambda r:r["dataset_id"])):
  if j%250==0:guard()
  pairs={(r["reference"],r["method"],"k"+r["k"] if r["condition"]=="fixed" else "relative_5pct"):r for r in block}
  assert len(pairs)==36
  for g in glist:
   for k in grid:
    a,b=[pairs[g,m,k] for m in methods]
    for metric in metrics.split()+(once.split() if k=="k15" else []):
     if "NA" in (a[metric],b[metric]):continue
     sums[g,"all_k" if metric in once.split() else k,metric].append(float(b[metric])-float(a[metric]))
 assert j==2399
with (dest/"paired_quantiles.csv").open("x",newline="") as f:
 w=csv.writer(f);w.writerow(["reference","condition","metric","n","mean","sd","q05","q25","median","q75","q95"])
 for (g,k,metric),v in sorted(sums.items()):
  r=val(metric,g,k)
  assert len(v)==int(r["valid_pairs"]) and abs(st.mean(v)-float(r["delta"]))<1e-10 and abs(st.stdev(v)-float(r["delta_sd"]))<1e-10
  w.writerow([g,k,metric,len(v),st.mean(v),st.stdev(v),*np.quantile(v,[.05,.25,.5,.75,.95])])
del sums
guard()
navy="#173248";teal="#006F73";gold="#BE501A";muted="#466077"
colors=[teal,gold]
mpl.rcParams.update({"font.family":"DejaVu Sans","font.size":9,"axes.labelcolor":navy,
 "text.color":navy,"axes.titleweight":"bold","axes.titlesize":11,"axes.titlepad":10,
 "axes.spines.top":False,"axes.spines.right":False,"axes.spines.left":False,"axes.edgecolor":"#b3c4ca",
 "xtick.color":muted,"ytick.color":muted,"xtick.major.size":0,"ytick.major.size":0,
 "axes.axisbelow":True,"pdf.fonttype":42,"savefig.facecolor":"white"})
pdf=PdfPages(dest/"M6_scientific_report.pdf",metadata={"Title":"M6 | Visual fidelity across 2,400 paired datasets"})
def base(i,title,sub,legend=True):
 fig=plt.figure(figsize=(10.8,7.6))
 fig.text(.068,.935,"MIXED-TYPE CLUSTERING    /    M6     +     VISUAL FIDELITY",fontsize=9,color=teal,weight="bold")
 fig.text(.93,.935,"%02d"%i,ha="right",weight="bold")
 fig.text(.068,.856,title,fontsize=19,weight="bold")
 fig.text(.068,.806,sub,fontsize=10,color=muted)
 if legend:
  fig.legend([Line2D([],[],color=c,marker=m,lw=2) for c,m in zip(colors,["o","s"])],["FAMD","Gower-UMAP"],loc="upper right",bbox_to_anchor=(.88,.965),ncol=2,frameon=False,borderaxespad=0,fontsize=8)
 return fig
def panels(i,title,sub,cols=2,legend=True):
 fig=base(i,title,sub,legend)
 axes=fig.subplots(1,cols,squeeze=False)[0]
 fig.subplots_adjust(left=.085,right=.93,bottom=.245,top=.69,wspace=.27)
 for ax in axes:ax.grid(axis="y",color="#dbe4e9",lw=.8)
 return fig,axes
def finish(fig,name,note):
 fig.text(.068,.105,note,fontsize=9.6,linespacing=1.5)
 fig.text(.068,.04,"240 scenarios   /   10 generated datasets per scenario   /   paired descriptive comparisons",color=muted,fontsize=8)
 pdf.savefig(fig)
 if name:
  fig.savefig(dest/(name+".png"),dpi=300)
  fig.savefig(dest/(name+".pdf"))
 plt.close(fig);gc.collect();guard()
def plot(ax,x,rs,title,lim):
 ax.set_title(title,loc="left");ax.set_ylim(*lim)
 for m,color,marker in zip(methods,colors,["o","s"]):
  ax.plot(x,[float(r[m]) for r in rs],marker=marker,color=color,lw=2,ms=5)
def textpage(i,title,sub,parts,note):
 fig=base(i,title,sub,False)
 for y,(h,body) in zip([.719,.571,.423,.275],parts):
  fig.text(.068,y,h,color=teal,weight="bold",fontsize=12)
  fig.text(.068,y-.03,body,va="top",linespacing=1.35,fontsize=10)
 finish(fig,None,note)
textpage(1,"Which two-dimensional map preserves the data?","Final descriptive report   /   2,400 paired datasets and 4,800 existing embeddings",[
 ("Local neighborhoods","At k = 15, Gower-UMAP recovered 63.34% of reference neighbors and FAMD recovered 41.17%.\nThe mean paired gap was 22.17 percentage points. Gower-UMAP led on 2,289 datasets."),
 ("Global distance ranks","FAMD led on 1,518 datasets. Its mean Spearman correlation was 0.5617 versus 0.5381 for Gower-UMAP.\nThe gap nearly disappeared when ordered RMS distances replaced Gower distances."),
 ("Why the reference matters","Gower also supplied UMAP's input distances. FAMD encoded ordinal categories as unordered indicators.\nUnder unordered RMS, the global ranking reversed for compositions with ordinal nonnumeric features."),
 ("Smallest observed clusters","Across 2,393 eligible datasets, retention averaged 0.4701 for FAMD and 0.6896 for Gower-UMAP.\nThis calculation uses true labels after fitting. It cannot establish clustering accuracy.")],
 "Scope   /   Fixed benchmark grid. Each generated dataset contributes one pair. No refitting or inference.")
fig,axes=panels(2,"Local recovery and global ranking can disagree","Each point represents one scenario mean over ten paired draws. The diagonal marks equal scores.",2,False)
p_by_s={r["scenario_id"]:r["p"] for r in c.registry().values()}
for ax,metric,title in zip(axes,["preservation","global"],["Local recovery at k = 15","Global Spearman correlation"]):
 for p,col,marker in [("3",teal,"o"),("9",gold,"^")]:
  r=[r for r in read("scenario_unsupervised") if r["metric"]==metric and r["reference"]=="gower" and r["neighborhood"] in ("k15","all_k") and p_by_s[r["level"]]==p]
  assert len(r)==120
  ax.scatter([float(t["famd"]) for t in r],[float(t["umap"]) for t in r],s=17,alpha=.72,color=col,marker=marker,label="p = "+p)
 ax.plot([0,1],[0,1],ls="--",color=muted,lw=1)
 ax.set(xlim=(0,1),ylim=(0,1),xlabel="FAMD",ylabel="Gower-UMAP");ax.set_title(title,loc="left");ax.set_aspect("equal")
axes[0].legend(frameon=False,loc="lower right")
finish(fig,"01_scenarios","Gower-UMAP led in 234 of 240 scenario means for local preservation and 82 for global agreement.\nThese comparisons use the original Gower reference. Each point summarizes the same paired datasets on both axes.")
fig,axes=panels(3,"The evaluation geometry changes the method gap","Mean paired difference, Gower-UMAP minus FAMD. Positive values favor Gower-UMAP.",3,False)
for ax,g,title in zip(axes,glist,gnames):
 ms=["preservation","adjusted","trust","continuity","global"]
 values=[float(val(m,g,"all_k" if m=="global" else "k15")["delta"]) for m in ms]
 ax.axhline(0,color=navy,lw=1)
 ax.bar(range(5),values,color=[gold if x>=0 else teal for x in values],width=.66)
 ax.set_xticks(range(5),["Local","Adjusted","Trust","Continuity","Global"],rotation=35,ha="right")
 ax.set_ylim(-.15,.31);ax.set_title(title,loc="left")
 for x,y in enumerate(values):ax.text(x,y+(.012 if y>=0 else -.025),f"{y:+.3f}",ha="center",fontsize=8)
finish(fig,"02_reference","Local, adjusted, trustworthiness and continuity use k = 15. Global uses all unordered pairs once per map.\nCompare a given metric across references. Differences on different metrics have different interpretations.")
fig,axes=panels(4,"Local gains depend on neighborhood size","Gower reference   /   mean fraction recovered and correction for uniform random neighbors")
for ax,m,title in zip(axes,["preservation","adjusted"],["Raw neighborhood recovery","Chance-adjusted recovery"]):
 x=[5,10,15,20,30];plot(ax,x,[val(m,k=k) for k in grid[:-1]],title,(.3,.7));ax.set_xticks(x);ax.set_xlabel("Fixed neighborhood size k")
finish(fig,"03_neighborhood","The largest mean raw gap among the tested fixed sizes occurred at k = 10 (+0.2433). At k = 30 it fell to +0.1447.\nAdjustment subtracts k/(n - 1) and divides by one minus that expectation, separately for every dataset.")
fig,axes=panels(5,"Changing the neighborhood fraction changes the pattern","Gower reference   /   mean local preservation   /   600 datasets per sample-size and dimension combination")
for ax,k,title in zip(axes,["k15","relative_5pct"],["Fixed at 15 neighbors","Five percent of other observations"]):
 x=np.arange(4);ax.set_title(title,loc="left")
 for j,m in enumerate(methods):
  ys=[float(val("preservation",k=k,fac="n*p",level=l)[m]) for l in ["100*3","1000*3","100*9","1000*9"]]
  ax.bar(x+(j-.5)*.37,ys,.36,color=colors[j])
 ax.set_xticks(x,["100\np = 3","1,000\np = 3","100\np = 9","1,000\np = 9"]);ax.set_ylim(0,1);ax.set_xlabel("Observations and feature count")
finish(fig,"04_sample_size","With nine features, FAMD recovery fell from 0.357 to 0.093 at fixed k. At matched fractions it rose from 0.186 to 0.200.\nRelative k is 5 for n = 100 and 50 for n = 1,000. The former duplicates fixed k = 5 and is kept separate.")
fig,axes=panels(6,"Ordinal scoring reverses a global comparison","Mean Spearman correlation across 800 datasets per composition. All compositions include one continuous variable.",3)
for ax,l,title in zip(axes,["C","E","O"],["Nominal","Mixed","Ordinal"]):
 ax.set_title(title,loc="left")
 for j,m in enumerate(methods):
  ys=[float(val("global",g,"all_k","composition",l)[m]) for g in glist]
  ax.bar(np.arange(3)+(j-.5)*.37,ys,.36,color=colors[j])
 ax.set_xticks(range(3),["Gower","Ordered\nRMS","Unordered\nRMS"]);ax.set_ylim(0,.8)
finish(fig,"05_composition","For ordinal composition the global gap moved from +0.1252 under ordered RMS to -0.1138 under unordered RMS.\nOnly the evaluation distances changed. Alternative geometries are sensitivity conditions, not neutral ground truth.")
fig,axes=panels(7,"Higher continuous overlap coincides with lower fidelity","Gower reference   /   means across 480 datasets per target   /   k = 15 for local and smallest-cluster retention",3)
for ax,m,title in zip(axes,["preservation","global","minority"],["Local recovery","Global Spearman","Smallest cluster"]):
 levels=["0.01","0.03","0.05","0.075","0.1"]
 x=list(map(float,levels))
 plot(ax,x,[val(m,"gower","all_k" if m=="global" else "k15","BarOmega",l) for l in levels],title,(.30,.8))
 ax.set_xticks(x,[".01",".03",".05",".075",".10"]);ax.set_xlabel("Continuous overlap target")
finish(fig,"06_overlap","The targets describe the continuous mixture before discretization. Individual factor combinations can be nonmonotone.\nSmallest-cluster means exclude undefined pairs. True labels enter only the right-hand panel.")
fig,axes=panels(8,"Smallest-cluster retention varies with dimension","Gower reference   /   label-based retention of same-cluster neighbors at k = 15")
for ax,m,title in zip(axes,["macro","minority"],["Equal weight across eligible clusters","Smallest observed cluster, including ties"]):
 ax.set_title(title,loc="left")
 for j,method in enumerate(methods):
  ys=[float(val(m,fac="n*p",level=l)[method]) for l in ["100*3","1000*3","100*9","1000*9"]]
  ax.bar(np.arange(4)+(j-.5)*.37,ys,.36,color=colors[j])
 ax.set_xticks(range(4),["100\np = 3","1,000\np = 3","100\np = 9","1,000\np = 9"]);ax.set_ylim(0,1);ax.set_xlabel("Observations and feature count")
finish(fig,"07_minority","At n = 1,000 and p = 9, mean smallest-cluster retention was 0.114 for FAMD and 0.437 for Gower-UMAP.\nA focal point with no same-label reference neighbor has undefined retention. Seven dataset pairs were undefined overall.")
textpage(9,"What the paired differences measure","Gower reference   /   k = 15 for neighborhood metrics   /   each difference is Gower-UMAP minus FAMD",[
("Trustworthiness and continuity","Trustworthiness penalizes distant intrusions. Mean scores were 0.8039 for FAMD and 0.9320 for Gower-UMAP.\nContinuity penalizes losses. Means were 0.8670 and 0.9117. The respective paired SDs were 0.0606 and 0.0570."),
("Pairing and uncertainty","Mean local difference was +0.2217 (paired SD 0.1171). Global difference was -0.0237 (paired SD 0.1474).\nSD describes variation among datasets. It is not a standard error. No hypothesis tests were run."),
("Separation with true labels","Mean within/between distance ratio was 0.6811 in Gower space, 0.5759 for FAMD and 0.5826 for Gower-UMAP.\nLower ratios indicate tighter relative grouping. Stronger apparent grouping can exaggerate separation."),
("Generating imbalance","Mean local recovery was nearly identical across allocation regimes. Smallest-cluster retention averaged\n0.4558 / 0.6752 for balanced and 0.4845 / 0.7040 for imbalanced generation (FAMD / Gower-UMAP).")],
"All seven undefined smallest-cluster pairs occurred under imbalanced generation. Retain them as missing.")
textpage(10,"Design, validation and limits","The benchmark varies K, n, p, composition, continuous overlap and allocation across 240 fixed cells.",[
("Design and dependence","The same generated sample is the unit of comparison. The ten draws per cell include generation and fitting\nvariation. Separate RNG streams do not imply independent features. There is only one fit per dataset and method."),
("Distances and ties","Gower uses equal weights. Ordered RMS averages squared normalized feature differences before taking the\nsquare root. Unordered RMS uses category mismatch for ordinal features. Ties use ID order locally and midranks globally."),
("Integrity","All 48 batch receipts and 2,400 seals passed final checks. Local M5 scores matched exactly. The largest global\nabsolute difference was 4.07e-13. Each consolidated summary contains 86,400 rows. All poor results remain."),
("Operational record","The initial run stopped before batch 13 verification. Resume retained 650 checkpoints. Active production took\n4 h 07 min including verification. The independent final audit took 20 min 29 s. Peak worker working set was 210.2 MiB.")],
"Scope ends at descriptive visual diagnostics. No joint numerical analysis, refitting or subsequent milestones.")
pdf.close()
print("Done",psutil.Process().memory_info().peak_wset/2**20)
