full_benchmark_statistics <- function(rows) {
  success <- rows$status == "success"
  ari <- rows$ari[success]
  runtime <- rows$runtime_seconds[is.finite(rows$runtime_seconds)]
  data.frame(
    n_success = sum(success), n_failure = sum(!success),
    mean_ari = if (length(ari)) mean(ari) else NA_real_,
    sd_ari = stats::sd(ari), median_ari = stats::median(ari),
    min_ari = if (length(ari)) min(ari) else NA_real_,
    max_ari = if (length(ari)) max(ari) else NA_real_,
    mean_runtime = if (length(runtime)) mean(runtime) else NA_real_,
    sd_runtime = stats::sd(runtime), median_runtime = stats::median(runtime)
  )
}

summarize_full_benchmark <- function(results) {
  runs <- results$metrics
  state <- results$state
  factors <- c("K", "n", "p", "composition", "BarOmega", "PiLow")
  if (nrow(runs) != nrow(state) * length(benchmark_methods) ||
      anyDuplicated(runs[c("dataset_id", "method")]) ||
      !setequal(runs$dataset_id, state$dataset_id) ||
      !setequal(runs$method, benchmark_methods) ||
      anyNA(runs[c("dataset_id", "method", "status")]) ||
      any(!is.finite(runs$ari[runs$status == "success"]))) {
    stop("Run summary requires one valid row for each dataset and method.", call. = FALSE)
  }

  methods <- lapply(benchmark_methods, function(method) {
    rows <- runs[runs$method == method, ]
    cbind(data.frame(method = method), full_benchmark_statistics(rows))
  })
  method_summary <- do.call(rbind, methods)
  factor_summary <- do.call(rbind, lapply(factors, function(factor_name) {
    values <- unique(runs[[factor_name]])
    do.call(rbind, lapply(values, function(value) {
      do.call(rbind, lapply(benchmark_methods, function(method) {
        rows <- runs[runs$method == method & runs[[factor_name]] == value, ]
        stats <- full_benchmark_statistics(rows)
        cbind(data.frame(factor = factor_name, level = as.character(value), method = method,
                         n_runs = nrow(rows)),
              stats[c("mean_ari", "sd_ari", "median_ari", "mean_runtime", "n_failure")])
      }))
    }))
  }))
  scenario_summary <- do.call(rbind, lapply(unique(runs$scenario_id), function(scenario_id) {
    scenario <- runs[runs$scenario_id == scenario_id, ]
    do.call(rbind, lapply(benchmark_methods, function(method) {
      rows <- scenario[scenario$method == method, ]
      columns <- c("scenario_id", "method", factors)
      stats <- full_benchmark_statistics(rows)
      stats$median_runtime <- NULL
      cbind(rows[1L, columns, drop = FALSE],
            n_repetitions_expected = nrow(rows), stats)
    }))
  }))
  clustering_successes <- sum(vapply(benchmark_methods, function(method) {
    sum(state[[paste0(method, "_status")]] == "success")
  }, integer(1)))
  clustering_failures <- sum(vapply(benchmark_methods, function(method) {
    sum(state[[paste0(method, "_status")]] == "failure")
  }, integer(1)))
  validation <- c(
    planned_datasets = nrow(state),
    generated_datasets = sum(state$generation_status == "complete"),
    completed_clustering_datasets = sum(state$clustering == "complete"),
    completed_evaluations = sum(state$evaluation_status == "complete"),
    fully_successful_datasets = sum(table(runs$dataset_id[runs$status == "success"]) == length(benchmark_methods)),
    reused_datasets = results$reused,
    planned_method_runs = nrow(runs),
    clustering_method_successes = clustering_successes,
    clustering_method_failures = clustering_failures,
    method_successes = sum(runs$status == "success"),
    method_failures = sum(runs$status != "success"),
    method_runs_with_warnings = sum(nzchar(runs$warnings)),
    generation_failures = sum(state$generation_status == "failure"),
    invalid_artifact_sets = sum(state$invalid_artifacts),
    missing_artifacts = sum(state$missing_artifacts),
    hash_failures = sum(state$hash_failures),
    alignment_failures = sum(state$alignment_failures)
  )
  list(run_summary = runs, method_summary = method_summary, factor_summary = factor_summary,
       scenario_summary = scenario_summary,
       validation_report = data.frame(metric = names(validation), count = unname(validation)))
}

write_full_benchmark_summaries <- function(results, root = ".") {
  summaries <- summarize_full_benchmark(results)
  for (name in names(summaries)) {
    path <- file.path(root, "results/metrics", paste0("full_benchmark_", name, ".csv"))
    write_full_benchmark_csv(summaries[[name]], path)
  }
  print(summaries$validation_report, row.names = FALSE)
  invisible(summaries)
}
