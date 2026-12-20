# Visual fidelity and embedding robustness

This directory preserves source for M7.2, M7.3A, M7.3B and the M7.4 synthesis. M7.1 is an audit documented in M74/M7.md. The original verified evidence is external. Treat repository files as templates. Scripts locate outputs beside themselves. Never run these scripts in the repository or over a completed evidence directory.

## Environment

Use the approved visual worktree as the process working directory, with the tracked M4 and M6 scripts at e94440c993f263da8e23d19365b3dacd8eead3aa. Use Windows, R 4.6.2 and the library matching renv.lock. Set RS_EXE to the Rscript executable and R_LIBS_USER to the existing locked library. This replaces reliance on the historical local supervisor notes referenced by the source reports.

The audited environment uses Python 3.11.3, NumPy 2.4.3, psutil 7.2.2, Matplotlib 3.10.8 and Pillow 11.3.0. Quarto must supply Pandoc in its standard Windows installation. Use python -B without optimization. Keep one worker and the certified thread, memory, paging and disk limits. Do not retry safety stops automatically.

## Evidence and workflow

Supply the original sibling directories CanonicalProduction, VisualProduction, VisualAnalysis-M6-final, VisualAnalysis-M63-final, VisualReport-M63-final, VisualAnalysis-M72, VisualAnalysis-M73A and VisualAnalysis-M73B as required by each stage. The approved hash checks require the exact historical evidence, including supporting logs. Set M7_ARCHIVES to the directory containing both original numerical evidence archives. M74/sources.py requires that variable and omits the original workstation search fallback.

For report-only reproduction use the [portable replay guide](../../docs/visual_replay.md) and [M74 documentation](M74/README.md). Stage the report template with the preparation tool before reconciliation. Rendered reports, scientific outputs and source evidence remain outside Git. The original source SHA-256 for M74/sources.py is ed17d0f40db7eaecf03855bdb2986aa30344b30a6ee596d24b000f2d06ef3101.

For separately authorized reproduction use fresh external sibling directories and retain all source fingerprints. M72 uses analysis.py pilot, then analysis.py full, replay.py, figures.py and report.py. Supply only the four Python files and protocol.md. Compare the generated full_rng.txt to the registered digest. Never change draw call boundaries.

For M73A use the design.R procedure in certification.md. The supervisor register command is obsolete. Do not prepopulate generated CSV or JSON files. Validate their bytes against the certified copies. The pilot freeze also refers to expected.csv generated from the original supervised table. Verification expects the certified subdirectory beneath the verification script.

M73B/production.py is historical fitting code. M73B/final_report.py documents the separate saved-coordinate analysis workflow. Keep the original M73A evidence for validation. bootstrap.json and certified.json are reference records, not startup inputs for a new run. Do not initiate fits as part of report reproduction.
