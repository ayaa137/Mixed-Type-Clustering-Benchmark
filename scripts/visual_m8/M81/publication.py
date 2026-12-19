from common import *
begin("publication")
import subprocess
def load(name):return rows(out/(name+".csv"))
def table(fields,title,data):
 return "\n".join(["| "+" | ".join(title.split(";"))+" |","|"+":--|"+"--:|"*(len(fields.split())-1)]+["| "+" | ".join(str(r[k]) for k in fields.split())+" |" for r in data])
C=load("screens");F=load("factors");S=load("scenarios");Q=load("cases")
head=[r for r in C if r["reference"]=="gower" and r["k"]=="15"]
for r in head:r["scope"]="Pooled" if r["scope"]=="pooled" else "Within n"
for r in Q:
 r["label"]=r["role"].replace("v2_s","S").replace("_"," ").replace("umap","UMAP").replace("famd","FAMD")
 for k in scores:r[k]=format(float(r[k]),".4f")
 r["min_pct"]=format(100*min(float(r["percentile_"+k]) for k in scores),".1f")
 r["dataset_id"]=r["dataset_id"].replace("v2_s","S").replace("_r"," / ")
for r in S:
 r["id"]=r["scenario_id"][3:].upper()
 for k in ["delta_local_mean","delta_local_sd","delta_global_mean","delta_global_sd"]:r[k]=format(float(r[k]),".4f")
