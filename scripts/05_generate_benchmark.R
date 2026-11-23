# Run from the repository root: Rscript scripts/05_generate_benchmark.R
source("R/benchmark_generation.R")

args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 3L || (length(args) >= 2L && !grepl("^[0-9]+$", args[2L]))) {
  stop("Usage: Rscript scripts/05_generate_benchmark.R [scenario_id [repetition [output_root]]]",
       call. = FALSE)
}
scenario_id <- if (length(args) >= 1L) args[1L] else "bench_s022"
repetition <- if (length(args) >= 2L) as.numeric(args[2L]) else 1L
root <- if (length(args) == 3L) args[3L] else "."
scenario <- read_benchmark_plan_scenario(scenario_id)
if (is.finite(repetition) && repetition >= 1L && repetition <= scenario$repetitions) {
  dataset_id <- sprintf("%s_r%02d", scenario$scenario_id, repetition)
  if (any(file.exists(file.path(root, benchmark_generation_paths(dataset_id))))) {
    stop("Benchmark output already exists for ", dataset_id, ".", call. = FALSE)
  }
}
dataset <- generate_benchmark(scenario, repetition)
manifest <- write_benchmark_artifacts(dataset, root, overwrite = FALSE)
cat("Generated", dataset$metadata$dataset_id, "\n")
cat("Achieved BarOmega:", format(dataset$metadata$generation$achieved_BarOmega, digits = 17), "\n")
print(unlist(dataset$metadata$generation$cluster_counts))
print(manifest[c("relative_path", "sha256")], row.names = FALSE)
