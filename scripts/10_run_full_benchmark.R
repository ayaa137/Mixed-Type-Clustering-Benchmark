# Run from the repository root after the end-to-end smoke suite passes.
source("R/benchmark_generation.R")
source("R/benchmark_clustering.R")
source("R/metrics.R")
source("R/benchmark_metrics.R")
source("R/benchmark_registry.R")
source("R/full_benchmark.R")

args <- commandArgs(trailingOnly = TRUE)
workers <- if (length(args)) suppressWarnings(as.integer(args[1L])) else 1L
if (length(args) > 1L || is.na(workers) || workers < 1L ||
    (length(args) && !grepl("^[0-9]+$", args[1L]))) {
  stop("Usage: Rscript scripts/10_run_full_benchmark.R [workers]", call. = FALSE)
}
plan <- utils::read.csv("config/benchmark_run_plan.csv",
                       colClasses = c(generation_block_reason = "character"))
if (!identical(plan, build_benchmark_registry()$run_plan) || !all(plan$generation_ready)) {
  stop("The run plan differs from the validated 96-scenario, 960-dataset registry.", call. = FALSE)
}
results <- run_full_benchmark(plan, workers = workers)
source("R/full_benchmark_summary.R")
write_full_benchmark_summaries(results)
