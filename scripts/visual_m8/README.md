# M8 | Visual fidelity screening and comparative case studies

This collection reproduces the M8.1 benchmark screen, M8.2 registered case studies and M8.3 synthesis from certified external evidence. Each stage has its own protocol. The unit is a generated dataset with paired maps. The 14 selected cases illustrate specific patterns and cannot estimate prevalence. Labels enter evaluation and display only. No script needs to generate data, fit embeddings or join numerical clustering outcomes.

## Environment

Run from the root of the approved Windows visual worktree. The verified dependency baseline is commit cb3a923748403c79d298a143ec482d324d3d0c05. Keep its frozen R sources, configuration, lockfile, visual_m63_check.py and both visual supervisors intact. See the [portable replay guide](../../docs/visual_replay.md) for RS_EXE, R_LIBS_USER and VISUAL_EVIDENCE_ROOT. The preflight requires the registered R executable and Windows performance counters. It checks canonical configuration and source identities even during reporting.

Preparation used Python 3.11.3, NumPy 2.4.3, Matplotlib 3.10.8, Pillow 11.3.0 and psutil 7.2.2. Rendering expects Quarto's Pandoc under ProgramFiles. Use Python with assertions enabled and -B. Keep a single worker and the existing thread limits. Run only one command at a time. Stop if a command fails or a guard intervenes. A STOP file in the active replay directory requests interruption at a guard check. Never restart automatically.

## External evidence

Retain the original directory names alongside the worktree. Verify each archive against its original SHA-256 manifest before using it. A manifest entry is a digest, two spaces and a relative filename. Resolve entries relative to the manifest directory except for VisualReport-M63-final, whose base is the common parent.

- M81 uses CanonicalProduction/v2, VisualAnalysis-M6-final, VisualAnalysis-M63-final, VisualReport-M63-final and VisualAnalysis-M7-consolidated. M81/common.py pins the four analytical manifests, including AUDIT_SHA256SUMS for M6.3. Preserve all referenced files.
- M82 also requires the accepted VisualAnalysis-M81 collection, canonical dataset folders, VisualProduction/production and VisualDiagnostics-M63-production/completed. Preserve coordinate, provenance, checkpoint inventory and seal files. The report reads the archived M81 stylesheet.
- M83 reads both complete certified VisualAnalysis-M81 and VisualAnalysis-M82 archives, including their original logs, reports and historical files covered by SHA256SUMS. M83/evidence.py pins both manifests. No existing M83 outputs are required.

The scripts are archive-dependent. A fresh replay does not replace a certified input archive. Downstream stages deliberately read the original registered evidence. Never rename replay outputs to satisfy a manifest check or change a pinned digest.

## Release-only and case replay

For the isolated M81 release check and nested M82 replay, use the [preparation procedure](../../docs/visual_replay.md). The full screening workflow below has different prerequisites. The certified M82 report and subsequent portability revision differ in their setup paragraph.

## Original full replay order

Create three new empty directories alongside the worktree named M81-replay, M82-replay and M83-replay. If a name exists, choose another unused name throughout. Copy the contents of the corresponding source subdirectory into each. Do not execute scripts in the repository or in an archive. Keep the worktree root as the current directory because the scripts import the existing repository modules from scripts and derive their output location from their own file.

For each filename below use the command pattern `python -B ../M81-replay/screen.py`, substituting the appropriate replay directory and script. Wait for successful completion before continuing.

| Directory | Execution order |
|---|---|
| M81-replay | screen.py, aggregate.py, selection.py, verify.py, reference.py, figures.py, publication.py, release.py |
| M82-replay | sources.py, analysis.py, figures.py, report.py, certify.py |
| M83-replay | evidence.py, synthesis.py, check.py |

Keep common.py and print.css beside the M81 scripts. The aggregate stage retains the historical profiles resource log name. Selection records the empty reverse-disagreement slot without substituting a case. Use a case-sensitive CSV reader for scenarios.csv or use scenarios_portable.csv after release. M81 verifies classifications and rendered reports. M82 and M83 generate local manifests. Compare scientific tables, identities and verifier results. Timestamps, resource logs, document metadata and archive hashes may differ.

## Source provenance at the M8 publication baseline

All three protocols retain their original bytes. The local Git attributes preserve LF except for the certified CRLF aggregate.py, which is stored without conversion. The following two adjustments describe the original publication only. Consult the current correction inventory for subsequent changes. Neither affects scientific calculations.

- M81/release.py omits the two lines that read the superseded profiles.py and attempt to recreate the already supplied aggregate.py. Portable table generation and document checks are unchanged.
- M82/report.py replaces the obsolete verify.py filename in the generated reproduction paragraph with certify.py. The original report archive remains authoritative.

| File | Certified SHA-256 | Replay SHA-256 |
|---|---|---|
| M81/release.py | e16cd9f122d1dccd6860e1021a6b369f837a24a49911f20b89e146018549f997 | 5635dc9ff9a60268493008162993454d93663ad968880c4ea92513b1dd0026cd |
| M82/report.py | c2ea061aeec87a9fe46f10db78dc2f85363bf7e22a499bbcf7ca9b8a73f2757c | de766fc8ab65f2c59ad0f3abdcc05c96153739f9ceeead51a5f9e8f1ac440330 |
