import analysis as a
import json,sys
a.start("report")
out=a.out
rows=list(a.read(out/"intervals.csv"))
v=json.loads((out/"verification.json").read_text())
assert v["draw_sha256"]==(out/"full_rng.txt").read_text() and v["max_error"]<1e-10
for name in ("geometry","interactions","neighborhood"):
 assert (out/(name+".png")).read_bytes().startswith(b"\x89PNG")
 assert (out/(name+".pdf")).read_bytes().strip().endswith(b"%%EOF")
def table(rs):
 lines=["|Paired estimand|Estimate|Analytical SE|Bootstrap SE|95% lower|95% upper|Adjusted p|Undefined draws|","|---|---:|---:|---:|---:|---:|---:|---:|"]
 for r in rs:
  p=r["adjusted_p"]
  values=[r["target"].replace("*"," × ")]+[format(float(r[k]),".6f") for k in ("estimate","analytical_se","corrected_se","lower","upper")]+[format(float(p),".5f") if p else "—",r["undefined"]]
  lines.append("|"+"|".join(values)+"|")
 return "\n".join(lines)
text="""# Paired uncertainty and factorial robustness of mixed-data visualizations

M7.2 | Analysis of certified M6 results at e94440c993f263da8e23d19365b3dacd8eead3aa

## Research question and scope

How consistently do two-dimensional Gower-UMAP and FAMD preserve local neighborhoods and global distance ranks under repeated generation within this benchmark? Positive differences mean a higher value for Gower-UMAP. For separation change a positive difference indicates a greater change in the within-to-between distance ratio and should not be read as better fidelity. Supervised retention outcomes use labels only in evaluation.

The 240 scenarios receive equal weight. Observed M6 means describe the finite collection exactly. Intervals estimate repeated-generation uncertainty under independent simulation units within and across fixed design cells. Repetitions combine mixture, sample and fitting variation. Separate RNG streams support reproducibility without proving independence. Neither observations nor distances are independent replication units. This analysis was specified after seeing M6 results. Its intervals provide model-dependent uncertainty for this design.

## Primary outcomes

"""+table([r for r in rows if r["family"]=="primary"])+"""

The Gower local advantage amounts to 22.17 percentage points at 15 neighbors. UMAP leads in 2,289 datasets and in 234 scenario means, including 204 scenarios with ten wins. FAMD leads in 1,518 global comparisons and 158 scenario means. Global winners vary within 122 scenarios, compared with 36 locally. A higher average global Spearman correlation for FAMD does not imply uniform superiority.

![Paired differences under three reference geometries](geometry.png)

## Inference

The bootstrap draws ten repetition indices with replacement independently for each scenario. All methods, conditions and outcomes share the indices. Each of 10,000 replicates preserves all scenarios. The analytical Monte Carlo SE is the square root of the sum of squared scenario weights times the within-cell paired sample variance divided by the eligible count. Within-dataset differences precede variance estimation for geometry and neighborhood contrasts.

Sampling from a ten-point empirical distribution yields nine tenths of the usual estimated mean variance. Centered deviations therefore receive the factor sqrt(10/9). For conditional means each eligible cell uses sqrt(m/(m−1)) for original eligible count m. This approximation cannot fully correct random-denominator effects. Raw and corrected SEs appear in intervals.csv. The largest relative discrepancy between corrected and analytical SE among complete targets was 2.25% or less.

Simultaneous intervals use the 95th percentile of the maximum absolute centered corrected deviation divided by the fixed analytical SE. Critical values are 2.2224 for two primary endpoints and 3.1739 for 41 planned contrasts. These families are controlled separately. Adjusted p values use the corresponding empirical maximum and a plus-one correction with resolution 1/10001. Secondary intervals are pointwise. No joint coverage claim extends across all outcomes.

## Factorial and reference sensitivity

The sample-size contrast in the local method gap increases by 0.1682 at nine versus three features. The corresponding interaction for global agreement is −0.0846. A single marginal sample-size effect conceals this heterogeneity. Switching from fixed to relative neighborhoods changes the sample-size contrast by −0.1033. Relative neighborhoods use five neighbors at n=100 and 50 at n=1000. At n=100 the relative measure duplicates fixed k=5.

The endpoint overlap by cluster count, imbalance by cluster count and endpoint overlap by imbalance intervals include zero for both primary metrics. These data do not establish equivalence. The unordered reference attenuates the local method gap most strongly for ordinal versus nominal composition. Ordered RMS shifts global agreement toward zero. The unordered reference strengthens the average FAMD global advantage and reverses the mean continuity ranking at k=15. Gower is also the UMAP fitting geometry. The alternatives measure sensitivity to reference choice and have no privileged ground-truth status.

![Factorial interactions](interactions.png)

Contrasts subtract n=100 from 1000, p=3 from 9, K=3 from 8 and balanced from native. Omega compares each level with 0.01. O and E compare ordinal and mixed composition with nominal C. RMS uses equal feature weights and ordinal order. Unordered RMS removes the ordering. Products denote differences of differences. Relative minus k15 uses Gower. Each constituent marginal mean averages the remaining design dimensions equally.

"""+table([r for r in rows if r["family"]=="contrasts"])+"""

## Neighborhood and minority outcomes

![Preservation differences across neighborhoods](neighborhood.png)

All 18 local preservation means favor UMAP. Changing evaluation k leaves the fitted maps fixed. No inference about fitting parameters follows. At Gower k=15, mean trustworthiness and continuity differences are +0.1281 and +0.0446.

Smallest-cluster retention conditions on eligible same-label neighbors under M6 conventions. A cell contributes its mean over jointly valid pairs. Original cell weights remain fixed even when eligible counts differ. The seven missing Gower k=15 pairs occur in five scenarios. The pooled M6 valid-pair mean difference of 0.219404 becomes 0.219198 with equal cell weights. Restricting the population explicitly to 235 complete cells gives 0.220798. Of 2,393 valid comparisons, UMAP leads in 1,980, FAMD in 318 and 95 tie. Retention does not measure predicted-cluster recovery.

A draw with any empty required cell is undefined for that target alone. There were 27 such target–replicate combinations across minority conditions. No primary draw was lost. All source cells had at least six pairs and no target exceeded four undefined draws. Complete-cell sensitivity rows change the population explicitly. The corresponding denominators are in intervals.csv. Directional counts and pooled means are in direction.csv. The original paired cell summaries appear in cells.csv.

## Secondary intervals

The macro and minority measures and separation change use labels. Other rows describe unsupervised fidelity. The global score and separation change enter once per reference. Complete denotes the explicitly restricted minority population.

"""+table([r for r in rows if r["family"]=="pointwise"])+"""

## Reproducibility and limitations

Run from the approved visual worktree with RS_EXE set to the certified Rscript executable for preflight only. Copy protocol.md, analysis.py, replay.py, figures.py and report.py to a fresh sibling directory named M72-reproduction. Keep the two original analysis directories and report directory beside the worktree. Use the existing Windows environment with NumPy 2.4.3, psutil and Matplotlib. Check the pilot monitor and resource gates before proceeding. Never restart automatically after a guard failure.

    python -B ../M72-reproduction/analysis.py pilot
    python -B ../M72-reproduction/analysis.py full
    python -B ../M72-reproduction/replay.py
    python -B ../M72-reproduction/figures.py
    python -B ../M72-reproduction/report.py

PCG64 seed 20261219072 uses uint8 integers from zero through nine in calls of shape (50,240,10). Preserve call boundaries. The exploratory verifier verify.py used 25-replicate RNG calls and failed because rejection sampling discards residual bytes at call boundaries. It and its diagnostic logs are retained for audit only. The successful replay reconstructs draws from raw PCG64 words, then reduces blocks of 25. An empty-slice warning marks the documented undefined minority draws. Both methods share the input reader. The replay independently constructs weights, uses scalar sample variances, alternative accumulation and sorted interval calculations. It reproduces all 1,730,000 deviations and missing masks within 1e-10. full.npy holds corrected centered deviations in intervals.csv order.

The 60 M6 manifest entries, 9,600 primary values and 27,360 outcome-by-scenario summaries were checked. Maximum primary disagreement was 4.08e-13 or less. Ten observations per scenario constrain tail inference. The analysis cannot separate embedding-seed variance from generation variability or assess alternative fit settings. No model fitting or numerical outcome linkage occurred.

## Resource monitoring

Times below are per-process readings from the final recorded sample. Interrupted verification and diagnostic logs give partial durations. CPU, paging and commit counters are system-wide.

|Stage|Seconds|Peak MiB|Minimum available MiB|Peak commit %|Unsafe samples|
|---|---:|---:|---:|---:|---:|
"""
for name in ["pilot","full","verification","diag2","replay","figures"]:
 p=out/(name+"_monitor.csv")
 if not p.exists():continue
 r=list(a.read(p))
 text+=f'|{name}|{float(r[-1]["seconds"]):.3f}|{max(float(x["peak_mib"]) for x in r):.2f}|{min(float(x["available_mib"]) for x in r):.0f}|{max(float(x["commit"]) for x in r):.1f}|{sum(int(x["unsafe"]) for x in r)}|\n'
with (out/"M72_scientific_report.md").open("x",encoding="utf8") as f:f.write(text)
a.finish()
files=sorted(out.iterdir())
assert all(p.is_file() for p in files)
with (out/"SHA256SUMS").open("x",encoding="ascii") as f:
 for p in files:f.write(a.sha(p)+"  "+p.name+"\n")
print(len(files),a.sha(out/"SHA256SUMS"))
