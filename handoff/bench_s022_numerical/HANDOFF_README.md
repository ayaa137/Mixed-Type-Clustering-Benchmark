# Numerical handoff for visual evaluation

`bench_s022` uses three generating clusters, 100 observations, nine features,
composition E, requested BarOmega of 0.01, and PiLow of 1. BarOmega applies to
the continuous Gaussian mixture. PiLow of 1 gives equal generating probabilities.
Realized cluster counts are recorded in each generation metadata file.

| Dataset ID | Repetition | Generation seed | K-prototypes seed |
|---|---:|---:|---:|
| `bench_s022_r01` | 1 | 20262201 | 20362201 |
| `bench_s022_r02` | 2 | 20262202 | 20362202 |
| `bench_s022_r03` | 3 | 20262203 | 20362203 |
| `bench_s022_r04` | 4 | 20262204 | 20362204 |
| `bench_s022_r05` | 5 | 20262205 | 20362205 |

### Feature schema and observation IDs

| Columns | Type | Levels |
|---|---|---|
| `numeric_1` | Numeric | Continuous simulated scale |
| `categorical_1` through `categorical_4` | Unordered factors | `cat_1` through `cat_4` |
| `ordinal_1` through `ordinal_4` | Ordered factors | `ord_1` through `ord_8` |

Read the CSVs relative to this directory. Use `transformation.features` in
the generation YAML to restore factor levels and ordering before computing a
mixed-type visualization. Feature rows have implicit observation IDs 1–100
in file order. Carry these IDs through filtering or reordering and join overlays
using the matching dataset ID and `observation_id`.

**Use generating labels only for evaluation and visual overlays.** Fit
unsupervised methods and embeddings using the feature columns alone.

### Files

Each file listed below begins with the full dataset ID and an underscore.
The directory structure preserves paths recorded in the original provenance.

| Directory | Filename suffix | Contents |
|---|---|---|
| `data/simulated/` | `features.csv` | Feature rows |
| `data/simulated/` | `labels.csv` | `observation_id` and `true_cluster` |
| `data/simulated/` | `metadata.yml` | Generation settings, factor schema, boundaries, and counts |
| `data/simulated/` | `manifest.csv` | Generation artifact paths and SHA-256 hashes |
| `results/runs/` | `cluster_assignments.csv` | Dataset and observation IDs plus the three predicted cluster columns |
| `results/runs/` | `clustering_metadata.yml` | Fit settings, runtimes, status, and input provenance |
| `results/metrics/` | `clustering_metrics.csv` | ARI and clustering runtime per method |
| `results/metrics/` | `evaluation_metadata.yml` | Evaluation alignment, software, and input provenance |

`bench_s022_numerical_summary.csv` is the validated five-repetition results
table copied from `results/metrics/bench_s022_five_rep_summary.csv`.
`bench_s022_method_summary.csv` contains the validated method-level descriptive
statistics, including sample standard deviations. In `handoff_manifest.csv`,
the two scenario-level summary rows have an empty repetition field and use
`bench_s022` as their scope. Each manifest path is relative to this directory.

### Methods and interpretation

- `huang_cluster` is Huang k-prototypes with automatic lambda and nominal
  simple matching for ordered factors.
- `gower_kproto_cluster` is Gower k-prototypes with equal variable weights
  and range-normalized empirical ranks, averaging ties for ordered factors.
- `gower_pam_cluster` is PAM on equally weighted `cluster::daisy` Gower
  dissimilarities, using range-normalized ordered level codes.

Adjusted Rand Index (ARI) measures chance-adjusted agreement with the generating
partition. A value of 1 indicates identical partitions up to cluster numbering.
The expected value under the fixed-marginal random-partition model is 0, and
negative values are possible. Color keys should distinguish generating labels
from each individual method's predicted cluster numbers.

Professor Wilhelm's confirmation is pending for pooled type-7 empirical quantiles
with right-closed bins and infinite outer boundaries, the carried-forward MixSim
settings and native allocation, and the method-specific ordinal, weighting, and
initialization choices. The five-repetition aggregate is descriptive. The planned
PiLow of 0.05 also requires methodological confirmation.
