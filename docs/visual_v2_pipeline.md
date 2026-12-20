# Visual V2 input and batch checks

Use the [portable replay guide](visual_replay.md) for the read-only validation path and separately authorized fixture fitting. The historical parity test is a held local file. It is not a dependency of the active reader. Never invoke a production command for validation.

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
