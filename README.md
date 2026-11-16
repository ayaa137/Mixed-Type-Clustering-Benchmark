# Benchmarking Clustering and Visual Evaluation for Mixed-Type Data

## Team

- Aya Abdine
- Meriam El Askri

**Supervisor** — Prof. Adalbert F. X. Wilhelm

## Objective

Develop a reproducible benchmark for clustering and visual evaluation of mixed-type data. The project will primarily use R to reproduce the reference benchmark, compare clustering results through numerical evaluation, and investigate dimensionality reduction and visual evaluation.

## Current Status

Phase 2 – Benchmark reproduction: Pilot 001 implementation

Pilot 001 generation, validation, exploratory diagnostics, three clustering methods, and numerical evaluation using ARI are implemented.

## Pilot 001 validation run

Pilot 001 validates data generation before scaling to the full factorial benchmark.
It is the first validated pilot, not a complete reproduction of the paper or the
960-dataset benchmark. The generation script runs data generation and validation.

From the repository root, with the installed R packages `MixSim` and `yaml`, run:

```powershell
Rscript scripts/01_generate_pilot.R
```

The script reads `config/pilot_config.yml`, sets seed `20261119`, generates a
three-dimensional continuous Gaussian mixture with `MixSim::MixSim()`, samples
100 observations with `MixSim::simdataset()`, and transforms two columns into
nominal and ordinal factors. It validates dimensions, types, levels, missingness,
generating labels, overlap, balance, metadata, and identical same-seed regeneration
before writing:

- `data/simulated/pilot_001_features.csv`: 100 rows and only the three features
  `numeric_1`, `categorical_1`, `ordinal_1`; no labels or observation IDs.
- `data/simulated/pilot_001_labels.csv`: only `observation_id` and `true_cluster`.
  The ID is the corresponding feature CSV data row number (1-based).
- `data/simulated/pilot_001_metadata.yml`: configuration, package/R versions,
  RNG kinds, mixture parameters, achieved overlaps, counts, transformation
  boundaries, factor levels, and export schema.

CSV does not preserve R factor types. On reload, use the metadata's
`transformation.features` entries to restore the nominal factor and ordered
ordinal factor with their defined levels. Give later clustering only the feature
data; keep labels and generating metadata separate for validation/evaluation.

