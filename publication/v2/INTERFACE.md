# Canonical dataset interface 2.0.0-rc1

**Pending approval of native PiLow 0.05.** Paths start at v2/output. A release consists of an immutable data/<dataset_id>/ directory with features.csv, labels.csv, metadata.yml and manifest.csv. Each releases/<dataset_id>.csv pins its manifest. Consume only finalized releases. Copy bytes without line-ending conversions. Keep the config directory alongside output.

## Tables

Use ASCII-compatible UTF-8, comma delimiter, decimal point, quoted strings, doubled internal quotes, LF, one header, no row names or missing values. Features contain exactly n rows and p variables in this order.

| Field | Storage and semantics |
|---|---|
| numeric_1 | Finite varying double, original first coordinate |
| categorical_1 through categorical_q | Unordered cat_1 through cat_4 |
| ordinal_1 through ordinal_t | Ordered ord_1 < … < ord_8 |

q = p−1, 0, (p−1)/2 for C, O, E respectively. t = p−1−q. Omit empty families. Populate every level. Feature data row i (one-based, excluding header) is observation_id i. Never add ID or truth to the fit matrix. labels.csv has exactly observation_id,true_cluster in order 1…n with integer labels 1…K, every component present. Never sort or join on row names. Coordinates and predictions must retain these IDs.

## metadata.yml

Required keys include protocol_version, dataset_id (v2_s001_r01 through v2_s240_r10), scenario_id (v2_s001 through v2_s240), repetition, K, n, p, composition, software, rng, generation, transformation and export. Match identity and dimensions to config/datasets.csv. rng contains master, kind (three strings), stream_index, streams_sha256 and states keyed by all seven stage names with vectors of seven signed integers. software includes R, MixSim, yaml, digest, clustMixType, cluster and mclust versions.

generation includes method, requested_BarOmega, achieved_BarOmega, overlap_tolerance, PiLow, mixing_proportions in cluster order, cluster_counts keyed cluster_1…cluster_K, probability_ratio and count_ratio (largest divided by smallest), parameters.MixSim, parameters.simdataset, means (K rows of p), covariances (K matrices of p rows), allocation. Absolute continuous overlap tolerance 1e-6. Probabilities sum to one. Verify each count against labels.

transformation contains method, labels_used = false and features keyed in CSV order. Each spec contains type (numeric, categorical, ordinal), one-based source_column and ordered. Discrete specs add levels and strictly increasing boundaries of length L+1 from negative to positive infinity. Parse YAML safely, including .inf and -.inf. export.alignment states the row identity rule.

## Publication and verification

manifest.csv columns are dataset_id,file_role,relative_path,sha256 with exactly three rows in features, labels, metadata order. Paths are data/<dataset_id>/<filename> using forward slashes. Digests are lowercase SHA-256 over exact bytes. The release CSV has one row with protocol_version,dataset_id,manifest_sha256,feature_sha256,label_sha256. Check its manifest hash first, reject paths outside the exact ID, verify artifact digests and validate the metadata against the plan. A feature-only fit verifies features and metadata without opening labels. The publisher and evaluator verify all roles. Use a trusted channel for release markers.

Require both ID and hashes. Stop on mismatch. Never silently rewrite or regenerate a published bundle. A missing marker means wait for publication. See [the numerical guide](README.md) for the reader and external fixtures.
