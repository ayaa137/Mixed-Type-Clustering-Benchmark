# Benchmarking Clustering and Visual Evaluation for Mixed-Type Data

## Team

- Aya Abdine
- Meriam El Askri

**Supervisor** — Prof. Adalbert F. X. Wilhelm

## Objective

Develop a reproducible benchmark for clustering and visual evaluation of mixed-type data. The project will primarily use R to reproduce the reference benchmark, compare clustering results through numerical evaluation, and investigate dimensionality reduction and visual evaluation.

## Numerical status

The validated V2 release covers 240 scenarios, 2,400 datasets and 7,200 clustering fits. M9 numerical and visual integration is complete. Native PiLow = 0.05 approval remains unresolved. The joint analysis is exploratory.

See the [numerical publication guide](publication/README.md) for portable source copies, aggregate results, environment pins and reproduction instructions. The protected scientific inputs are distributed separately.

The [M10 stability supplement](publication/M10/README.md) covers 24 selected balanced datasets only. It reports repeatability across initializations separately from accuracy.

## Historical V1 material

The following pilot and S022 instructions describe earlier work. Keep these records separate from V2.

## Benchmark scenario bench_s022

The validated r01–r05 bundles are already present. From the repository root, use
the shared renv environment to check their saved results:

```powershell
Rscript tests/test_benchmark_generation.R
```

The historical registry `config/benchmark_scenarios.csv` records seeds 20262201
through 20262205 for repetitions 1 through 5.

Each bundle in `data/simulated/` uses its own prefix from `bench_s022_r01_`
through `bench_s022_r05_`.
`features.csv` contains 100 rows and nine variables. `labels.csv` contains
`observation_id` and `true_cluster`, where each ID gives the 1-based row of the
feature CSV. Use `metadata.yml` to restore factor levels and ordering. The
`manifest.csv` records SHA-256 hashes for those three files.

Composition E keeps continuous column 1 as `numeric_1`, maps columns 2–5 to four
nominal factors with four levels each, and maps columns 6–9 to four ordered
factors with eight levels each. Pooled type-7 empirical quantiles with right-closed
bins and infinite outer boundaries are an **implementation assumption pending
methodological confirmation**. Feature transformations use only the continuous
values. MixSim applies the BarOmega target to the continuous mixture. PiLow = 1
sets equal generating probabilities, and native sampling determines realized
cluster counts. The remaining MixSim settings and joint row shuffle follow the
Pilot 001 implementation.

### Clustering and numerical evaluation

```powershell
Rscript tests/test_benchmark_clustering.R
Rscript tests/test_benchmark_metrics.R
```

The clustering and evaluation runners accept a single dataset ID.
Clustering verifies the feature and metadata SHA-256 hashes, restores factor
types, and writes assignments and run metadata under `results/runs/`.
Observation IDs are the 1-based feature CSV row numbers. Evaluation verifies
the dataset and assignment hashes, matches true labels and assignments by ID,
and writes Adjusted Rand Index scores and provenance under `results/metrics/`.

Huang k-prototypes uses nominal simple matching for ordered factors and
automatic lambda. Gower k-prototypes uses range-normalized empirical ranks
with average ranks for ties and equal variable weights. Gower + PAM uses
`daisy` with range-normalized ordered level codes and equal variable weights,
followed by deterministic BUILD + SWAP. Both k-prototypes methods use 20
starts and a 100-iteration limit, with the seed reset to the generation seed
plus 100000 for each fit. Evaluation copies the measured clustering runtimes.

Once all five repetitions pass, run `Rscript scripts/08_summarize_benchmark.R`.
It writes `bench_s022_five_rep_summary.csv` and `bench_s022_method_summary.csv`
under `results/metrics/`. The method summary reports descriptive statistics
across the five independent repetitions, using sample standard deviations.
ARI summaries use successful evaluations. Runtime summaries use all attempts.

### Full benchmark plan

Run `Rscript scripts/09_build_benchmark_registry.R` to build the 96-scenario
registry and the 960-row run plan under `config/`. Run
`Rscript tests/test_benchmark_registry.R` to verify both tables. This step only
writes planning tables.

Scenario IDs run from `bench_s001` through `bench_s096`. The ordered factors are
K (3, 8), n (100, 1000), p (3, 9), composition (C, O, E), BarOmega (0.01, 0.1),
and PiLow (0.05, 1), with PiLow varying fastest. This order agrees with the
existing `bench_s022` definition and the fixture IDs in the visualization tests
and demo. Dataset IDs append `_r01` through `_r10`. The generation seed is
`20260000 + 100 * scenario_number + repetition`, preserving the five validated
`bench_s022` seeds and assigning `20262206` through `20262210` to its five
additional planned repetitions.

Each composition has one numeric feature. The remaining columns follow the
allocation in the reference paper. Nominal variables use four levels. Ordinal
variables use eight ordered levels. Pooled empirical type-7 quantiles with
right-closed bins and infinite outer endpoints are a project implementation
assumption for producing approximately equal-sized levels.
[Reference paper, Section 4.2](https://link.springer.com/article/10.1007/s11634-024-00595-5)

| Composition | Nominal at p = 3 / 9 | Ordinal at p = 3 / 9 |
|---|---:|---:|
| C | 2 / 8 | 0 / 0 |
| O | 0 / 0 | 2 / 8 |
| E | 1 / 4 | 1 / 4 |

The registry marks all 96 scenarios and 960 instances ready for generation
using native MixSim. The generator passes `PiLow` explicitly, records the
returned generating probabilities, and gives them to `simdataset` for native
sample allocation. With `PiLow = 1`, MixSim uses equal generating probabilities.
In local MixSim 1.1.8 tests, `PiLow = 0.05` produces unequal probabilities above
the requested lower bound. The benchmark uses those returned probabilities and
records the realized finite-sample cluster sizes. The reference paper describes
one small cluster and equal remaining sizes.
[MixSim package documentation](https://cran.csiro.au/web/packages/MixSim/refman/MixSim.html)

The generation runner reads the full run plan and writes one selected dataset.
It stops if the destination already contains any of that dataset's generation
files. To generate a noncanonical example and run the smoke matrix:

```powershell
$benchmarkSmokeRoot = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString("N"))
Rscript scripts/05_generate_benchmark.R bench_s087 1 $benchmarkSmokeRoot
Rscript tests/test_benchmark_generation_smoke.R
```

### End-to-end numerical benchmark

Run `Rscript tests/test_benchmark_end_to_end.R` as a gate before the canonical
run. It tests representative C, O, and E datasets in temporary directories and
replays all three fits without the label files. After it passes, run
`Rscript scripts/10_run_full_benchmark.R [workers]`. The optional argument is
the number of local R worker processes. Keep a single coordinator running at
a time. Reported runtimes are elapsed fitting times under that worker load.

The runner validates artifacts against their expected inputs and the run plan
before reuse. It verifies the five protected `bench_s022` bundles in place.
New stages publish their complete files without replacing existing files.
The checkpoint at `results/runs/full_benchmark_checkpoint.csv` is updated after
each worker batch. Reissue the same command to resume. It verifies actual files
even when the checkpoint is stale, fills missing files when existing content
agrees, and records invalid or mismatched artifacts for inspection.

The run, method, factor, and scenario summaries and validation report are written
under `results/metrics/` with the `full_benchmark_` prefix. ARI statistics use
successful evaluations. Runtime statistics use fits with a recorded runtime,
including failures. Standard deviations are sample standard deviations.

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
