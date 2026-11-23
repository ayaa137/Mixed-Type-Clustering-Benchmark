# Run after scripts/06_run_benchmark_clustering.R for all five datasets.
source("R/benchmark_clustering.R")

reference <- yaml::read_yaml("results/runs/bench_s022_r01_clustering_metadata.yml", eval.expr = FALSE)
check_clustering <- function(repetition, generation_seed) {
  dataset_id <- sprintf("bench_s022_r%02d", repetition)
  methods <- c("huang", "gower_kproto", "gower_pam")
  dataset_paths <- benchmark_dataset_paths(dataset_id)
  dataset <- load_benchmark_clustering_data(dataset_id)
  stopifnot(identical(dataset$dataset_id, dataset_id),
            identical(dataset$observation_id, 1:100),
            identical(dim(dataset$features), c(100L, 9L)),
            identical(names(dataset$features), c("numeric_1", paste0("categorical_", 1:4),
                                                  paste0("ordinal_", 1:4))),
            !anyNA(dataset$features), is.numeric(dataset$features$numeric_1))
  for (i in 1:4) {
    nominal <- dataset$features[[paste0("categorical_", i)]]
    ordinal <- dataset$features[[paste0("ordinal_", i)]]
    stopifnot(is.factor(nominal), !is.ordered(nominal), identical(levels(nominal), paste0("cat_", 1:4)),
              is.ordered(ordinal), identical(levels(ordinal), paste0("ord_", 1:8)))
  }

  manifest <- utils::read.csv(dataset_paths[["manifest"]], colClasses = "character")
  manifest_hashes <- stats::setNames(manifest$sha256, manifest$file_role)
  for (role in names(manifest_hashes)) {
    stopifnot(identical(benchmark_hash(dataset_paths[[role]]), manifest_hashes[[role]]))
  }

  prefix <- file.path("results/runs", dataset_id)
  read_assignments <- function(root) {
    utils::read.csv(file.path(root, paste0(prefix, "_cluster_assignments.csv")))
  }
  assignments <- read_assignments(".")
  metadata <- yaml::read_yaml(paste0(prefix, "_clustering_metadata.yml"), eval.expr = FALSE)
  stopifnot(identical(metadata$dataset_id, dataset_id),
            identical(metadata$scenario_id, "bench_s022"),
            identical(metadata$repetition, repetition), identical(metadata$generation_seed, generation_seed),
            identical(metadata$clusters_requested, 3L),
            identical(metadata$true_labels_used, FALSE),
            identical(names(metadata$inputs), c("features", "metadata", "manifest")),
            identical(metadata$inputs$features$sha256, manifest_hashes[["features"]]),
            identical(metadata$inputs$metadata$sha256, manifest_hashes[["metadata"]]),
            identical(metadata$inputs$manifest$sha256, benchmark_hash(dataset_paths[["manifest"]])),
            identical(metadata$output$sha256, benchmark_hash(metadata$output$path)),
            identical(names(metadata$methods), methods),
            identical(names(assignments), c("dataset_id", "observation_id", paste0(methods, "_cluster"))),
            identical(assignments$dataset_id, rep(dataset_id, 100L)),
            identical(assignments$observation_id, 1:100),
            !anyNA(assignments))

  root <- tempfile("benchmark_clustering_")
  dir.create(file.path(root, "data/simulated"), recursive = TRUE)
  input_roles <- c("features", "metadata", "manifest")
  stopifnot(all(file.copy(dataset_paths[input_roles], file.path(root, dataset_paths[input_roles]))),
            !file.exists(file.path(root, dataset_paths[["labels"]])))
  # Repeat the whole clustering stage in an input bundle without any label rows.
  RNGkind("L'Ecuyer-CMRG", "Inversion", "Rejection")
  set.seed(9L)
  repeated <- run_benchmark_clustering(dataset_id, root)
  repeat_assignments <- read_assignments(root)
  stopifnot(identical(repeated$inputs, metadata$inputs),
            identical(repeat_assignments[c("dataset_id", "observation_id")],
                      assignments[c("dataset_id", "observation_id")]))
  for (method in methods) {
    run <- metadata$methods[[method]]
    column <- paste0(method, "_cluster")
    first <- assignments[[column]]
    second <- repeat_assignments[[column]]
    stopifnot(
      identical(run$method, method), identical(run$status, "success"),
      identical(repeated$methods[[method]]$status, "success"),
      is.finite(run$runtime_seconds), run$runtime_seconds >= 0,
      "warnings" %in% names(run), "errors" %in% names(run), length(run$errors) == 0L,
      identical(run$parameters, reference$methods[[method]]$parameters),
      identical(run$ordinal_handling, reference$methods[[method]]$ordinal_handling),
      identical(run$gower, reference$methods[[method]]$gower),
      identical(run$rng, reference$methods[[method]]$rng),
      identical(sort(unique(first)), 1:3), identical(sort(unique(second)), 1:3),
      # Canonicalize each partition by order of first appearance.
      identical(match(first, unique(first)), match(second, unique(second)))
    )
  }
  stopifnot(identical(metadata$methods$huang$seed, generation_seed + 100000L),
            identical(metadata$methods$gower_kproto$seed, generation_seed + 100000L),
            is.null(metadata$methods$gower_pam$seed),
            identical(as.numeric(metadata$methods$gower_kproto$parameters$lambda), rep(1, 9)),
            identical(as.numeric(metadata$methods$gower_pam$parameters$daisy$weights), rep(1, 9)))

  # A hash-consistent malformed feature export still must fail before any fit.
  feature_path <- file.path(root, dataset_paths[["features"]])
  invalid <- utils::read.csv(feature_path)
  invalid$true_cluster <- 1L
  utils::write.csv(invalid, feature_path, row.names = FALSE)
  expect_input_error <- function(pattern) {
    error <- tryCatch(load_benchmark_clustering_data(dataset_id, root), error = identity)
    stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
  }
  expect_input_error("SHA-256 mismatch")
  manifest$sha256[manifest$file_role == "features"] <- benchmark_hash(feature_path)
  utils::write.csv(manifest, file.path(root, dataset_paths[["manifest"]]), row.names = FALSE)
  expect_input_error("rows or columns differ")
  cat(dataset_id, "clustering checks: PASSED\n")
}

seeds <- 20262201:20262205
for (repetition in seq_along(seeds)) {
  check_clustering(repetition, seeds[repetition])
}
cat("Benchmark clustering checks: PASSED for all five repetitions\n")
