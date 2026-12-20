from sources import *
import subprocess
begin('report')
assert sha(root/'VisualAnalysis-M81'/'print.css')=='8d6c8ec23c59e8cc3503ae41e313baef9a98bafcf41a92878eb51efbae673fad'
R=rows(out/'diagnostics.csv')
assert len(R)==28
text="""---
title: "Local neighborhood loss and global distortion in mixed-data maps"
subtitle: "M8.2 · Comparative evidence from 14 registered datasets"
lang: en
---

# Principal findings

In all six selected repetitions of S217, S219 and S220, Gower–UMAP retained more immediate neighbors and FAMD better preserved the ordering of pairwise distances. Neither advantage established high fidelity. Even the best local score in these six maps per method was below 0.32. A visually separated group can therefore provide weak evidence of neighborhood recovery.

## Selection and scope

The M8.1 screen ranked four scores by pooled percentile. Within each priority scenario the first case minimized the strongest percentile and the comparator maximized the weakest remaining percentile. The comparator can still fall in all four lower deciles. The remaining cases illustrate recurrent difficulty, selective losses, discordance, a FAMD local advantage and two high-performing comparisons. The reverse discordance slot was empty. These outcome-selected examples support description only. Neither observations nor distances are independent dataset repetitions. No prevalence estimates or causal effects follow from these contrasts.

## Priority scenarios

All six datasets contain 1,000 observations, nine features and eight generating clusters. Changes below are comparator minus first repetition, in FAMD and Gower–UMAP order.

"""
for j in [0,4,8]:
 a,b,c1,d1=R[j:j+4]
 def pair(k):return ' and '.join(f'{float(y[k])-float(x[k]):+.4f}' for x,y in [(a,c1),(b,d1)])
 text+=f"""**{a['dataset_id'][3:7].upper()} · {a['dataset_id'][-3:]} to {c1['dataset_id'][-3:]}**. Local preservation changed by {pair('preservation')}. Global agreement changed by {pair('global')}. Smallest-cluster retention changed by {pair('minority')}. Eligibility moved from {a['minority_eligible']}/{a['minority_size']} to {c1['minority_eligible']}/{c1['minority_size']}. These comparisons involve different observations and potentially different smallest groups.

"""
text+="""S217 shows the largest improvement in global agreement for both methods. In S219 r05, FAMD lost all 15 neighbors for 430 observations and Gower–UMAP for 12. In S220 both repetitions remained in all four lower deciles. In r08 the smaller within-to-between ratios coincided with lower minority retention under both methods. Greater apparent separation alone did not establish recovery of minority neighborhoods.

## Contrasting rankings

S075 r08 shows the clearest trade-off. Gower–UMAP preserved 0.795 of neighbors against 0.443 for FAMD, while global agreement was 0.356 against 0.748. The Gower–UMAP within-to-between ratio rose from 0.515 in the reference to 1.030. Short-range agreement here coexists with weak aggregate label separation. Relative placement of distant neighborhoods is one plausible explanation. The scores do not identify a fitting mechanism.

FAMD led on both primary scores in S181 r07 and S061 r06. In S181 its mean loss was only 0.244 neighbors, yet three observations lost all 15. Gower–UMAP lost 2.015 on average with no complete losses. Average preservation and the frequency of extreme losses answer different questions. S022 r01 illustrates a successful comparison with the opposite local winner. At n = 100 the random overlap fraction is 15/99, versus 15/999 at n = 1,000. Cross-size differences in raw overlap require caution.

# Measurement and interpretation

Fitting and reference neighborhoods used features only. Labels enter the color key, retention and separation summaries after fitting. The original Gower geometry is also the input geometry for Gower–UMAP. Agreement with this reference need not generalize to other geometries.

For each observation let A and B be its 15 nearest other observations in Gower and Euclidean map distance, respectively. Canonical observation order breaks ties. Preservation P is the mean of |A ∩ B|/15. Intrusions B ∖ A and omissions A ∖ B have equal counts, with potentially different severity. The intrusion penalty sums original ranks minus 15 over intrusions. The omission penalty sums map ranks minus 15 over omissions. Trustworthiness T and continuity C each subtract the corresponding mean penalty times 2/[15(2n − 46)] from one. High T or C can accompany low overlap when replacements have modest rank penalties. Global agreement ρ is Spearman correlation over unique unordered distance pairs. Loss 1 − ρ measures rank distortion and ignores absolute scale.

An observation is eligible when A includes at least one same-label neighbor. Retention is the fraction of these same-label neighbors also in B. Average over eligible observations per cluster, then equally across defined clusters of minimum observed size, including ties. Zero denominators are undefined and excluded from that mean. Eligibility is reported as a count over the full smallest-group population. W/B divides mean within-label distance by mean between-label distance using pooled pairs. Lower ratios indicate relatively tighter groups. Changes from the reference can reflect exaggeration as well as loss.

# Paired maps and diagnostic profiles

Horizontal and vertical axes show untransformed dimensions 1 and 2. Each panel uses equal horizontal and vertical units with independent native limits. Orientation, origin and absolute scale have no cross-method interpretation. C1–C8 encode true cluster indices consistently within and across plots. Indices do not imply shared populations across datasets. Transparency can obscure coincident points. Counts use every observation.

"""
notes=['Joint lower-tail case','Within-scenario comparator','Joint lower-tail case','Within-scenario comparator','Joint lower-tail case','Comparator still in all four lower deciles','Recurrent joint difficulty','Recurrent joint difficulty','Both local scores in the lower tail, only one global score there','Both global scores in the lower tail, only one local score there','Opposite local and global rankings','FAMD local advantage','High-performing small sample','High-performing large sample']
for j,x in enumerate(cases):
 guard();i=x['dataset_id'];a,b=R[2*j:2*j+2]
 text+=f"""
## {i[3:].upper().replace('_',' · ')} — {notes[j]}

![Registered coordinates for {i}. Color indicates generating cluster.](figures/{i}.png){{width=6.1in}}

| Diagnostic | FAMD | Gower–UMAP |
|:---|---:|---:|
"""
 for title,k in zip(['Preservation','Trustworthiness','Continuity','Global agreement','Rank loss','Mean intrusions (= omissions)','Mean intrusion penalty','Mean omission penalty','Zero overlap (count)','Minority retention','Map W/B'], 'preservation trust continuity global rank_loss mean_missed mean_intrusion_penalty mean_omission_penalty zero_overlap minority map_ratio'.split()):
  def fmt(v):return v if k=='zero_overlap' or v=='NA' else f'{float(v):.4f}'
  text+=f"| {title} | {fmt(a[k])} | {fmt(b[k])} |\n"
 text+=f"\nReference W/B = {float(a['ref_ratio']):.4f}. Eligible smallest-cluster observations = {a['minority_eligible']}/{a['minority_size']}.\n\n"
