# Run after scripts/07_evaluate_benchmark_clustering.R for all five datasets.
source("R/benchmark_clustering.R")
source("R/metrics.R")
source("R/benchmark_metrics.R")

check_metrics <- function(repetition, expected_seed) {
  dataset_id <- sprintf("bench_s022_r%02d", repetition)
  methods <- c("huang", "gower_kproto", "gower_pam")
  run_prefix <- file.path("results/runs", dataset_id)
  metrics_prefix <- file.path("results/metrics", dataset_id)
  dataset_paths <- benchmark_dataset_paths(dataset_id)
  labels <- utils::read.csv(dataset_paths[["labels"]])
  assignments <- utils::read.csv(paste0(run_prefix, "_cluster_assignments.csv"))
  clustering <- yaml::read_yaml(paste0(run_prefix, "_clustering_metadata.yml"), eval.expr = FALSE)
  metrics <- utils::read.csv(paste0(metrics_prefix, "_clustering_metrics.csv"),
                             colClasses = c(warnings = "character", errors = "character"))
  evaluation <- yaml::read_yaml(paste0(metrics_prefix, "_evaluation_metadata.yml"), eval.expr = FALSE)

  stopifnot(identical(names(metrics), c("dataset_id", "method", "ari", "runtime_seconds",
                                      "status", "warnings", "errors")),
            identical(metrics$dataset_id, rep(dataset_id, 3L)), setequal(metrics$method, methods),
            identical(metrics$status, rep("success", 3L)), all(is.finite(metrics$runtime_seconds)),
            all(metrics$runtime_seconds >= 0), all(is.finite(metrics$ari)),
            all(metrics$ari >= -1 & metrics$ari <= 1),
            identical(evaluation$dataset_id, dataset_id),
            identical(evaluation$repetition, repetition),
            identical(evaluation$generation_seed, expected_seed),
            identical(evaluation$alignment$id_column, "observation_id"),
            identical(evaluation$alignment$matched_rows, 100L),
            identical(evaluation$metric$function_used, "mclust::adjustedRandIndex"),
            identical(evaluation$output$sha256, benchmark_hash(evaluation$output$path)))
  input_paths <- c(dataset_paths[c("features", "metadata", "labels", "manifest")],
                   assignments = paste0(run_prefix, "_cluster_assignments.csv"),
                   clustering_metadata = paste0(run_prefix, "_clustering_metadata.yml"))
  stopifnot(identical(evaluation$inputs, benchmark_input_records(input_paths, ".")))
  manifest <- utils::read.csv(dataset_paths[["manifest"]])
  for (i in seq_len(nrow(manifest))) {
    stopifnot(identical(evaluation$inputs[[manifest$file_role[i]]]$sha256, manifest$sha256[i]))
  }

  for (method in methods) {
    row <- match(method, metrics$method)
    predicted <- assignments[[paste0(method, "_cluster")]][match(labels$observation_id,
                                                                 assignments$observation_id)]
    recomputed <- mclust::adjustedRandIndex(labels$true_cluster, predicted)
    stopifnot(isTRUE(all.equal(metrics$ari[row], recomputed, tolerance = 1e-14)),
              isTRUE(all.equal(metrics$runtime_seconds[row],
                               clustering$methods[[method]]$runtime_seconds, tolerance = 1e-14)))
  }

  baseline <- evaluate_benchmark_partitions(labels, assignments, clustering)
  stopifnot(identical(metrics$warnings, baseline$warnings), identical(metrics$errors, baseline$errors))
  renumbered <- assignments[100:1, ]
  for (method in methods) {
    column <- paste0(method, "_cluster")
    renumbered[[column]] <- 4L - renumbered[[column]]
  }
  stopifnot(identical(baseline, evaluate_benchmark_partitions(labels, renumbered, clustering)))

  invalid_ids <- assignments
  invalid_ids$observation_id[1L] <- invalid_ids$observation_id[2L]
  error <- tryCatch(evaluate_benchmark_partitions(labels, invalid_ids, clustering), error = identity)
  stopifnot(inherits(error, "error"), grepl("unique observation IDs", conditionMessage(error)))
  incomplete <- assignments
  incomplete$huang_cluster[1L] <- NA_integer_
  failed <- evaluate_benchmark_partitions(labels, incomplete, clustering)
  stopifnot(identical(failed$status[failed$method == "huang"], "evaluation_failure"),
            is.na(failed$ari[failed$method == "huang"]), sum(failed$status == "success") == 2L)
  clustering$methods$huang$status <- "failure"
  failed <- evaluate_benchmark_partitions(labels, incomplete, clustering)
  stopifnot(identical(failed$status[failed$method == "huang"], "clustering_failure"),
            is.na(failed$ari[failed$method == "huang"]), sum(failed$status == "success") == 2L)
  cat(dataset_id, "metrics checks: PASSED\n")
}

seeds <- 20262201:20262205
for (repetition in seq_along(seeds)) {
  check_metrics(repetition, seeds[repetition])
}
cat("Benchmark metrics checks: PASSED for all five repetitions\n")
