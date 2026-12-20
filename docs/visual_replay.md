# Portable visual replay on Windows

## Scope and trust boundary

Use the approved visual worktree as the process working directory. The source baseline for these proposed changes is 1b5741955965b20bbaf102be13ba6007074ede17. Keep the approved branch, configuration, scientific sources and manifests intact. Verify the patch inventory before use. The paths in these instructions assume approved installation of the proposed files. For an external review, prefix only the preparation and test script paths with the absolute candidate tree. Keep the working directory unchanged.

These procedures read certified outputs. No generation, production launch, parameter search or joint analysis is required. Start each command separately under the certified single-worker resource monitor. Stop on a nonzero exit, invalid identity or missing counter. Never retry a safety stop automatically. Require at least 1,024 MiB available RAM, more than 22 GiB free disk and the unchanged CPU, commit and paging checks. Use an unused external directory on the monitored volume with ample space, outside all repositories, archives and completed runs.

## Process environment

Use Python 3.11.3 with assertions enabled and -B, R 4.6.2 with the approved renv.lock library, Quarto Pandoc and Windows counters. The tested Python environment used NumPy 2.4.3, psutil 7.2.2, Matplotlib 3.10.8, Pillow 11.3.0, pandas 3.0.1 and PyYAML 6.0.3. Assign these session values in PowerShell. All paths are supplied by the operator. They are never inferred from personal folders.

    $env:RS_EXE = (Resolve-Path (Read-Host 'Rscript executable')).Path
    $env:R_LIBS_USER = (Resolve-Path (Read-Host 'Locked library')).Path
    $env:VISUAL_EVIDENCE_ROOT = (Resolve-Path (Read-Host 'Parent of certified analysis folders')).Path
    $env:M7_ARCHIVES = (Resolve-Path (Read-Host 'Parent of both numerical ZIPs for M74')).Path
    $qa = (Resolve-Path (Read-Host 'Existing empty external scratch parent')).Path
    $env:LC_ALL = 'C'
    $env:OMP_NUM_THREADS = '1'
    $env:OPENBLAS_NUM_THREADS = '1'
    $env:MKL_NUM_THREADS = '1'
    $env:NUMEXPR_NUM_THREADS = '1'
    $env:BLIS_NUM_THREADS = '1'
    if ($env:VISUAL_PRODUCTION_APPROVED) { throw 'Production must remain disabled' }

Keep temporary files and Matplotlib caches under scratch. Verify the original manifests and all stage inputs with the approved audit before preparing any replay. The preparer performs targeted checks and does not replace full archive verification.

## Directory contracts

The destination can be nested. M74 and M82 read VISUAL_EVIDENCE_ROOT instead of inferring the archive parent from the output path. Direct invocations without that variable retain the older sibling convention. The preparer requires an explicit root. M81 release consumes staged local copies. Do not mix the following report-only setup with the separate full M81 pipeline.

The frozen supervisor and checkpoint checker still use the worktree parent for CanonicalProduction, VisualProduction and VisualAnalysis-M6-final. Do not move those directories. For M82 retain their original identities and the corresponding VisualDiagnostics-M63-production and VisualAnalysis-M81 under the configured evidence root. Keep the certified M81 print.css. For M74 retain VisualAnalysis-M6-final, VisualAnalysis-M63-final, VisualReport-M63-final, VisualAnalysis-M72, VisualAnalysis-M73A and VisualAnalysis-M73B under that root. Keep the three original M6 final Python scripts there for the parent-relative report manifest. Other workflows retain their documented sibling layouts. This proposal does not remove all layout dependencies.

## Report replay order

Each command below represents a separate monitored job. Check its exit code before continuing. Use a new destination each time. Do not run templates in the repository or certified archives.

### M74

Set M7_ARCHIVES to the directory containing Meriam-M5.1.zip and Meriam-V2.zip. Archives are required only for this stage. The source check verifies the immutable digests and member lists. The preparer converts five figure captions into the certified Markdown references, checks the entire Markdown fingerprint and stages seven files. Reconciliation supplies the figures before publication.

    python -B scripts/prepare_visual_replay.py M74 "$qa/M74"
    python -B "$qa/M74/sources.py"
    python -B "$qa/M74/reconcile.py"
    python -B "$qa/M74/publish.py"
    python -B "$qa/M74/verify.py"

### M81 release only

The pinned VisualAnalysis-M81 manifest must cover cases.csv, factors.csv, scenarios.csv, screens.csv, verified.csv, M81.md, M81.html and M81.docx. Also supply PNG and PDF versions of threshold_effects, membership_changes, repetitions and paired_fidelity. All 16 files are checked and copied. Do not prepopulate scenarios_portable.csv or resource logs.

    python -B scripts/prepare_visual_replay.py M81 "$qa/M81"
    python -B "$qa/M81/release.py"

### M82

The registered 14 cases require the canonical data, saved coordinates, checkpoint inventory, seals, M81 case records and stylesheet. The accepted report archive contains earlier verification names. Use only certify.py after report.py.

    python -B scripts/prepare_visual_replay.py M82 "$qa/M82"
    python -B "$qa/M82/sources.py"
    python -B "$qa/M82/analysis.py"
    python -B "$qa/M82/figures.py"
    python -B "$qa/M82/report.py"
    python -B "$qa/M82/certify.py"

## Validation and fitting are separate

The read-only test validates two registered checkpoints and rejects incorrect keys. Its first argument contains the canonical v2 folder. Its second points directly to the primary production dataset folders.

    & $env:RS_EXE --vanilla tests/visual_evaluation/integration/test_visual_v2_no_fit.R ../CanonicalProduction ../VisualProduction/production

The separate fixture suite runs 15 small fits and negative controls. It requires the RC1 fixture handoff. Never treat its outputs as scientific estimates. Only after explicit authorization, set VISUAL_FIXTURE_FITS to approved for that subprocess alone. The flag is not an authorization mechanism for actual production.

    & $env:RS_EXE --vanilla tests/visual_evaluation/integration/test_visual_v2.R ../VisualHandoff-rc1

The pilot CLI can also fit data. Never omit explicit dataset IDs in a bounded test. Use one registered ID per fresh R process with fresh preflight and an unused external output. Confirm the checkpoint before any planned resume check. Compare coordinate hashes and all score fields except the mode identifier with the corresponding production record. Pilot and production keys must remain distinct. Do not promote pilot results.
