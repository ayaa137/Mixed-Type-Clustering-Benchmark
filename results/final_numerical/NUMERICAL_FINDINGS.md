# Final numerical findings

## Benchmark scope

The simulation comprised 96 scenarios with 10 repetitions each, yielding 960
datasets and 2,880 successful clustering runs. Huang k-prototypes, Gower
k-prototypes, and Gower + PAM were evaluated on the same datasets. Adjusted
Rand Index (ARI) measures chance-adjusted agreement with the generating
partition. An ARI of 1 indicates identical partitions up to cluster numbering.

## Overall method performance

| Method | Mean ARI | SD | Median ARI | Mean runtime (s) | Median runtime (s) |
|---|---:|---:|---:|---:|---:|
| Huang k-prototypes | 0.3225 | 0.1962 | 0.2867 | 16.080 | 15.275 |
| Gower k-prototypes | 0.3694 | 0.2218 | 0.3245 | 13.006 | 11.505 |
| Gower + PAM | 0.3587 | 0.2153 | 0.3148 | 0.729 | 0.280 |

Gower k-prototypes had the highest overall mean ARI. Huang led most often,
with 376 outright dataset wins and 47 scenario wins. Gower k-prototypes had
305 outright dataset wins and 30 scenario wins. Gower + PAM had 235 outright
dataset wins and 19 scenario wins. The 44 dataset ties comprised 43 ties
between the Gower methods and one three-way tie. Ties use exact equality
of the saved numeric scores. The win-count table reports outright wins and
shared first places separately. Scenario winners use mean ARI over 10
repetitions. Among the 96 scenarios, 24 had a top-two gap of at most 0.01 ARI.

## Experimental factors

Average overlap showed the largest pooled contrast. Mean ARI across methods
was 0.489 at BarOmega 0.01 and 0.211 at 0.10. The corresponding within-method
gaps ranged from 0.252 for Huang to 0.295 for Gower k-prototypes. All three
methods also averaged higher ARI with K = 3, p = 3, and PiLow = 1. The
advantage for p = 3 ranged from 0.066 for Gower k-prototypes to 0.135 for
Huang. Means at n = 1,000 were about 0.012 to 0.014 higher than at n = 100
for each method.

Composition gave a different ordering by method. The pooled mean for O
was 0.420, ahead of C at 0.323 and E at 0.308. The O mean reflected strong
results from both Gower methods. Huang had the highest mean in C and E.

| Composition | Huang | Gower k-prototypes | Gower + PAM |
|---|---:|---:|---:|
| C, nominal nonnumeric features | 0.3571 | 0.3094 | 0.3019 |
| O, ordinal nonnumeric features | 0.2896 | 0.4964 | 0.4744 |
| E, equal nominal and ordinal split | 0.3208 | 0.3025 | 0.2999 |

## Accuracy-runtime trade-off

The ratio of mean runtimes relative to Gower + PAM was 22.1 for Huang and
17.8 for Gower k-prototypes. The ratios of medians were 54.6 and 41.1,
respectively. Runtime is elapsed fitting time from the saved runs. The
full benchmark used eight local R workers and reused five previously
timed datasets.

The mean paired ARI gap between Gower k-prototypes and Gower + PAM was
0.0107, with a median of 0.0000 and a middle 50% from −0.0184 to 0.0321.
Gower k-prototypes scored higher on 472 datasets, Gower + PAM on 381, and
the two tied on 107. Compared with Huang, mean paired gains were 0.0469
for Gower k-prototypes and 0.0362 for Gower + PAM, with median gains of
0.0097 and 0.0104.

## Scenario variability

Pooled scenario means ranged from 0.0817 (`bench_s072`) to 0.7256
(`bench_s042`). Each averages 30 scores across three methods and 10
repetitions. All 10 easiest scenarios had BarOmega 0.01, seven used ordinal
composition, and nine had PiLow = 1. All 10 hardest scenarios had BarOmega
0.10 and p = 9, and eight had K = 8. Their compositions were evenly split
between C and E. See the [scenario difficulty table](scenario_difficulty.csv)
for the full ranking.

## Main conclusions

Gower k-prototypes produced the highest mean ARI across this design.
Gower + PAM offered the lowest measured runtime and a close overall mean
ARI. Huang won the most scenarios and led on mean ARI in C and E.
The choice of method depends on the feature composition, the scoring
criterion, and the runtime budget.

## Limitations

The findings are simulation-specific and descriptive. No inferential
significance tests were performed. Pooled type-7 empirical quantiles,
right-closed bins, and infinite endpoints remain a project implementation
assumption. PiLow uses native MixSim weights and allocation, with realized
counts varying by dataset. Visualization quality is outside the scope of
these results. High numerical clustering accuracy does not guarantee a
faithful 2D representation. Integrate numerical and visual results using
the same dataset and observation IDs.

Run `Rscript scripts/11_analyze_full_benchmark.R` from the repository root
to reproduce the tables and figures from the four saved canonical summaries.
