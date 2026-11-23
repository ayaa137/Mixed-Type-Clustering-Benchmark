# Run from the repository root with all five benchmark bundles present.
source("R/benchmark_generation.R")

scenario <- read_benchmark_scenario("bench_s022")
seeds <- 20262201:20262205
stopifnot(identical(scenario$seed_start + seq_len(scenario$repetitions) - 1L, seeds))

check_generation <- function(repetition, expected_seed) {
  dataset_id <- sprintf("bench_s022_r%02d", repetition)
  dataset <- generate_benchmark(scenario, repetition)
  # Start the second run from a different RNG state to exercise the RNG pinning.
  RNGkind("L'Ecuyer-CMRG", "Inversion", "Rejection")
  set.seed(123L)
  regenerated <- generate_benchmark(scenario, repetition)
  stopifnot(identical(dataset, regenerated))

  metadata <- dataset$metadata
  features <- dataset$features
  labels <- dataset$labels
  nominal <- paste0("categorical_", 1:4)
  ordinal <- paste0("ordinal_", 1:4)
  feature_names <- c("numeric_1", nominal, ordinal)
  stopifnot(
    identical(metadata$dataset_id, dataset_id),
    identical(metadata$scenario_id, "bench_s022"),
    identical(metadata$repetition, repetition),
    identical(metadata$seed, expected_seed),
    identical(metadata$K, 3L),
    identical(metadata$n, 100L),
    identical(metadata$p, 9L),
    identical(metadata$composition, "E"),
    identical(unname(unlist(metadata$rng)), c("Mersenne-Twister", "Inversion", "Rejection")),
    identical(dim(features), c(100L, 9L)),
    identical(names(features), feature_names),
    identical(sum(vapply(features, is.numeric, logical(1))), 1L),
    is.numeric(features$numeric_1), all(is.finite(features$numeric_1)),
    !anyNA(features), !anyNA(labels),
    identical(names(labels), c("observation_id", "true_cluster")),
    identical(labels$observation_id, 1:100),
    identical(sort(unique(labels$true_cluster)), 1:3),
    identical(as.integer(unlist(metadata$generation$cluster_counts)), tabulate(labels$true_cluster, 3L)),
    identical(metadata$generation$PiLow, 1),
    all(abs(metadata$generation$mixing_proportions - 1 / 3) < 1e-12),
    identical(metadata$generation$requested_BarOmega, 0.01),
    identical(metadata$generation$overlap_tolerance, 1e-6),
    abs(metadata$generation$achieved_BarOmega - 0.01) <= 1e-6,
    identical(names(metadata$software), c("R", "MixSim", "yaml", "digest")),
    all(nzchar(unlist(metadata$software))),
    identical(metadata$transformation$labels_used, FALSE),
    grepl("pending methodological confirmation", metadata$transformation$assumption, fixed = TRUE)
  )

  schema <- metadata$transformation$features
  stopifnot(identical(names(schema), feature_names),
            identical(unname(vapply(schema, function(column) column$source_column, integer(1))), 1:9))
  for (name in c(nominal, ordinal)) {
    ordered <- name %in% ordinal
    expected_levels <- if (ordered) paste0("ord_", 1:8) else paste0("cat_", 1:4)
    column <- features[[name]]
    boundaries <- schema[[name]]$boundaries
    counts <- as.integer(table(column))
    stopifnot(
      is.factor(column), identical(is.ordered(column), ordered),
      identical(levels(column), expected_levels),
      identical(schema[[name]]$levels, expected_levels),
      identical(schema[[name]]$ordered, ordered),
      length(boundaries) == length(expected_levels) + 1L,
      identical(boundaries[c(1L, length(boundaries))], c(-Inf, Inf)),
      all(diff(boundaries) > 0), all(counts > 0L), diff(range(counts)) <= 1L
    )
  }

  check_saved_artifacts <- function(root) {
    prefix <- file.path("data/simulated", dataset_id)
    manifest <- utils::read.csv(file.path(root, paste0(prefix, "_manifest.csv")))
    stopifnot(
      identical(names(manifest), c("dataset_id", "file_role", "relative_path", "sha256")),
      identical(manifest$dataset_id, rep(dataset_id, 3L)),
      identical(manifest$file_role, c("features", "labels", "metadata")),
      identical(manifest$relative_path, paste0(prefix, c("_features.csv", "_labels.csv", "_metadata.yml"))),
      all(grepl("^[0-9a-f]{64}$", manifest$sha256))
    )
    paths <- file.path(root, manifest$relative_path)
    hashes <- vapply(paths, digest::digest, character(1), algo = "sha256", file = TRUE)
    stopifnot(identical(manifest$sha256, unname(hashes)))

    saved_features <- utils::read.csv(paths[1L])
    saved_labels <- utils::read.csv(paths[2L])
    saved_metadata <- yaml::read_yaml(paths[3L], eval.expr = FALSE)
    stopifnot(identical(names(saved_features), feature_names),
              identical(saved_labels, labels),
              isTRUE(all.equal(saved_metadata, metadata, tolerance = 1e-14)))
    for (name in c(nominal, ordinal)) {
      column <- saved_metadata$transformation$features[[name]]
      saved_features[[name]] <- factor(saved_features[[name]], levels = column$levels,
                                       ordered = column$ordered)
    }
    stopifnot(isTRUE(all.equal(saved_features, features, tolerance = 1e-14)))
    manifest
  }

  saved_manifest <- check_saved_artifacts(".")
  test_root <- tempfile("benchmark_generation_")
  write_benchmark_artifacts(dataset, root = test_root)
  first_manifest <- check_saved_artifacts(test_root)
  write_benchmark_artifacts(regenerated, root = test_root)
  stopifnot(identical(first_manifest, check_saved_artifacts(test_root)),
            identical(saved_manifest, first_manifest))
  cat(dataset_id, "generation checks: PASSED\n")
  c(stats::setNames(saved_manifest$sha256, saved_manifest$file_role),
    manifest = digest::digest(file.path("data/simulated", paste0(dataset_id, "_manifest.csv")),
                              algo = "sha256", file = TRUE))
}

hashes <- vapply(seq_along(seeds), function(repetition) {
  check_generation(repetition, seeds[repetition])
}, character(4L))
# Verify that each file role has five distinct hashes, including feature bytes.
stopifnot(all(apply(hashes, 1L, function(role_hashes) anyDuplicated(role_hashes) == 0L)))
cat("Benchmark generation checks: PASSED for all five repetitions\n")
