# Capstone numerical and visual comparison

This comparison covers five independent repetitions of bench_s022. Each dataset has 100 observations, nine mixed-type features, and three generating clusters. Composition E includes one numeric, four nominal, and four ordinal features. PiLow = 1 gives equal generating probabilities. The requested BarOmega of 0.01 refers to the underlying continuous Gaussian mixture.

## Results

| Measure | Method | Mean | Sample SD |
|---|---|---:|---:|
| ARI | Huang k-prototypes | 0.434 | 0.137 |
| ARI | Gower k-prototypes | 0.474 | 0.157 |
| ARI | Gower PAM | 0.372 | 0.113 |
| Local fidelity | FAMD | 0.428 | 0.046 |
| Local fidelity | Gower-UMAP | 0.619 | 0.028 |
| Global fidelity | FAMD | 0.587 | 0.102 |
| Global fidelity | Gower-UMAP | 0.597 | 0.093 |

- [Five-repetition comparison](results/five_repetition_comparison.csv) has one row per dataset. [Descriptive summary](results/descriptive_summary.csv) reports the mean and sample SD across those five rows.
- [Paired fidelity figure](figures/paired_fidelity.png) shows higher top-15 neighborhood preservation for Gower-UMAP in all five repetitions. Its global rank agreement was higher in three of five.
- [Two-case overlay figure](figures/case_overlays.png) uses the same saved Gower-UMAP coordinates across panels within each case. In r02, Gower k-prototypes scored ARI 0.694 and Gower PAM scored 0.216, the largest ARI spread across the five datasets. UMAP led on local fidelity while FAMD led on global fidelity in that case. In r04, UMAP led on both fidelity measures and Huang had the highest ARI at 0.546. Cluster numbers, colors, and shapes identify partitions within panels.

## Methods and provenance

The table uses Meriam's validated [joint CSV](../../handoff/bench_s022_visual_for_aya_276372d7/results/visual_fidelity_and_ari.csv). Its 30 rows contain two embeddings and three clustering methods for each dataset. The comparison keeps each ARI and each fidelity metric once per dataset. The overlay uses Meriam's saved coordinates and Aya's saved truth and predicted assignments, matched by dataset and observation ID. Each layer has IDs 1 through 100. No experiments were rerun.

- Aya's [numerical handoff](../../handoff/bench_s022_numerical/HANDOFF_README.md) is pinned to `ce86ea2a0cf31b0c330fd9750b9c86ffe9defa2b`. Generation seeds are 20262201 through 20262205. Both k-prototypes methods use seeds 20362201 through 20362205. PAM is deterministic.
- Meriam's [visual handoff](../../handoff/bench_s022_visual_for_aya_276372d7/README.md) is pinned to `0975e05cec09b7d7155522d5863a4f7a47bd87df`. The visual run reused the verified r01 archive and used seed 20261119 and 15 fitted neighbors for Gower-UMAP. The two handoff trees match the source commits. Aya's 42 inventory hashes are defined on the original CRLF export bytes.
- ARI measures chance-adjusted agreement with generating truth. Local fidelity measures the mean fraction of the 15 nearest Gower neighbors retained in the embedding. Global fidelity is Spearman agreement between pairwise Gower and embedding distance ranks.

## Limits of interpretation

The independent unit is the simulated dataset. These five repetitions support descriptive comparisons for one scenario. The two case overlays illustrate how different partitions can occupy the same layout. Visual separation alone gives no estimate of truth recovery. Gower distance is both the fidelity reference and UMAP's input. FAMD encodes ordinal levels as nominal indicators, while the Gower reference uses their declared order. The handoffs record simulation and clustering choices pending methodological confirmation.
