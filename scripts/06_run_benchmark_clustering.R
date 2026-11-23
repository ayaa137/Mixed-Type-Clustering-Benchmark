# Run from the repository root: Rscript scripts/06_run_benchmark_clustering.R
source("R/benchmark_clustering.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1L) {
  stop("Usage: Rscript scripts/06_run_benchmark_clustering.R [dataset_id]", call. = FALSE)
}
dataset_id <- if (length(args)) args[1L] else "bench_s022_r01"
metadata <- run_benchmark_clustering(dataset_id)
cat("Clustering", dataset_id, "\n")
for (run in metadata$methods) {
  cat(sprintf("%s  %s  %.3f seconds  %d warnings  %d errors\n",
              run$method, run$status, run$runtime_seconds, length(run$warnings), length(run$errors)))
}
if (any(vapply(metadata$methods, function(run) run$status != "success", logical(1)))) {
  stop("Clustering failed for one or more methods. See the saved clustering metadata.",
       call. = FALSE)
}
