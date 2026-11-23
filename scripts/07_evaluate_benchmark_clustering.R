# Run after clustering: Rscript scripts/07_evaluate_benchmark_clustering.R
source("R/benchmark_clustering.R")
source("R/metrics.R")
source("R/benchmark_metrics.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) {
  stop("Usage: Rscript scripts/07_evaluate_benchmark_clustering.R [dataset_id]", call. = FALSE)
}
dataset_id <- if (length(args)) args[1L] else "bench_s022_r01"
metrics <- run_benchmark_evaluation(dataset_id)
print(metrics[c("dataset_id", "method", "ari", "runtime_seconds", "status")],
      row.names = FALSE, digits = 8)
if (any(metrics$status == "evaluation_failure")) {
  stop("One or more ARI evaluations failed. See the saved evaluation metadata.", call. = FALSE)
}
