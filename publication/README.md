# Numerical publication candidate

The V2 numerical benchmark and joint M9 analyses are complete. **Approval of native PiLow = 0.05 remains unresolved.** The protocol was frozen after preliminary exploration. Interpret the results as exploratory. The [validation notes](M9/VALIDATION.md) describe scope, interval families and limitations. The [frozen protocol](M9/protocol.md) preserves the historical stop point at M9.2.

## Balanced-only M10 supplement

The [M10 supplement](M10/README.md) covers initialization stability on 24 selected balanced datasets. It includes the protocol, sanitized scripts, aggregate results, validation record and figures. This exploratory authorization does not resolve native PiLow = 0.05 approval. The M9 case-level files and M10 partitions remain private.

## Public material

Start with [the joint estimates](M9/joint/primary_joint.csv), [difficulty comparisons](M9/joint/difficulty_joint.csv) and [figure captions](M9/CAPTIONS.md). M9/results contains aggregate association, contrast, eligibility, factor, agreement and scenario tables. The M9.5 case summary covers three selected scenarios and cannot establish prevalence. The per-dataset case file and illustration remain private. M9/checks.json contains source digests and historical verification results. Its inventory hashes and the backup reference in freeze.json identify prior private evidence. The publication inventory is separate.

[ALLOWLIST.txt](ALLOWLIST.txt) names every new or changed path relative to the repository root. The existing tracked R helpers, registry, renv.lock, .Rprofile and renv bootstrap remain dependencies. The publication folder alone is insufficient to run the R benchmark. No visual source or shared dependency was changed.

## Inspect without running experiments

From the repository root use Python 3.13.7 and R 4.6.2. The checker uses only the Python standard library. Run the R command to parse the copies without sourcing them.

~~~sh
python -B publication/check_publication.py
Rscript --vanilla -e "invisible(lapply(list.files('publication/v2', pattern='[.]R$', full.names=TRUE), parse))"
~~~

The direct Python pins in requirements.txt reflect the verified environment. For future setup, create a separate environment outside this tree and provision it with python -m pip install -r publication/requirements.txt. No environment is shipped. See [R setup and approval gates](v2/README.md). Do not use Python optimization, which disables assertions. Run one job at a time.

## Reproduce from existing evidence

All paths below are arguments. Replace uppercase placeholders with paths to authorized inputs or new private directories outside the checkout. Never put protected files in Git. For access, request the matching 2.0.0-rc1 release and published digest from its custodians. Verify any ZIP before extracting to an empty directory.

1. Rebuild the two aggregate figures and consolidated CSVs from the included summaries with python -B publication/M9/scripts/figures.py NEW_FIGURES. The PDF and PNG renderings can vary with platform fonts.
2. To check a certified numerical output directory, run python -B publication/replay_numerical.py V2_OUTPUT NEW_NUMERICAL --check-only. This checks paths only. Omit --check-only for a later full audit and M5/M5.1 replay. It reads existing features, truth, assignments, release markers, metadata and summaries. Use --report NAME only for a different authorized report. The output includes private per-dataset diagnostics. The optional M5 join helper takes normalized visual measurements, an unused output filename and paired.csv. Use the complete M9 integration checks for final reconciliation.
3. For an authorized holder of the seven files named under sources in M9/checks.json, python -B publication/M9/scripts/integrate.py EXTERNAL_FOLDER NEW_INTEGRATION reconstructs the three integrated tables. Supply all seven files directly inside EXTERNAL_FOLDER. They are unnecessary for reading the public tables.
4. To check the extracted private M9 scientific handoff, run python -B publication/M9/scripts/replay.py HANDOFF NEW_REPLAY --check-only. It verifies the pinned inventory, the complete extracted file set, protocol and counts with the local verifier. Remove --check-only for a later statistical replay. This uses the private integrated tables and derived sensitivity arrays, regenerates the PCG64 schedule in its original batch sizes, compares all result CSVs to the delivery and renders the aggregate figures. Allow at least 1 GiB available memory and 500 MiB free disk. Keep the regenerated schedule and all intermediate files outside Git.

The 10,000 paired draws share one schedule over methods and endpoints. Preserve batch boundaries of 32 with a final batch of 16 for NumPy uint8 generation. M9.4 normalizes scenario means to 12 decimals for rank ties. Only primary families and planned contrasts have simultaneous intervals. Sensitivity results are descriptive. No raw cases, labels, embeddings, fitted objects, protected handoffs or local caches are included here.
