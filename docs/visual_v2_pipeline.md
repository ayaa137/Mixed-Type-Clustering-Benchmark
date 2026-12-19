# Visual evaluation, rc1

Use the project root and R 4.6.2 with the locked library. Set OMP_NUM_THREADS,
MKL_NUM_THREADS and OPENBLAS_NUM_THREADS to 1. Use one process per output root.

    Rscript --vanilla scripts/run_visual_v2_batch.R HANDOFF OUT fixture
    Rscript --vanilla scripts/run_visual_v2_batch.R HANDOFF OUT pilot
    Rscript --vanilla tests/visual_evaluation/integration/test_visual_v2.R HANDOFF
    Rscript --vanilla tests/visual_evaluation/integration/test_visual_v1_parity.R

HANDOFF contains the supplied v2 folder. Keep all config and reader bytes unchanged.
Put trusted canonical data in its output/data/ID folder and deliver releases/ID.csv last
under output. Validate external checksums separately. Append space-separated IDs for a
subset. Production remains closed pending joint approval and pilot validation.
Production mode requires VISUAL_PRODUCTION_APPROVED=yes and covers the full plan,
including the pilot rows. Count each dataset once.

Keep OUT outside Git and the handoff. Each mode has separate batch CSV logs and
one directory per ID. Missing markers mean pending. Failures cause nonzero exit.
Each complete directory contains famd.csv, umap.csv, fidelity.csv, provenance.json
and SUCCESS sealing the input/config key and four file hashes. Repeating the command
validates and resumes complete results. Ignore abandoned staging directories.
Preserve damaged or outdated checkpoints for diagnosis and use a new OUT for reruns.
Review logs for private paths before sharing. Heap measurements sum R GC maxima.

The V1 fixtures exercise matching design-cell streams for software testing only.
Exclude them from scientific summaries. Never reuse historical imbalanced S021
coordinates. Require matching dataset ID, feature, label and manifest hashes and
observation IDs for joint analysis. Fit inputs exclude truth. FAMD discards ordinal
order in a copy. Gower preserves it. UMAP consumes Gower, so top-15 preservation
and Spearman rank fidelity assess agreement with a geometry UMAP already uses.
RNG streams cannot establish feature or metric independence.
