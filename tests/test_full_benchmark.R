# Run from the repository root. The test publishes only temporary results.
source("R/benchmark_generation.R")
source("R/benchmark_clustering.R")
source("R/metrics.R")
source("R/benchmark_metrics.R")
source("R/full_benchmark.R")
source("R/full_benchmark_summary.R")

id <- "bench_s002_r01"
plan <- read.csv("config/benchmark_run_plan.csv")
plan <- plan[plan$dataset_id == id, , drop = FALSE]
paths <- full_benchmark_paths(id)
files <- unlist(paths, use.names = FALSE)
root <- tempfile("full_benchmark_test_")
first <- run_full_benchmark(plan, root)
stopifnot(first$reused == 0L, all(first$metrics$status == "success"),
          identical(first$state$evaluation_status, "complete"))
hash_files <- function(directory, files) {
  vapply(file.path(directory, files), benchmark_hash, character(1), USE.NAMES = FALSE)
}
first_hashes <- hash_files(root, files)
second <- run_full_benchmark(plan, root)
stopifnot(second$reused == 1L, identical(first$metrics, second$metrics),
          identical(first_hashes, hash_files(root, files)))

# Simulate interruption after publication of a stage's CSV, before its YAML.
# A stale checkpoint claims completion. Resume must trust artifact validation.
resume_root <- tempfile("full_benchmark_resume_")
committed <- setdiff(files, paths$evaluation[["evaluation_metadata"]])
checkpoint <- "results/runs/full_benchmark_checkpoint.csv"
copy_full_stage_inputs(c(committed, checkpoint), root, resume_root)
before <- hash_files(resume_root, committed)
resumed <- run_full_benchmark(plan, resume_root)
stopifnot(resumed$reused == 0L, identical(resumed$metrics, first$metrics),
          identical(before, hash_files(resume_root, committed)),
          file.exists(file.path(resume_root, paths$evaluation[["evaluation_metadata"]])))

# A mismatched complete set is reported and retained for inspection.
corrupt_path <- file.path(resume_root, paths$evaluation[["metrics"]])
cat("\n", file = corrupt_path, append = TRUE)
damaged_hash <- benchmark_hash(corrupt_path)
damaged <- run_full_benchmark(plan, resume_root)
stopifnot(identical(damaged$state$evaluation_status, "failure"),
          identical(damaged$state$hash_failures, 1L),
          all(damaged$metrics$status == "evaluation_failure"),
          identical(damaged_hash, benchmark_hash(corrupt_path)))

# Aggregation includes failed attempts and keeps ARI statistics on successes.
mixed <- first
mixed$metrics$ari[mixed$metrics$method == "huang"] <- NA_real_
mixed$metrics$status[mixed$metrics$method == "huang"] <- "clustering_failure"
mixed$metrics$errors[mixed$metrics$method == "huang"] <- "Synthetic failed fit"
mixed$state$huang_status <- "failure"
summary <- write_full_benchmark_summaries(mixed, root)
huang <- summary$method_summary[summary$method_summary$method == "huang", ]
stopifnot(nrow(summary$run_summary) == 3L, nrow(summary$scenario_summary) == 3L,
          nrow(summary$factor_summary) == 18L,
          huang$n_success == 0L, huang$n_failure == 1L, is.na(huang$mean_ari),
          is.finite(huang$mean_runtime),
          all(summary$scenario_summary$n_repetitions_expected == 1L))
counts <- stats::setNames(summary$validation_report$count, summary$validation_report$metric)
stopifnot(counts[["planned_datasets"]] == 1L, counts[["method_successes"]] == 2L,
          counts[["method_failures"]] == 1L, counts[["clustering_method_successes"]] == 2L,
          counts[["clustering_method_failures"]] == 1L)
duplicate <- mixed
duplicate$metrics[1L, ] <- duplicate$metrics[2L, ]
error <- tryCatch(summarize_full_benchmark(duplicate), error = identity)
stopifnot(inherits(error, "error"))
cat("Full benchmark checkpoint/resume and aggregation checks: PASSED\n")
