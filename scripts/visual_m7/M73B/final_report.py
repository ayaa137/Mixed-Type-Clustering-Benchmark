from collect import *
driver.resources()
def table(L,fields,head):
 text=["| "+" | ".join(head)+" |","|"+"|".join(["---"]+["---:"]*(len(head)-1))+"|"]
 for r in L:
  cells=[]
  for k in fields:
   v=r[k]
   if k in ["mean","lower","upper","minimum","maximum"]:v=f"{float(v):+.5f}"
   cells.append(v)
  text.append("| "+" | ".join(cells)+" |")
 return "\n".join(text)
T=list(rows(out/"sensitivity.csv"))
V=list(rows(out/"reversals.csv"))
logs=list(rows(out/"resources.csv"))
checks=list(rows(out/"independent.csv"))
assert len(checks)==288 and len(logs)==20
def peak(k):return max(float(x[k]) for x in logs)
def low(k):return min(float(x[k]) for x in logs)
def stats(kind):
 q=[r for r in T if r["quantity"]==kind]
 return table(q,["condition","metric","datasets","mean","lower","upper","minimum","maximum"],["Condition","Outcome","Datasets","Mean","Lower 95%","Upper 95%","Min","Max"])
def fmt(kind,c,m):
 r=next(r for r in T if (r["quantity"],r["condition"],r["metric"])==(kind,c,m))
 return f"{float(r['mean']):.5f} [{float(r['lower']):.5f}, {float(r['upper']):.5f}]"
