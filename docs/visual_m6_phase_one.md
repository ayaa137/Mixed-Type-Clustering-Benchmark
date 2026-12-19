# M6 phase one | Visual fidelity

Run from the visual worktree in the existing Python 3.11.3 environment (pandas 3.0.1, numpy 2.4.3, matplotlib 3.10.8, PyYAML and psutil). Use a new sibling output directory on every replay. Do not enable Python optimization. Both stages consume local evidence only.

```powershell
python -B scripts/visual_m6_analysis.py ../VisualBackup-M6-20261218-071022/production.zip ../VisualAnalysis-M6-replay
if ($LASTEXITCODE) {throw 'Validation failed'}
python -B scripts/visual_m6_figures.py ../VisualAnalysis-M6-replay ../VisualAnalysis-M6-replay/figures
```

The archive hash is pinned in the analysis script. Compare CSV hashes with the final SHA256SUMS. PDF creation metadata can vary. The archive predates these two scripts. Keep the scripts with this note.

## Tables

long.csv has a dataset_id and method key. paired.csv has one row per dataset_id. Preserve IDs as strings. Scenario and repetition identify the design cell and draw. K, n, p, composition (C nominal, O ordinal, E mixed), BarOmega and PiLow define the cell. All compositions include continuous features. BarOmega is a continuous target before discretization. PiLow 1 means equal probabilities and .05 uses native imbalanced generation. Probabilities and counts are JSON arrays in cluster order. Ratios divide largest by smallest. Count dataset_seconds once per pair. Method fit times exclude shared work. Retain all hashes, checkpoint keys, seals and RNG states with each join.

local is the mean fraction of reference neighbors recovered. global_rank is Spearman correlation of pair distances. Deltas subtract FAMD from Gower-UMAP. overall and scenario_stats use sample SD and linear empirical quantiles. scenario_means, factor_means, two_way, overlap_strata and overlap_shapes describe the complete balanced grid. Figures use the same pairs. No trimming or imputation.

screen_all uses inclusive method-specific and metric-specific bottom deciles. screen_n100 and screen_n1000 recalibrate within n. sensitivity varies cutoffs. Discordance means opposite delta signs. Hard nominal requires C, target at least .075 and both methods low on at least one common metric. screen_by_scenario gives counts out of ten. famd_local_wins is exhaustive. m8_candidates is the union of flags. m8_shortlist selects up to three distinct scenarios per reason ordered by the relevant low score or signed delta then ID, allowing repeated IDs across reasons. These are exploratory selections.

## Proposed inference only

Estimate the equally weighted average of expected paired differences across these fixed 240 cells for fresh draws under this generator and registered fitting protocol. Check for cross-cell seed coupling first. Assuming independent draws, bootstrap ten whole dataset pairs within each cell with replacement, jointly retaining both endpoints. Average cell means equally and recompute predeclared marginal contrasts and differences of differences. Use shared resampling blocks if draws are linked. Record seed and 10000 resamples, percentile intervals and Monte Carlo stability. Use simultaneous intervals for confirmatory contrast families. Check against sum of within-cell difference variances divided by (10 * 240^2) for the overall mean under independence. Ten draws limit tail precision. One fit per draw cannot isolate algorithmic variance.

## Proposed diagnostics only

Reuse both coordinate sets. Exclude self. Rank reference and map distances from one, breaking ties by canonical observation ID after checking the certified rule. Report tie rates and sensitivity at boundaries. Write A and B for the k nearest in reference and map, r and s for respective ranks. For k in 5,10,15,20,30 and k < n/2 compute

- Recall per point = |A intersect B| / k. Compare with chance k/(n-1).
- Intrusion penalty I_i = sum over B minus A of (r_ij - k).
- Loss penalty L_i = sum over A minus B of (s_ij - k).
- Trustworthiness = 1 - 2 sum_i I_i / [n k (2n-3k-1)]. Continuity substitutes L_i. Keep point penalties and 1 minus recall for localization.

These use no labels. Compare Gower with sqrt(mean_j d_j^2) over active features. Use absolute range-scaled numeric differences, nominal mismatch and absolute ordered score differences with scores (rank-1)/(levels-1). Also replace ordered differences with mismatch. Use canonical levels, exclude constants consistently and flag missing inputs. Gower is shared with UMAP fitting. FAMD treats ordered categories as unordered. Reference variation measures sensitivity conditional on each fit.

With true labels, restrict each A to same-label neighbors S_i. Compute |S_i intersect B| / |S_i| where defined. Report coverage, cluster means, unweighted macro mean and smallest observed clusters including ties. Singletons have undefined retention. For each geometry compare mean within-label distance W to mean between-label distance D by W/D over distinct unordered pairs. Flag empty groups or zero D. Report change from reference and cluster-specific summaries because pair weighting favors large groups. These label diagnostics cannot establish unsupervised fidelity.

After approval pilot 12 datasets crossing n, p and composition with varied K, imbalance and overlap. Verify IDs and hashes before reading coordinates. Check identity, order permutations, ties, known swaps, singleton and rank bounds against brute force, and match the original neighborhood score at its certified k. Cache ranks for all k one dataset at a time, release matrices between geometries. Use one worker and one thread, separate new outputs with sealed per-dataset records and independent verification. Monitor RAM, commit, paging, CPU, peak process memory, heap and storage. Stop safely on guard or counter failure. Estimate full cost from measured times by n before separate grid approval.
