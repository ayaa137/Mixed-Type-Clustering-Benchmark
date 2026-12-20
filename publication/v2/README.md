# Numerical V2 | 2.0.0-rc1

The validated numerical release covers 240 scenarios, 2,400 datasets and 7,200 fits. The three methods are Huang k-prototypes, Gower k-prototypes and Gower PAM. The ten pilot draws are included once. The historical production-closed wording recorded the design decision at the time. **Team approval of native MixSim PiLow = 0.05 remains unresolved.** Completed computations do not document approval. Leave the launch gate closed pending a recorded decision. Changing allocation requires a new version and validation.

## Environment and inputs

Use the repository's existing R 4.6.2 lockfile and bootstrap files. For an authorized clean restoration, open R at the repository root and use the standard renv restore procedure with the tracked lockfile. No library is bundled. An already provisioned environment can set NUMERICAL_R_LIBRARY to its restored library directory. The numerical worker receives the parent's library search paths. The original implementation was validated on Windows. Automatic retirement of stale process locks is Windows-specific and requires PowerShell. Elsewhere, inspect a stale owner manually before resuming.

Use publication as the working directory for these copies. They use the tracked generation, clustering and summary helpers in ../R plus the historical registry in ../config. The six config CSVs are frozen design metadata. Keep their exact bytes. See [the interface](INTERFACE.md) for immutable release markers and observation alignment and [the numerical protocol](PROTOCOL.md) for RNG substreams and transformations.

## Verification and release

- Source-only validation from the repository root uses the [publication checker](../README.md). Parsing does not dispatch jobs.
- In an authorized disposable environment, set V1_FIXTURE_DIR to the protected directory containing the eight S021/S022 V1 fixture files. From publication, run Rscript v2/test.R, Rscript v2/test_report.R and Rscript v2/pilot.R individually with the restored library active (R_LIBS or R_LIBS_USER if needed). These historical tests may generate temporary synthetic data and fits. Never treat them as inspection-only commands.
- Only after approval, in a disposable checkout, the original entry point is Rscript --vanilla v2/run.R --approved-native-0.05 1 from publication with NUMERICAL_R_LIBRARY set. The switch is an explicit assertion of approval. The driver validates the pilot before dispatching remaining work. Repeat the same invocation only for an authorized resume. Never reuse another release's output directory or overwrite damaged evidence.
- The publication runner targets publication/v2/output, isolated from the historical numerical tree. Keep that directory private. The reader uses data and releases, and results contains assignments and immutable fit checkpoints. Only finalized registry entries count. The selected certified summary is report-30f411317b6f. A fresh report has a new identifier. Runtime measurements depend on scheduling and timer resolution.

For existing results, use the Python replay path instead of launching the R benchmark.