text+="""# Reproduction

The M8 source baseline is 1b5741955965b20bbaf102be13ba6007074ede17. Its M7 dependency baseline is cb3a923748403c79d298a143ec482d324d3d0c05. Record any portability patch separately. Follow docs/visual_replay.md in the reviewed source bundle. Set VISUAL_EVIDENCE_ROOT to the parent of the certified analysis archives. Prepare a fresh M82 stage with scripts/prepare_visual_replay.py and run sources.py, analysis.py, figures.py, report.py and certify.py in that order from the approved worktree using Python -B and the staged paths. Preserve the canonical inputs and checkpoint trees. No fitting is required.

The identities table links production and diagnostic seals. The diagnostics and clusters tables retain full precision and coverage. Differences are first minus second, with paired method contrasts followed by within-scenario contrasts. The axes table records the native panel centers and half-spans.
"""
with (out/"M82.md").open("x",encoding="utf8") as f:f.write(text)
pandoc=Path(os.environ["ProgramFiles"])/"Quarto"/"bin"/"tools"/"pandoc.exe"
for ext,options in [("docx",[]),("html",["--standalone","--embed-resources","--mathml","--toc","--toc-depth=2","--css="+str(root/"VisualAnalysis-M81"/"print.css")])]:
 with (out/("M82."+ext)).open("xb") as fp:
  p=subprocess.Popen([str(pandoc),"M82.md","-t",ext,"-o","-",*options],cwd=out,stdout=fp)
  try:
   while p.poll() is None:time.sleep(.5);guard()
  finally:p.wait()
 assert p.returncode==0