Methodological choices follow [Szepannek, Aschenbruck and Wilhelm (2025),
Section 4.2 and Table 2](https://doi.org/10.1007/s11634-024-00595-5):

- The overlap target maps to `BarOmega = 0.01` (average pairwise overlap).
  It controls the underlying continuous mixture; discretization need not preserve it.
- Balance maps to `PiLow = 1`, giving equal generating probabilities of 1/3.
  Assumption: retain native MixSim sample allocation rather than force equal
  observed counts; counts fluctuate and are printed. With the installed
  MixSim 1.1.8 the seed yields 34, 35, and 31 observations.
- Assumption: keep MixSim's default non-spherical, heterogeneous covariance
  settings, eccentricity cap 0.90, and mean range [0, 1]. Record them explicitly.
- Assumption: keep column 1 numeric without scaling; discretize column 2 into
  four unordered levels and column 3 into eight ordered levels using pooled
  empirical quantiles (R type 7), right-closed bins, and infinite endpoints.
  This implements equal-size levels as closely as integer counts allow:
  25 observations per nominal level and 12 or 13 per ordinal level.
  Duplicate quantile boundaries cause an informative error. No labels enter
  the transformation.
- Assumption: shuffle observations and labels together because MixSim returns
  observations grouped by generating component. Pin RNG kinds and record
  software versions; identical output is checked in the current R environment.

Run regression checks, including invalid-input rejection and CSV/YAML round trips:

```powershell
Rscript tests/test_pilot.R
```

## Pilot 001 exploratory sanity check

After generation, run from the repository root with `ggplot2` and `yaml` installed:

```powershell
Rscript scripts/02_pilot_sanity_check.R
```

The script loads the three existing pilot files, restores feature types from
metadata, and matches generating labels by observation ID in a separate
diagnostic data frame. It leaves the input CSV files unchanged. It prints
dimensions, classes, cluster counts, level frequencies, and numeric summaries.

Outputs are `numeric_by_cluster.png` (boxplots and individual observations),
`categorical_by_cluster.png`, and `ordinal_by_cluster.png` (level proportions
within each true cluster) in `results/figures/pilot_001/`. The compact table
`results/metrics/pilot_001_summary.csv` has one row per true cluster with its
sample size, numeric mean/SD/min/quartiles/max, and counts for all nominal and
ordinal levels, including zeros. Category proportions use each cluster's size
as denominator because realized cluster counts differ. Ordinal levels retain
their order and are not averaged as numeric measurements.

Assumption: label IDs refer to 1-based feature CSV data rows, following the
generation export contract. Unknown levels, missing values, invalid IDs, or
inconsistent schemas/counts stop the script. These plots are exploratory checks
of the generated data, not evaluations of clustering performance. No clustering
algorithm or full benchmark is implemented by this script.

## Pilot 001 clustering

Run from the repository root with `clustMixType`, `cluster`, and `yaml` installed.

```powershell
Rscript scripts/03_run_pilot_clustering.R
```

`R/clustering.R` provides `load_pilot_clustering_data()`,
`validate_clustering_features()`, `run_pilot_clustering_method()`, and
`run_pilot_clustering()`. The loader restores numeric, nominal, and ordered
feature types from metadata. The method interface accepts only the three
feature columns. Observation IDs follow feature CSV row numbers. The true-label
CSV is reserved for later evaluation and is never opened by this stage.

The installed documentation for `clustMixType::kproto()`, `cluster::daisy()`,
and `cluster::pam()` was inspected before implementation. Pilot choices are
recorded explicitly in the saved metadata and code comments.

- Huang k-prototypes uses `type = "huang"`, `k = 3`, `nstart = 20`,
  `iter.max = 100`, `init = NULL`, and `lambda = NULL` for automatic weighting.
  The fitted lambda is recorded. The ordered factor is retained in the feature
  data, and Huang treats it as nominal using simple matching.
- Gower k-prototypes uses `type = "gower"` with the same K, starts, iteration
  cap, and initialization. `lambda = c(1, 1, 1)` gives equal feature weights.
  The package uses range-normalized numeric distances and empirical ordinal
  ranks, including average ranks for tied levels.
- Gower + PAM uses `daisy(metric = "gower", weights = c(1, 1, 1))` followed by
  `pam(k = 3, diss = TRUE, variant = "original", medoids = NULL,
  do.swap = TRUE, cluster.only = TRUE)`. PAM uses deterministic BUILD + SWAP.
  Daisy uses ordered level scores, which can differ from k-prototypes'
  empirical rank treatment when category frequencies differ.

Assumption: 20 starts is a pilot setting for reducing initialization sensitivity,
with minimum-objective selection handled by the package. Each k-prototypes run
resets seed `20261119` and the recorded RNG kinds. The numeric feature keeps its
simulated scale for Huang. Gower methods apply their native range normalization.
Both k-prototypes calls use `na.rm = "no"`, `keep.data = FALSE`, and
`verbose = FALSE`, following explicit validation that every value is observed.

Outputs are `results/runs/pilot_001_cluster_assignments.csv` with columns
`observation_id`, `huang_cluster`, `gower_kproto_cluster`, and
`gower_pam_cluster`, plus `results/runs/pilot_001_clustering_metadata.yml`.
Metadata records per-method elapsed seconds, seed, parameters, effective lambda,
package versions, warnings, messages, errors, and success/failure status.
Timing includes package loading and, for PAM, dissimilarity computation, so
first-load overhead affects these pilot timings. Cluster IDs are method-specific.

A failed method produces `NA` assignments while the remaining methods run.
The script saves all results before returning an error exit status if any method
failed. Reduced cluster counts are treated as failure. Lack of reported
convergence in the selected k-prototypes fit is recorded as a warning.

```powershell
Rscript tests/test_pilot_clustering.R
```

This check covers label-column rejection, feature restoration, reproducible
assignments, failure recording, and the exported CSV/YAML structure.

## Pilot 001 numerical evaluation

From the repository root with `mclust` and `yaml` installed, run:

```powershell
Rscript scripts/04_evaluate_pilot_clustering.R
```

The evaluation module loads the separate true labels and saved predictions,
requires exactly one occurrence of observation IDs 1 through 100 in both files,
and matches predictions to labels by ID. CSV row order may differ. ARI uses
`mclust::adjustedRandIndex()` on all observations with the original cluster
numbers. It is invariant to permutations of those cluster numbers.

The script prints a descending ARI ranking and writes
`results/metrics/pilot_001_clustering_metrics.csv` with method, ARI, saved
clustering runtime, status, warnings, and errors. It also writes
`results/metrics/pilot_001_evaluation_metadata.yml` with the metric definition,
implementation/version, input paths and hashes, observation count, successful
methods, and diagnostic records. Failed clustering runs have `NA` ARI. Incomplete
predictions from a recorded successful run cause an evaluation failure without
dropping rows. Evaluation failures are saved before the script returns an error.
Runtimes are copied from clustering metadata and inherit its timing scope.

Run evaluation regression checks with:

```powershell
Rscript tests/test_pilot_metrics.R
```

## Main pipeline

Synthetic data generation → Clustering → Numerical evaluation → Dimensionality reduction → Visual evaluation → Comparative analysis

## Project structure

- `config/` holds the pilot scenario and reference benchmark factors.
- `R/` holds implemented pilot generation, validation, clustering, and ARI functions, plus a placeholder for visualization.
- `scripts/` holds the ordered workflow entry points. Run these scripts from the repository root so their relative source paths resolve correctly.
- `data/simulated/` will hold synthetic datasets.
- `results/metrics/`, `results/runs/`, and `results/figures/` will hold evaluation metrics, run outputs, and figures.
- `docs/methodology/` will hold methodology notes.
- `tests/` will hold future tests.
