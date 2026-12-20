# Common benchmark protocol 2.0.0-rc1

**Approval of native PiLow = 0.05 remains unresolved.** The V2 runs and M9 analysis are complete. The archived design below describes the settings used. The production gate remains closed pending approval. A change to the allocation rule requires a new protocol revision and revalidation. Preserve V1 separately at ce86ea2. Do not mix V1 results with V2.

## Design and estimand

Cross K (3, 8), n (100, 1000), p (3, 9), composition (C, O, E), BarOmega (0.01, 0.03, 0.05, 0.075, 0.10) and PiLow (0.05, 1) in that order, last factor fastest. Using zero-based positions a through f in those lists, scenario number = 1 + 120a + 60b + 30c + 10d + 2e + f. Use v2_s001 through v2_s240, then _r01 through _r10. For instance v2_s001_r01 is (3,100,3,C,0.01,0.05), repetition 1. Dataset index = 10 × (scenario number − 1) + repetition. Job keys append __ and the method slug.

config/scenarios.csv and datasets.csv are authoritative. clustering.csv lists three fits per dataset, embeddings.csv lists two. The ten pilot rows in pilot.csv are a subset, counted once. Compare methods within dataset, summarize ten independent replicates per cell and model factor interactions. Never count multiple views of a dataset as independent observations. V1 is historical only.

## Data generation

Use R 4.6.2 and MixSim 1.1-8 with BarOmega targeting the average pairwise overlap of the continuous Gaussian mixture before transformation. Set sph and hom false, ecc 0.90, int [0,1], resN 100, eps 1e-6 and lim 1e6. Require fail = 0 and absolute error ≤ 1e-6. Preserve the final Pi, Mu and S. A failed mixture stops that task. Do not change seeds, relax tolerances or select favorable fits.

Balanced means PiLow 1 and generating probabilities 1/K. **Proposed imbalance, pending approval** means native MixSim PiLow 0.05. Candidate weights are 0.05 + (1 − 0.05 K) times normalized independent Gamma(1,1) draws. Keep the weights used in overlap calibration. Sample via simdataset with no noise or outliers, counts 1 + Multinomial(n−K,Pi) componentwise. The lower bound applies to probabilities. Sample shares can be smaller. Record both. Jointly permute rows and labels once.

Keep the first coordinate numeric. C assigns all remaining columns to nominal, O to ordinal, E splits them equally with nominal first. Use pooled empirical type-7 quantiles at j/L for j = 1,…,L−1, infinite outer endpoints and right-closed bins. Reject duplicate boundaries. No labels enter transformation or fitting. See INTERFACE.md.

## Randomness and evaluation

Master 17122026, L'Ecuyer-CMRG, Inversion, Rejection. Dataset 1 takes the initial state, each subsequent dataset advances nextRNGStream once. Within a dataset, substreams 0–6 use successive nextRNGSubStream calls in order mixture, sampling, shuffle, huang, gower_kproto, famd, umap. config/streams.csv stores all seven signed integers s0…s6 per state. Restore the complete state immediately before each stage. Never reseed by worker, batch or time. FAMD reserves a state even where deterministic. Use deterministic Gower PAM BUILD + SWAP.

Keep V1 clustering parameters, true K, 20 k-prototypes starts, 100 iterations, Huang automatic lambda, unit Gower weights, original PAM. Measure ARI against aligned truth after fitting and elapsed method seconds separately. Record warnings and convergence. Compare assignments and ARIs across runs, excluding wall times. Pin software, platform and thread counts. Schedule independence requires downstream libraries to respect the supplied state.

The original visual plan follows S022 with two FAMD axes (ordinal as unordered indicators) and two UMAP axes using Gower distances with ordered factors, 15 neighbors, min_dist 0.1, spread 1, spectral initialization, 500 epochs, single-threaded. Compare top-15 neighborhood preservation and Spearman distance-rank fidelity. Gower is also UMAP's input geometry. Interpret fidelity in that context. For executed visual settings, consult the certified M6 handoff and visual branch documentation.
