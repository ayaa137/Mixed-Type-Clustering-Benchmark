# Five-repetition visual evaluation for Aya

The scenario is bench_s022 (composition E, 100 observations, three generating clusters, requested BarOmega 0.01, PiLow 1). The run reuses the verified r01 archive and fits r02 through r05. The visual seed is 20261119. UMAP uses 15 fitted neighbors and local fidelity uses k = 15.

- results/visual_fidelity_by_repetition.csv gives mean top-15 neighborhood preservation and Spearman correlation of pairwise distance ranks, both against mixed-type Gower geometry.
- results/visual_fidelity_summary.csv summarizes each embedding and metric across the five datasets with the sample standard deviation.
- results/paired_fidelity_differences.csv summarizes UMAP minus FAMD within datasets.
- results/visual_fidelity_and_ari.csv places the two visual methods alongside each of Aya's three clustering methods within each dataset. The 30 rows represent five independent repetitions. ARI measures agreement with the generating partition.
- results/visual_run.rds records coordinates, per-case diagnostics, settings, and input and archive provenance.

FAMD encodes the ordinal columns as nominal indicators. Gower uses their declared ordering with equal variable weights and is also UMAP's input geometry. True labels and predictions are kept out of fitting. The results are descriptive for this scenario.

The numerical commit and visual source hashes are in provenance.yml. The original numerical inventory and byte-verified ARI summary are included. The remaining indexed source artifacts are available on Aya's numerical branch. The archive metadata replaces local source roots with a placeholder. Archived coordinates and comparison values are preserved exactly. The canonical feature copies retain exact bytes and row order. The r01 canonical manifest and archived coordinates retain their original hashes. The focused integration suite passed 13 checks, including the retained r01 archive.

## Reproduce

From the publication repository root, restore the pinned project library with R 4.6.2, then run the command below. Choose a fresh output directory. The runner checks source hashes, validates the five-case plan and archive, and checks all ten visual results before writing outputs.

```powershell
$h = 'handoff/bench_s022_visual_for_aya_276372d7'
$env:R_LIBS = (Resolve-Path 'renv/library/windows/R-4.6/x86_64-w64-mingw32').Path
& 'C:/Program Files/R/R-4.6.2/bin/Rscript.exe' --vanilla "$h/run_visual_handoff.R" $h "$h/replay"
```