def error(k):return max(float(r[k]) for r in checks)
body=f"""# Sensitivity of mixed-data embeddings to random initialization and fitting parameters

## Scope and design

The registered fractional design includes one canonical dataset in each of 24 sample-size, dimension, composition and cluster-count combinations. Twelve have balanced generating proportions. Five target overlap levels occur four or five times each. The 48 pilot sensitivity fits contribute once alongside 240 new fits. The original 48 production embeddings provide comparison baselines. No baseline replay or fitting-parameter optimization occurred in this phase.

The study measures reproducibility of two-dimensional FAMD and Gower-UMAP fidelity on these datasets. Positive changes indicate higher fidelity. The local score is the fraction of the 15 nearest Gower neighbors retained. Global agreement is Spearman correlation over distinct observation pairs with average ranks. Neighborhood ties use ascending observation identifier. Minority retention is a separate supervised measure. Each eligible observation contributes its retained fraction of same-label reference neighbors. Average within each smallest cluster, then equally across eligible tied smallest clusters. Missing eligibility remains undefined. No labels entered fitting.

## Findings

Changing the fitting seed left the local method ordering unchanged on every selected dataset. One dataset exhibited a global reversal and one a minority reversal. FAMD varied only at very small numerical scales. Its mean residual was 3.08e-9, compared with 0.42146 for UMAP. Near-zero values round to zero in the tables. The geometric changes show why visual appearance alone can be misleading as evidence of fidelity.

With five fitting neighbors, local preservation declined by 5.29 percentage points on average, global rank agreement by 0.06478 and minority retention by 6.26 percentage points. The local winner switched toward FAMD in four matched comparisons on two datasets. Thirty fitting neighbors increased global agreement by 0.02858 on average and decreased local preservation by 0.51 percentage points. The pointwise minority interval included zero for this contrast. Both minimum-distance alternatives produced measurable geometric displacement while their mean fidelity intervals included zero. This does not establish equivalence.

## Statistical interpretation

The sampling unit for the following summaries is a complete dataset with its methods and seed pairs. Average both seed contrasts within dataset before comparing datasets. Each sample-size by dimension stratum contributes one quarter of the summary. Resample six whole datasets with replacement within each of four strata, using common draws across outcomes. Report pointwise 95% percentile intervals over 10,000 PCG64 replicates with seed 20261219073. Valid denominators are recalculated in each stratum. A missing stratum invalidates that replicate. At most {max(int(x['undefined']) for x in T)} replicates were undefined for any target. Valid dataset counts and undefined draw counts appear in sensitivity.csv.

The selected datasets form a deterministic subset with only one realization per design combination. Intervals describe sensitivity to the empirical mix of datasets. They are exploratory, omit multiplicity correction and cannot quantify population-wide uncertainty. In particular a zero-width reversal interval can arise from zero observed events. Two additional seeds provide limited information about tails. Do not treat 288 fits or 48 matched comparisons as independent replication units.

## Seed variability

The mean within-dataset sample SD over production and two additional default fits was {fmt("seed_SD","umap","local")} locally and {fmt("seed_SD","umap","global_rank")} globally for UMAP. FAMD estimates were {fmt("seed_SD","famd","local")} and {fmt("seed_SD","famd","global_rank")}. Brackets give pointwise dataset bootstrap limits.

![Within-dataset variation and aligned displacement](seeds.png)

{stats("seed_SD")}

### Changes from production

For each method, average the two additional-seed changes relative to production. Residual means report distance from the production geometry. Center and Frobenius-normalize both coordinate matrices, then minimize the Frobenius residual over rotations and reflections. This dimensionless displacement has no preferred sign and is distinct from fidelity loss.

{stats("seed_change")}

## Matched parameter effects

UMAP uses the same registered starting state for each alternative and its default. Subsequent RNG consumption can differ. The evaluation neighborhood stays fixed throughout. The settings nn5 and nn30 vary fitting neighbors from 15 to 5 and 30. Settings md01 and md30 vary minimum distance from 0.1 to 0.01 and 0.30. Report alternative minus default and geometric residual relative to the matched default. A parameter contrast characterizes sensitivity under these settings and does not justify replacing the certified configuration.

![Parameter effects at matched starting states](parameters.png)

{stats("parameter")}

## Changes in method ranking

A strict reversal requires opposite nonzero signs of UMAP minus FAMD. Seed comparisons contrast each indexed pair of new defaults with the production pair. Cross-method indices are a reporting convention for distinct RNG streams. Parameter comparisons hold the indexed FAMD fit fixed and vary UMAP against its same-seed default. Ties in either comparison do not count as flips. The directional counts describe repeated comparisons. The dataset count includes each affected dataset once per row.

{table(V,["condition","metric","valid_pairs","ties","to_umap","to_famd","datasets_with_flip","valid_datasets"],["Condition","Outcome","Pairs","Ties","To UMAP","To FAMD","Affected","Eligible"])}

### Dataset fraction with at least one reversal

{stats("any_reversal")}

## Integrity and resources

All 162 pilot manifest entries were checked. Each new checkpoint carries separate coordinate and result hashes. Initial fixture setup supplied result records in place of state records. That isolated test failed before fitting. The corrected production.py passed a fresh-process prefix scan and rejected duplicates, incomplete evidence, unexpected keys and corrupted seals. The test did not simulate a Windows crash during a fit. The superseded launch.py and tests directory are retained for audit only. An initial missing import in review.py and an incorrect disk column name in report.py were corrected in separate scripts without recomputing fits.

An independent read-only R calculation reused the certified input reader and Gower geometry, rebuilt neighbors and rank correlations, checked minority eligibility and used an analytic two-dimensional rotation and reflection calculation. The maximum discrepancies were {error("baseline_error"):.3g} for baseline scores, {error("score_error"):.3g} for sensitivity scores and {error("squared_residual_error"):.3g} for squared geometric residuals. The independent statistical check reconstructed 45 summaries with maximum difference {json.loads((out/"statistical_checks.json").read_text())["max_error"]:.3g}.

Twenty worker durations totaled {sum(float(r["seconds"]) for r in logs):.2f} seconds including R startup and within-worker scoring, excluding preflights and independent audit. Peak sampled process-tree memory was {peak("peak_mib"):.1f} MiB. Minimum available RAM was {low("available"):.0f} MiB. Maximum system commit was {peak("commit"):.1f}%, maximum system CPU was {peak("cpu"):.1f}%, and minimum free disk was {low("free"):.1f} GiB. System paging reached {peak("pagesin"):.1f} pages input and {peak("pagesout"):.1f} pages output per second. Resource counters are system-wide except process memory. Detailed traces and per-worker timings accompany the report.

## Reproduction and safeguards

Use the approved visual worktree at e94440c993f263da8e23d19365b3dacd8eead3aa with the existing M4 R 4.6.2 library, RS_EXE and R_LIBS_USER as documented in docs/visual_m63_supervisor.md. Python imports the certified resource gates and sets numerical thread limits before numerical libraries load. Retain all certified sibling directories and original M7.3A evidence.

To reproduce only the analysis in a fresh sibling directory, copy production.py, collect.py, audit.R, summarize.py, verify_statistics.py, final_report.py, fits and the worker monitor and timing files. Run Python with -B on collect.py, summarize.py, verify_statistics.py and final_report.py in that order from the worktree using the new directory as the script prefix. The collection step validates saved coordinates and does not fit. Retain the original execution directory unchanged. Do not repeat completed fits.

Historical execution used production.py test and then production.py start. The resume entry point checks the full canonical prefix before authorizing any outstanding keys. No automatic retries occur. A STOP marker, missing or partial key, or inconsistent seal requires review. This run has no outstanding keys.
"""
with (out/"scientific_report.md").open("x",encoding="utf8") as f:f.write(body)
