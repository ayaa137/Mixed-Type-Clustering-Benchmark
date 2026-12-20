# M10 | Supplementary initialization stability

**Exploratory, balanced-only analysis.** Aya Abdine authorized M10 and reported Meriam El Askri's approval of this scope. This authorization covers the 24 selected PiLow = 1 datasets only. **Approval of native PiLow = 0.05 remains unresolved.** Nothing here authorizes V2 production, new datasets or a broader sample.

## Results and scope

The [frozen protocol](protocol.md) selects one dataset for each combination of K, n, p and composition, with four or five datasets at each overlap level. Each stochastic method has five independent initialization streams per dataset. Each fit uses 20 starts and at most 100 iterations. Generating labels are excluded. Mean pairwise adjusted Rand index (ARI) describes repeatability of a selected 20-start solution. It does not measure accuracy.

| Method | Mean | Median | Sample SD | Minimum to maximum | Identical pairs |
|---|---:|---:|---:|---:|---:|
| Huang | 0.552 | 0.568 | 0.279 | 0.141 to 1.000 | 31/240 |
| Gower k-prototypes | 0.664 | 0.685 | 0.270 | 0.145 to 1.000 | 51/240 |

The first four statistics summarize the 24 dataset means. Gower k-prototypes had higher mean stability on 16 datasets, Huang on seven, with one tie. Each dataset contributes ten dependent pairs per method. Do not treat those pairs as independent replicates or infer effects of imbalance. PAM is a saved deterministic reference. Cross-method agreement with PAM is separate from stability.

- [Method summaries](results/methods.csv) contain dataset-level statistics in dataset_ columns and descriptive pair-level spread in pair_ columns. all_five_identical counts datasets.
- [Factor summaries](results/factors.csv) cover 14 levels of five factors. [Paired summaries](results/paired_summary.csv) use Gower minus Huang for the same datasets, with a 1e-12 tolerance for ties.
- [Captions](CAPTIONS.md) explain the [paired comparison](figures/01_paired_comparisons.pdf) and [factor plot](figures/02_factors.pdf). PNG copies are provided at 300 dpi. Only aggregate figures are public.

## Validation and integrity

The [certified validation record](validation.json) documents 240 distinct streams, 240 converged fits, no warnings or failures, 480 within-method pairs and 240 comparisons to 24 saved PAM references. R and independent integer-count ARIs agreed within 5.56e-16. The original timing record for job 229 includes a large wall-clock gap. No timing comparison or exclusion was made. These are historical validation results. Publication preparation involved no fitting or statistical rerun.

[Provenance](provenance.json) distinguishes original files from the adapted public figure code and first chart. The archive and freeze digests identify protected evidence. The repository inventory covers this public subset. No observation-level partitions, individual cases, input records, streams, per-job logs, archives or checkpoint directories are included.

## Reproduce the public figures

Use the [numerical environment instructions](../README.md) and [existing pins](../requirements.txt). The reference Python version was 3.13.7. From the repository root, with an unused output path outside the checkout, run

~~~sh
python -B publication/check_publication.py
python -B publication/M10/scripts/figures.py NEW_FIGURE_DIRECTORY
~~~

The checker needs only the Python standard library. Figure rendering needs NumPy, Matplotlib and Pillow. No protected files are needed. PDF metadata and fonts may vary across environments.

## Restricted reproduction for authorized custodians

Use an external scratch directory and the original matching V2 sources. Do not run fitting, collection or private analysis in this repository. The public scripts preserve the original frozen source bytes except for the aggregate figure renderer. They expect their private inputs beside them. No production authorization flag is used. Do not substitute the portable V2 copies for the frozen V2 sources.

1. Obtain the private M10 ZIP and independently supplied SHA-256 from the custodians. Match the archive digest in provenance.json. Extract into a fresh empty directory. From that directory run `python -I -B verify.py`. The private verifier needs only Python 3.11+ and verifies the entire original package. Its inventory intentionally differs from this public subset.
2. For analysis from saved partitions, copy partitions.csv, selection.csv, pairwise.R, select_design.py and summarize.py from the verified extraction into an empty private directory. In that directory run `Rscript --vanilla pairwise.R` and `python -B summarize.py`. Compare methods.csv, factors.csv and paired_summary.csv to the public tables within 1e-12. Preserve partition strings as text and retain observation order. Do not publish the other outputs.
3. For an explicitly authorized exact fit replay, follow the private README and verify FREEZE.sha256 first. Use R 4.6.2 with clustMixType 0.5.2, cluster 2.1.8.3, digest 0.6.39, yaml 2.3.12 and mclust 6.1.3 from the existing repository lock. Supply the original V2 tree, release markers, certified data, PAM references, matching M9.2 integrated input and frozen source hashes. PyYAML is needed for collection. The script sequence is select_design.py, streams.R, test_rng.R, fit.R, collect.py and then step 2. Use separate fresh directories as specified in the private README. Comparing the regenerated design and streams to the sealed registry precedes fitting. Enforce one worker, more than 400 MiB free RAM and one thread per numerical library. Resume only from hash-verified checkpoints. Preserve every failed draw and stop for review. Never override an approval gate or change the balance definition.
