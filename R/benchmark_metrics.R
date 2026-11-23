# Uses the benchmark artifact helpers and calculate_ari() from R/metrics.R.
evaluate_benchmark_partitions <- function(labels, assignments, clustering) {
  n <- clustering$observations
  k <- clustering$clusters_requested
  ids <- seq_len(n)
  valid_ids <- function(x) {
    is.numeric(x) && length(x) == n && !anyNA(x) && !anyDuplicated(x) && setequal(x, ids)
  }
  if (!identical(names(labels), c("observation_id", "true_cluster")) ||
      !identical(names(assignments), c("dataset_id", "observation_id",
                                       paste0(benchmark_methods, "_cluster"))) ||
      !valid_ids(labels$observation_id) || !valid_ids(assignments$observation_id) ||
      anyNA(assignments$dataset_id) || !all(assignments$dataset_id == clustering$dataset_id) ||
      !benchmark_valid_partition(labels$true_cluster, n, k) ||
      !identical(names(clustering$methods), benchmark_methods)) {
    stop("Expected matching dataset IDs, unique observation IDs 1 through n, and all three methods.",
         call. = FALSE)
  }

  # Match by ID before scoring, even when the label or assignment CSV is shuffled.
  row_order <- match(labels$observation_id, assignments$observation_id)
  rows <- lapply(benchmark_methods, function(method) {
    run <- clustering$methods[[method]]
    runtime <- run$runtime_seconds
    if (!identical(run$method, method) || !isTRUE(run$status %in% c("success", "failure")) ||
        !is.numeric(runtime) || length(runtime) != 1L || !is.finite(runtime) || runtime < 0) {
      stop("Missing or invalid clustering status/runtime for ", method, ".", call. = FALSE)
    }
    warnings <- as.character(unlist(run$warnings, use.names = FALSE))
    errors <- as.character(unlist(run$errors, use.names = FALSE))
    status <- "clustering_failure"
    ari <- NA_real_
    if (run$status == "success") {
      status <- "evaluation_failure"
      ari <- tryCatch(withCallingHandlers({
        predicted <- assignments[[paste0(method, "_cluster")]][row_order]
        if (!benchmark_valid_partition(predicted, n, k)) {
          stop("Successful clustering must have a complete partition with the requested K.",
               call. = FALSE)
        }
        calculate_ari(labels$true_cluster, predicted)
      }, warning = function(condition) {
        warnings <<- c(warnings, conditionMessage(condition))
        invokeRestart("muffleWarning")
      }), error = function(condition) {
        errors <<- c(errors, conditionMessage(condition))
        NA_real_
      })
      if (is.finite(ari)) status <- "success"
    } else {
      warnings <- c(warnings, "ARI skipped because clustering metadata records failure.")
    }
    data.frame(dataset_id = clustering$dataset_id, method = method, ari = ari,
               runtime_seconds = runtime, status = status,
               warnings = paste(unique(warnings), collapse = "\n"),
               errors = paste(unique(errors), collapse = "\n"))
  })
  metrics <- do.call(rbind, rows)
  metrics[order(-metrics$ari, metrics$method, na.last = TRUE), , drop = FALSE]
}

run_benchmark_evaluation <- function(dataset_id, root = ".") {
  bundle <- verify_benchmark_inputs(dataset_id, c("features", "metadata", "labels"), root)
  prefix <- file.path("results/runs", dataset_id)
  paths <- c(assignments = paste0(prefix, "_cluster_assignments.csv"),
             clustering_metadata = paste0(prefix, "_clustering_metadata.yml"))
  inputs <- benchmark_input_records(paths, root)
  clustering <- yaml::read_yaml(file.path(root, paths[["clustering_metadata"]]), eval.expr = FALSE)
  if (!identical(clustering$dataset_id, dataset_id) ||
      !identical(clustering$true_labels_used, FALSE) ||
      !identical(clustering$inputs, bundle[c("features", "metadata", "manifest")]) ||
      !identical(clustering$output, inputs$assignments)) {
    stop("Clustering provenance does not match the verified dataset and assignment files.",
         call. = FALSE)
  }
  labels <- utils::read.csv(file.path(root, bundle$labels$path), check.names = FALSE)
  assignments <- utils::read.csv(file.path(root, paths[["assignments"]]), check.names = FALSE)
  metrics <- evaluate_benchmark_partitions(labels, assignments, clustering)
  metadata <- list(
    dataset_id = dataset_id, scenario_id = clustering$scenario_id,
    repetition = clustering$repetition, generation_seed = clustering$generation_seed,
    observations = nrow(labels),
    metric = list(name = "Adjusted Rand Index (ARI)", function_used = "mclust::adjustedRandIndex",
                  label_handling = "Cluster numbering is arbitrary; no relabeling is applied."),
    software = list(R = as.character(getRversion()), yaml = as.character(utils::packageVersion("yaml")),
                    digest = as.character(utils::packageVersion("digest")),
                    mclust = as.character(utils::packageVersion("mclust"))),
    alignment = list(id_column = "observation_id", matched_rows = nrow(labels),
                     method = "Exact one-to-one match on IDs 1 through n; all observations retained."),
    runtime_source = "Clustering metadata runtime_seconds; evaluation time is excluded.",
    inputs = c(bundle, inputs),
    methods = stats::setNames(lapply(seq_len(nrow(metrics)), function(i) {
      as.list(metrics[i, c("status", "warnings", "errors")])
    }), metrics$method)
  )
  prefix <- file.path("results/metrics", dataset_id)
  write_benchmark_results(metrics, metadata, paste0(prefix, "_clustering_metrics.csv"),
                          paste0(prefix, "_evaluation_metadata.yml"), root)
  invisible(metrics)
}