for r in F:r["level_name"]={"C":"Nominal","O":"Ordinal","E":"Mixed"}.get(r["level"],r["level"])
text=f"""---
title: "When both visualizations preserve little structure"
subtitle: "M8.1 | Systematic screening of 2,400 paired visualizations"
lang: en
---

# Principal findings

The registered lower-decile screen identified **42 datasets (1.75%)** on which both methods scored low on both local and global fidelity. They occurred in nine of 240 scenarios. All 42 had 1,000 observations, nine features and nominal nonnumerical variables. The concentration is conditional on the reference geometry and cutoff population. When ordinal categories were treated as unordered under equal-feature weighting, the lower-decile screen instead identified 83 ordinal cases with no overlap with the original 42.

**Difficulty is a scientific classification.** All 2,400 datasets have paired finite values and certified completion evidence. The word “low” describes a position in this benchmark's score distribution. Neither algorithmic failure nor an absolute threshold of visual usability follows from that position.

# Screening design

The protocol was frozen before calculation with the five historical totals known. The unit is a generated dataset with two paired methods. The design has ten repetitions in each of 240 fixed scenarios. Additional references and neighborhoods are repeated measurements. Percentages use distinct datasets in the indicated group. No predictors or labels were used to fit new maps, and no numerical outcome was joined.

The primary local measure is the mean fraction of the 15 nearest Gower neighbors retained in the two-dimensional map. Global fidelity is Spearman correlation between reference and map distances across unordered observation pairs. Ascending observation ID resolves neighbor ties and distance correlations use average ranks. For a method and metric, sort all eligible scores and linearly interpolate at zero-based position $(N-1)q$. Include scores equal to the cutoff. The four lower tails use separate cutoffs and can overlap. Boundary ties may increase tail counts.

- Joint local difficulty requires both local scores at or below their corresponding cutoffs.
- Joint global difficulty requires both global scores at or below their cutoffs.
- All-four difficulty is the intersection of those two sets.
- A FAMD local win requires strictly higher FAMD preservation.
- A ranking disagreement requires opposite nonzero signs of the local and global UMAP minus FAMD differences. An exact tie is neither a strict win nor a disagreement.

The primary screen uses M6 paired scores. Other conditions use the certified complementary table, with the original Gower global scores carried across evaluation neighborhoods. Primary parity was within 4.08 × 10⁻¹³. Quantiles were recalculated separately for each reference and neighborhood, both pooled and within each sample size. No fixed scientific acceptability threshold is implied.

# Reconciliation with M6

| Screen | Count | Percent |
|:--|--:|--:|
| All four scores low | 42 | 1.75 |
| Joint local difficulty | 97 | 4.04 |
| Joint global difficulty | 87 | 3.63 |
| FAMD local win | 111 | 4.63 |
| Opposite local and global winners | 1,407 | 58.63 |

The two joint screens yield 42 in both, 55 local only, 45 global only and 2,258 in neither. Thus 142 datasets (5.92%) meet at least one joint criterion. The archived flags and scenario counts agree exactly. The 1,407 disagreements all favored UMAP locally and FAMD globally. All 111 FAMD local wins also favored FAMD globally. A disagreement is a trade-off, independent of whether the scores enter an empirical tail.

![Each point is a dataset. The diagonal marks equal method scores. The four-score intersection is highlighted in orange.](paired_fidelity.png){{width=96%}}

# Sensitivity of the definition

Table 1. Gower screening counts at 15 neighbors. Within-n screens combine the two separately calibrated strata.

{table("scope tail_pct all_four both_local both_global_rank local_only global_only","Calibration;Tail (%) ;All four;Joint local;Joint global;Local only;Global only",head)}

At 10%, the pooled local cutoffs were 0.08759 for FAMD and 0.36617 for UMAP. The corresponding global cutoffs were 0.36433 and 0.36100. The local thresholds within n = 100 were 0.31267 and 0.50800, compared with 0.07993 and 0.32035 within n = 1,000. For example, 124 FAMD local scores in the smaller stratum were at or below its decile because ties were included.

Separate calibration preserves 29 of the original 42 all-four cases, removes 13 and adds three. Two of the 32 stratified cases have 100 observations. The two sets have Jaccard similarity 29/45 = 0.644. The 5% pooled screen retains 17 of the original 42. The 20% screen retains all 42 and adds 113. Method rankings do not depend on q.

![Threshold and calibration sensitivity. The panels share datasets and their counts must not be added.](threshold_effects.png){{width=95%}}

## Reference choice and evaluation scale

Table 2. Pooled 10% all-four counts. Relative k is 5 for n = 100 and 50 for n = 1,000.

| Geometry | 5 | 10 | 15 | 20 | 30 | Relative |
|:--|--:|--:|--:|--:|--:|--:|
| Gower | 28 | 39 | 42 | 41 | 45 | 42 |
| Ordered RMS | 18 | 28 | 31 | 32 | 32 | 12 |
| Unordered RMS | 80 | 83 | 83 | 83 | 86 | 95 |

Gower at relative k flags 42 again, but only 27 are shared with fixed k = 15. Fifteen leave and fifteen enter, giving Jaccard similarity 0.474. The relative condition duplicates fixed k = 5 for the smaller sample size. Global agreement is unchanged across k within each geometry.

The ordered equal-weight RMS reference uses normalized numerical distances, categorical mismatches and normalized ordinal rank gaps. The unordered version replaces ordinal gaps with mismatches. Under ordered RMS at k = 15, 31 cases remain from the original 42. Under unordered RMS, all 83 flagged datasets have ordinal composition. The 3,200 local and global scores across both methods for the 800 nominal datasets are identical between the two RMS geometries. Yet the UMAP local cutoff changes from 0.37012 to 0.27132. The pooled distribution moved because scores elsewhere changed. A dataset can therefore leave a relative tail while its own scores stay fixed.

![Case retention and additions relative to the primary 42. Counts across settings describe sensitivity, not independent evidence.](membership_changes.png){{width=95%}}

# Experimental factors and repetition variability

Table 3. Pooled Gower lower-decile counts by factor. Within each factor, divide counts by the displayed denominator. C, O and E refer to the nonnumerical features. PiLow 0.05 denotes native proportions and 1 denotes equal proportions.

{table("factor level_name N all_four both_local both_global_rank famd_local_win discordant","Factor;Level;Datasets;All four;Joint local;Joint global;FAMD local;Disagree",[r for r in F if r["scope"]=="pooled"])}

The all-four rate was 35/1,200 (2.92%) for eight clusters and 7/1,200 (0.58%) for three. It increased from 0/480 at each of the two smallest target overlaps to 22/480 (4.58%) at 0.10. Both proportion regimes contributed 21/1,200. Under within-n thresholds those counts change to 14 native and 18 balanced. All 111 FAMD local wins occurred at three features, whereas all 97 joint local and 87 joint global difficulties occurred at nine. A relative method win and low absolute scores answer different questions.

## Descriptive interactions

All 15 unordered factor pairs were tabulated under both calibrations. For each outcome, the interaction is the high-minus-low rate difference in the first factor at the higher second level minus the corresponding difference at the lower level. Reported units are percentage points. Directions compare 8 to 3 clusters, 1,000 to 100 observations, 9 to 3 features, overlap 0.10 to 0.01, native to balanced, and ordinal or mixed to nominal. Intermediate overlap levels remain in the cell tables.

| All-four interaction | Pooled | Within n |
|:--|--:|--:|
| Sample size × dimension | +7.00 | +4.67 |
| Cluster count × overlap | +5.83 | +6.67 |
| Ordinal versus nominal × overlap | −13.75 | −13.13 |
| Cluster count × native imbalance | −0.33 | −0.33 |
| Overlap × native imbalance | −1.67 | −1.67 |

The increase in pooled difficulty at higher overlap was concentrated in nominal compositions. These are descriptive differences from a sparse screen. They do not establish causal mechanisms, statistical significance or equivalence.

## Concentration within scenarios

Nine scenarios account for all 42 cases. Eight have both flagged and unflagged repetitions. S220 is the only scenario with ten all-four cases. Joint local difficulty occurs in 21 scenarios and joint global difficulty in 29. S217, S219 and S220 together account for 24/42 cases (57.14%). The remaining six contribute 18 cases. The following table reports all nine. SD denotes the sample standard deviation over ten paired differences, UMAP minus FAMD.

{table("id all_four both_local both_global_rank delta_local_mean delta_local_sd delta_global_mean delta_global_sd","Scenario;All four;Joint local;Joint global;Local mean;Local SD;Global mean;Global SD",[r for r in S if r["scope"]=="pooled" and int(r["all_four"])])}

![All scenarios with at least one pooled all-four case. Each column represents one generated repetition.](repetitions.png){{width=95%}}

S217 uses native proportions at target overlap 0.075. Its all-four count falls from six to three after within-n calibration. S219 and S220 share target overlap 0.10 and differ in generating proportions. Their counts remain eight and ten, respectively. All 30 focus repetitions favor UMAP locally and FAMD globally. Their method ordering is stable even when membership in the difficult tail varies. This pair of scenarios alone does not establish a general imbalance effect.

# M8.2 case collection

Fourteen distinct datasets fill 14 of 15 planned slots. Selection deliberately illustrates different outcomes. It cannot estimate their prevalence. The two focus rows per scenario give the lowest maximum percentile and the highest minimum percentile among remaining repetitions. The latter is a relative comparison and may still be difficult, especially in S220. The additional all-four cases prioritize recurring difficulty across 18 pooled specifications and then low scores. The remaining roles isolate one domain, contrast rankings or maximize the weakest score within each sample size. Preference goes to unused scenarios. Ascending canonical ID resolves final ties.

The reverse disagreement role, FAMD locally and UMAP globally, has zero eligible datasets. It remains unfilled. The FAMD local-win case illustrates agreement in favor of FAMD. Both successful comparisons exceed the pooled median on all four scores.

Table 4. Scenario / repetition identifies the canonical dataset. FL and UL are FAMD and UMAP local preservation. FG and UG are their global agreements. Min is the weakest of four empirical midrank percentiles. Recurrence counts all-four flags across 18 related screens.

{table("label dataset_id famd_local umap_local famd_global_rank umap_global_rank min_pct frequency_all_four","Role;ID;FL;UL;FG;UG;Min (%);Recurrence",Q)}

# Evidence and limits

The analysis reads certified M6 primary and complementary results without fitting. The canonical IDs, finite scores, 2,400 production seal identities, 2,400 diagnostic seal inventory entries and 48 verified batch records support execution completeness. These checks rely on archived evidence rather than replaying computations. The M7 synthesis manifest was also checked.

An independent implementation re-derived 259,200 dataset-by-screen classifications using sorted order statistics and scalar comparisons. It checked the 162 threshold sets, 540 overlap summaries, factor profiles, interactions, scenario summaries and case choices. The first selector stopped on the empty reverse direction. The final selector records this exception without changing the registered ranking criteria. The original source tables and protocol were preserved.

Pooled cutoffs mix different sample sizes. Alternative references change distance meaning and benchmark-wide calibration. Selection frequencies are dependent across conditions. Ten repetitions give coarse scenario proportions. The three focus scenarios were specified in advance of this screen but already known from earlier work. No numerical–visual association was calculated. M8.2 visual inspection remains pending approval.
"""
with (out/"M81.md").open("x",encoding="utf8") as f:f.write(text)
pandoc=Path(os.environ["ProgramFiles"])/"Quarto"/"bin"/"tools"/"pandoc.exe"
for ext,options in [("docx",[]),("html",["--standalone","--embed-resources","--mathml","--toc","--toc-depth=2","--css=print.css"])]:
 with (out/("M81."+ext)).open("xb") as fp:
  p=subprocess.Popen([str(pandoc),"M81.md","-t",ext,"-o","-",*options],cwd=out,stdout=fp)
  try:
   while p.poll() is None:time.sleep(.5);guard()
  finally:p.wait()
 assert p.returncode==0
