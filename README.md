# Benchmarking Clustering and Visual Evaluation for Mixed-Type Data

## Team

- Aya Abdine
- Meriam El Askri

**Supervisor** — Prof. Adalbert F. X. Wilhelm

## Objective

Develop a reproducible benchmark for clustering and visual evaluation of mixed-type data. The project will primarily use R to reproduce the reference benchmark, compare clustering results through numerical evaluation, and investigate dimensionality reduction and visual evaluation.

## Current Status

Phase 2 – Benchmark reproduction: Pilot 001 implementation

Pilot 001 generation and validation are implemented. Clustering and evaluation modules remain placeholders.

## Pilot 001 validation run

Pilot 001 validates data generation before scaling to the full factorial benchmark.
It is the first validated pilot, not a complete reproduction of the paper or the
960-dataset benchmark. No clustering or evaluation algorithms run at this stage.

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

## Main pipeline

Synthetic data generation → Clustering → Numerical evaluation → Dimensionality reduction → Visual evaluation → Comparative analysis

## Project structure

- `config/` holds the pilot scenario and reference benchmark factors.
- `R/` holds implemented pilot generation and validation functions, plus placeholders for clustering, metrics, and visualization.
- `scripts/` holds the ordered workflow entry points. Run these scripts from the repository root so their relative source paths resolve correctly.
- `data/simulated/` will hold synthetic datasets.
- `results/metrics/`, `results/runs/`, and `results/figures/` will hold evaluation metrics, run outputs, and figures.
- `docs/methodology/` will hold methodology notes.
- `tests/` will hold future tests.
