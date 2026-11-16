# Benchmarking Clustering and Visual Evaluation for Mixed-Type Data

## Team

- Aya Abdine
- Meriam El Askri

**Supervisor** — Prof. Adalbert F. X. Wilhelm

## Objective

Develop a reproducible benchmark for clustering and visual evaluation of mixed-type data. The project will primarily use R to reproduce the reference benchmark, compare clustering results through numerical evaluation, and investigate dimensionality reduction and visual evaluation.

## Current project phase

**Phase 1 – Setup and benchmark reproduction**

The repository currently contains the project structure, reference benchmark factors, a pilot configuration, and placeholder R modules and workflow scripts.

## Main pipeline

Synthetic data generation → Clustering → Numerical evaluation → Dimensionality reduction → Visual evaluation → Comparative analysis

## Project structure

- `config/` holds the pilot scenario and reference benchmark factors.
- `R/` holds the future data generation, validation, clustering, metrics, and visualization functions.
- `scripts/` holds the ordered workflow entry points. Run these scripts from the repository root so their relative source paths resolve correctly.
- `data/simulated/` will hold synthetic datasets.
- `results/metrics/`, `results/runs/`, and `results/figures/` will hold evaluation metrics, run outputs, and figures.
- `docs/methodology/` will hold methodology notes.
- `tests/` will hold future tests.
