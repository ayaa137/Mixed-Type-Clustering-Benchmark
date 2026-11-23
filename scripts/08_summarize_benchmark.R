# Run after the generation, clustering and metrics tests pass for all five datasets.
source("R/benchmark_generation.R")
source("R/benchmark_clustering.R")

scenario <- read_benchmark_scenario("bench_s022")
metrics_dir <- file.path("results", "metrics")
read_repetition_metrics <- function(repetition) {
  dataset_id <- sprintf("%s_r%02d", scenario$scenario_id, repetition)
  generation_seed <- scenario$seed_start + repetition - 1L
  prefix <- file.path(metrics_dir, dataset_id)
  path <- paste0(prefix, "_clustering_metrics.csv")
  record <- yaml::read_yaml(paste0(prefix, "_evaluation_metadata.yml"), eval.expr = FALSE)
  metrics <- utils::read.csv(path)
  expected_columns <- c("dataset_id", "method", "ari", "runtime_seconds",
                        "status", "warnings", "errors")
  if (!identical(record$dataset_id, dataset_id) ||
      !identical(record$scenario_id, scenario$scenario_id) ||
      !identical(record$repetition, repetition) ||
      !identical(record$generation_seed, generation_seed) ||
      !identical(record$output, list(path = path, sha256 = benchmark_hash(path))) ||
      !identical(names(metrics), expected_columns) ||
      nrow(metrics) != length(benchmark_methods) ||
      !setequal(metrics$method, benchmark_methods) ||
      !all(metrics$dataset_id %in% dataset_id) ||
      !all(metrics$status %in% c("success", "clustering_failure", "evaluation_failure")) ||
      !all(is.finite(metrics$runtime_seconds) & metrics$runtime_seconds >= 0)) {
    stop("Invalid metrics or evaluation provenance for ", dataset_id, ".", call. = FALSE)
  }
  scores <- metrics$ari[metrics$status == "success"]
  if (!all(is.finite(scores) & scores >= -1 & scores <= 1) ||
      any(!is.na(metrics$ari[metrics$status != "success"]))) {
    stop("Invalid ARI values for ", dataset_id, ".", call. = FALSE)
  }
  metrics <- metrics[match(benchmark_methods, metrics$method), ]
  data.frame(scenario_id = scenario$scenario_id, dataset_id = dataset_id,
             repetition = repetition, generation_seed = generation_seed,
             metrics[c("method", "ari", "runtime_seconds", "status")])
}

repetitions <- do.call(rbind, lapply(seq_len(scenario$repetitions), read_repetition_metrics))
summarize_method <- function(method) {
  rows <- repetitions[repetitions$method == method, ]
  success <- rows$status == "success"
  # Failed attempts still contribute their elapsed runtime. Only successful
  # evaluations contribute ARI; an empty success set has undefined statistics.
  ari <- rows$ari[success]
  data.frame(
    scenario_id = scenario$scenario_id, method = method,
    mean_ari = if (length(ari)) mean(ari) else NA_real_,
    sd_ari = stats::sd(ari),
    min_ari = if (length(ari)) min(ari) else NA_real_,
    max_ari = if (length(ari)) max(ari) else NA_real_,
    median_ari = stats::median(ari),
    mean_runtime_seconds = mean(rows$runtime_seconds),
    sd_runtime_seconds = stats::sd(rows$runtime_seconds),
    success_count = sum(success),
    failure_count = sum(!success)
  )
}
methods <- do.call(rbind, lapply(benchmark_methods, summarize_method))

prefix <- file.path(metrics_dir, scenario$scenario_id)
utils::write.csv(repetitions, paste0(prefix, "_five_rep_summary.csv"), row.names = FALSE)
utils::write.csv(methods, paste0(prefix, "_method_summary.csv"), row.names = FALSE)
cat("Summarized", nrow(repetitions), "dataset-method results.\n")
