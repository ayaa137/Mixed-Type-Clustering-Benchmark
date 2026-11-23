# Source R/benchmark_manifest.R for input validation and path helpers.
# One cooperative writer per destination. A stale publication lock is never reused.
write_benchmark_result_bundle <- function(assignments, metrics, clustering_metadata,
                                          dataset_id, run_id, provenance, root = ".") {
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  relative <- benchmark_result_path(dataset_id, run_id)
  if (!benchmark_manifest_mapping(provenance, c("inputs", "evaluation"))) {
    stop("Expected captured input hashes and evaluation software metadata.", call. = FALSE)
  }
  dataset <- validate_benchmark_result_inputs(root, provenance$inputs, dataset_id)
  metadata <- list(
    schema_version = "1.0", dataset_id = dataset_id, run_id = run_id,
    scenario_id = dataset$scenario_id, scenario_number = dataset$scenario_number,
    repetition = dataset$repetition, scenario = dataset$metadata$scenario,
    inputs = provenance$inputs[c("manifest", "features", "true_labels")],
    clustering = clustering_metadata, evaluation = provenance$evaluation
  )
  tables <- validate_benchmark_result_tables(assignments, metrics, metadata, dataset)

  parent <- root
  for (component in c("results", "runs", dataset_id)) {
    parent <- file.path(parent, component)
    if (!dir.exists(parent) && !dir.create(parent, showWarnings = FALSE) && !dir.exists(parent)) {
      stop("Could not create the benchmark results parent directory.", call. = FALSE)
    }
    # Reject redirected parents so the staging and final directories are true siblings.
    if (!identical(normalizePath(parent, winslash = "/", mustWork = TRUE), parent)) {
      stop("Benchmark results parent must resolve to its repository-relative path.", call. = FALSE)
    }
  }
  destination <- file.path(parent, run_id)
  lock <- file.path(parent, paste0(".", run_id, ".publish-lock"))
  if (file.exists(destination)) stop("A published run already exists.", call. = FALSE)
  if (!dir.create(lock, showWarnings = FALSE)) {
    stop("Run publication is already claimed or its lock could not be created.", call. = FALSE)
  }
  on.exit({
    resolved <- normalizePath(lock, winslash = "/", mustWork = FALSE)
    if (identical(resolved, lock) && identical(dirname(resolved), parent) &&
        !length(list.files(resolved, all.files = TRUE, no.. = TRUE))) {
      unlink(resolved, recursive = TRUE)
    }
  }, add = TRUE)
  if (file.exists(destination)) stop("A published run already exists.", call. = FALSE)

  stage <- tempfile(pattern = paste0(".", run_id, ".pending-"), tmpdir = parent)
  if (!dir.create(stage)) stop("Could not create the result staging directory.", call. = FALSE)
  tryCatch({
    files <- c(assignments = "assignments.csv", metrics = "clustering_metrics.csv")
    write_benchmark_result_csv(tables$assignments, file.path(stage, files[["assignments"]]))
    write_benchmark_result_csv(tables$metrics, file.path(stage, files[["metrics"]]))
    metadata$outputs <- lapply(files, function(file) {
      list(path = paste0(relative, "/", file),
           sha256 = unname(tools::sha256sum(file.path(stage, file))))
    })
    yaml::write_yaml(metadata, file.path(stage, "run_metadata.yml"), precision = 17)
    staged_path <- paste0(dirname(relative), "/", basename(stage))
    validated <- read_benchmark_result_at(root, staged_path, dataset_id, run_id)
    if (!identical(tables$assignments, validated$assignments) ||
        !identical(tables$metrics, validated$metrics)) {
      stop("Result CSVs did not round-trip exactly.")
    }
    if (file.exists(destination) || !publish_benchmark_result_stage(stage, destination)) {
      stop("Could not publish the staged result directory without overwriting.")
    }
    invisible(relative)
  }, error = function(condition) {
    stop(conditionMessage(condition), "\nStaging directory retained: ", stage, call. = FALSE)
  })
}

read_benchmark_result_bundle <- function(dataset_id, run_id, root = ".") {
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  relative <- benchmark_result_path(dataset_id, run_id)
  read_benchmark_result_at(root, relative, dataset_id, run_id)
}

benchmark_result_path <- function(dataset_id, run_id) {
  if (!benchmark_manifest_string(dataset_id) ||
      !grepl("^bench_s[0-9]{3}_r(0[1-9]|10)$", dataset_id) ||
      !benchmark_manifest_string(run_id) || !grepl("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$", run_id) ||
      grepl("^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$", toupper(run_id))) {
    stop("Invalid dataset ID or run ID.", call. = FALSE)
  }
  paste("results", "runs", dataset_id, run_id, sep = "/")
}

validate_benchmark_result_inputs <- function(root, inputs, dataset_id) {
  keys <- c("manifest", "features", "true_labels")
  if (!benchmark_manifest_mapping(inputs, keys)) {
    stop("Expected captured manifest, feature and truth SHA-256 hashes.", call. = FALSE)
  }
  directory <- paste0("data/simulated/", dataset_id, "/")
  paths <- stats::setNames(paste0(directory, c("manifest.yml", "features.csv", "true_labels.csv")), keys)
  for (key in keys) {
    verify_benchmark_result_hash(root, inputs[[key]], paths[[key]], paths[[key]])
  }
  dataset <- read_benchmark_manifest(paths[["manifest"]], root)
  if (!identical(dataset$dataset_id, dataset_id)) {
    stop("Result identity does not match the dataset manifest.", call. = FALSE)
  }
  dataset
}

verify_benchmark_result_hash <- function(root, record, expected_path, actual_path) {
  if (!benchmark_manifest_mapping(record, c("path", "sha256")) ||
      !identical(record$path, expected_path) || !benchmark_manifest_string(record$sha256) ||
      !grepl("^[[:xdigit:]]{64}$", record$sha256)) {
    stop("Invalid path or SHA-256 record for ", expected_path, ".", call. = FALSE)
  }
  file <- benchmark_input_path(root, actual_path)
  if (!identical(unname(tools::sha256sum(file)), tolower(record$sha256))) {
    stop("SHA-256 mismatch for ", expected_path, ".", call. = FALSE)
  }
  file
}

read_benchmark_result_at <- function(root, directory, dataset_id, run_id) {
  canonical <- benchmark_result_path(dataset_id, run_id)
  resolve_output <- function(filename) {
    relative <- paste0(directory, "/", filename)
    resolved <- benchmark_input_path(root, relative)
    if (!identical(resolved, file.path(root, relative))) {
      stop("Result files must resolve to their bundle paths.", call. = FALSE)
    }
    relative
  }
  meta_path <- resolve_output("run_metadata.yml")
  metadata <- yaml::read_yaml(file.path(root, meta_path), eval.expr = FALSE)
  fields <- c("schema_version", "dataset_id", "run_id", "scenario_id", "scenario_number",
              "repetition", "scenario", "inputs", "clustering", "evaluation", "outputs")
  if (!benchmark_manifest_mapping(metadata, fields) ||
      !identical(metadata$schema_version, "1.0") ||
      !identical(metadata$dataset_id, dataset_id) || !identical(metadata$run_id, run_id)) {
    stop("Invalid result schema version or bundle identity.", call. = FALSE)
  }
  dataset <- validate_benchmark_result_inputs(root, metadata$inputs, dataset_id)
  if (!identical(metadata$scenario_id, dataset$scenario_id) ||
      !identical(metadata$scenario_number, dataset$scenario_number) ||
      !identical(metadata$repetition, dataset$repetition) ||
      !identical(metadata$scenario, dataset$metadata$scenario)) {
    stop("Result scenario does not match the dataset manifest.", call. = FALSE)
  }
  if (!benchmark_manifest_mapping(metadata$outputs, c("assignments", "metrics"))) {
    stop("Missing result CSV hashes.", call. = FALSE)
  }
  read_table <- function(key, filename) {
    file <- verify_benchmark_result_hash(root, metadata$outputs[[key]],
                                        paste0(canonical, "/", filename),
                                        resolve_output(filename))
    utils::read.csv(file, colClasses = "character", check.names = FALSE, row.names = NULL,
                    na.strings = NULL, fill = FALSE, fileEncoding = "UTF-8")
  }
  assignments <- read_table("assignments", "assignments.csv")
  metrics <- read_table("metrics", "clustering_metrics.csv")
  validate_benchmark_result_columns(assignments, metrics)
  assignments$observation_id <- benchmark_csv_integers(assignments$observation_id)
  predicted <- assignments$predicted_cluster
  assignments$predicted_cluster <- benchmark_csv_integers(predicted)
  if (any(is.na(assignments$predicted_cluster) & predicted != "NA")) {
    stop("Invalid predicted cluster in result CSV.", call. = FALSE)
  }
  for (column in c("ari", "runtime_seconds")) {
    raw <- metrics[[column]]
    numeric_value <- suppressWarnings(as.numeric(raw))
    if (any(!is.finite(numeric_value) & raw != "NA")) {
      stop("Invalid numeric value in result CSV: ", column, ".", call. = FALSE)
    }
    metrics[[column]] <- numeric_value
  }
  tables <- validate_benchmark_result_tables(assignments, metrics, metadata, dataset)
  c(tables, list(metadata = metadata))
}

validate_benchmark_result_columns <- function(assignments, metrics) {
  assignment_columns <- c("dataset_id", "method", "observation_id", "predicted_cluster")
  metric_columns <- c("dataset_id", "method", "ari", "runtime_seconds", "clustering_status",
                      "evaluation_status", "warnings", "errors")
  if (!is.data.frame(assignments) || !identical(names(assignments), assignment_columns) ||
      !is.data.frame(metrics) || !identical(names(metrics), metric_columns)) {
    stop("Invalid assignments or metrics column schema.", call. = FALSE)
  }
}

validate_benchmark_result_tables <- function(assignments, metrics, metadata, dataset) {
  validate_benchmark_result_columns(assignments, metrics)
  dataset_id <- dataset$dataset_id
  K <- dataset$metadata$scenario$n_clusters
  ids <- dataset$observation_id
  methods <- c("huang", "gower_kproto", "gower_pam")
  clustering <- metadata$clustering
  fields <- c("dataset_id", "clusters_requested", "observations", "feature_columns",
              "generation_seed", "R", "runtime_definition", "methods")
  if (!benchmark_manifest_mapping(clustering, fields) ||
      !identical(clustering$dataset_id, dataset_id) ||
      !isTRUE(clustering$clusters_requested == K) ||
      !isTRUE(clustering$observations == length(ids)) ||
      !isTRUE(clustering$generation_seed == dataset$metadata$generation$seed) ||
      !identical(clustering$feature_columns, names(dataset$features)) ||
      !benchmark_manifest_string(clustering$R) || !benchmark_manifest_string(clustering$runtime_definition) ||
      !benchmark_manifest_mapping(clustering$methods, methods) ||
      length(clustering$methods) != length(methods)) {
    stop("Clustering metadata does not match the registered dataset or methods.", call. = FALSE)
  }
  evaluation <- metadata$evaluation
  if (!benchmark_manifest_mapping(evaluation, c("metric", "R", "package_versions")) ||
      !identical(evaluation$metric, "ARI") || !benchmark_manifest_string(evaluation$R) ||
      !benchmark_manifest_mapping(evaluation$package_versions, "mclust") ||
      !benchmark_manifest_string(evaluation$package_versions$mclust)) {
    stop("Expected captured ARI evaluation software metadata.", call. = FALSE)
  }
  if (!identical(assignments$dataset_id, rep(dataset_id, nrow(assignments))) ||
      !identical(metrics$dataset_id, rep(dataset_id, length(methods))) ||
      !is.character(assignments$method) || !all(assignments$method %in% methods) ||
      !is.character(metrics$method) || anyDuplicated(metrics$method) ||
      !setequal(metrics$method, methods)) {
    stop("Result rows must match the dataset identity and expected methods.", call. = FALSE)
  }
  numeric_vector <- function(x) is.numeric(x) && is.null(dim(x))
  if (!numeric_vector(assignments$observation_id) || !numeric_vector(assignments$predicted_cluster) ||
      !numeric_vector(metrics$ari) || !numeric_vector(metrics$runtime_seconds) ||
      any(is.nan(assignments$predicted_cluster)) || any(is.nan(metrics$ari)) ||
      !all(vapply(metrics[c("clustering_status", "evaluation_status", "warnings", "errors")],
                  function(x) is.character(x) && !anyNA(x), logical(1)))) {
    stop("Invalid result column types or missing diagnostics.", call. = FALSE)
  }

  metrics <- metrics[match(methods, metrics$method), , drop = FALSE]
  for (i in seq_along(methods)) {
    method <- methods[i]
    partition <- assignments[assignments$method == method, , drop = FALSE]
    if (nrow(partition) != length(ids) || anyDuplicated(partition$observation_id) ||
        !setequal(partition$observation_id, ids)) {
      stop("Invalid observation ID coverage for ", method, ".", call. = FALSE)
    }
    run <- clustering$methods[[method]]
    fields <- c("method", "status", "runtime_seconds", "seed", "rng", "parameters",
                "package_versions", "diagnostics", "warnings", "messages", "errors")
    status <- metrics$clustering_status[i]
    runtime <- metrics$runtime_seconds[i]
    if (!benchmark_manifest_mapping(run, fields) || !identical(run$method, method) ||
        !status %in% c("success", "failure") || !identical(run$status, status) ||
        !is.finite(runtime) || runtime < 0 || !is.numeric(run$runtime_seconds) ||
        !isTRUE(run$runtime_seconds == runtime) ||
        !is.list(run$parameters) || !is.list(run$package_versions)) {
      stop("Invalid clustering status, runtime, or settings for ", method, ".", call. = FALSE)
    }
    score <- metrics$ari[i]
    outcome <- metrics$evaluation_status[i]
    predictions <- partition$predicted_cluster
    valid <- if (status == "failure") {
      outcome == "clustering_failure" && is.na(score) && all(is.na(predictions))
    } else {
      complete <- !anyNA(predictions) && setequal(predictions, seq_len(K))
      complete && ((outcome == "success" && is.finite(score) && abs(score) <= 1) ||
                     (outcome == "evaluation_failure" && is.na(score)))
    }
    if (!valid) stop("Inconsistent predictions, statuses or ARI for ", method, ".", call. = FALSE)
  }
  assignments <- assignments[order(match(assignments$method, methods), assignments$observation_id), ,
                             drop = FALSE]
  assignments$observation_id <- as.integer(assignments$observation_id)
  assignments$predicted_cluster <- as.integer(assignments$predicted_cluster)
  metrics$ari <- as.numeric(metrics$ari)
  metrics$runtime_seconds <- as.numeric(metrics$runtime_seconds)
  rownames(assignments) <- NULL
  rownames(metrics) <- NULL
  list(assignments = assignments, metrics = metrics)
}

write_benchmark_result_csv <- function(data, path) {
  text_columns <- vapply(data, is.character, logical(1))
  for (column in names(data)[text_columns]) data[[column]] <- enc2utf8(data[[column]])
  for (column in names(data)[!text_columns]) {
    values <- data[[column]]
    data[[column]] <- ifelse(is.na(values), "NA", sprintf("%.17g", values))
  }
  connection <- file(path, open = "wb")
  on.exit(close(connection))
  utils::write.table(data, connection, sep = ",", eol = "\n", row.names = FALSE,
                     quote = which(text_columns), qmethod = "double", na = "NA")
}

publish_benchmark_result_stage <- function(stage, destination) {
  file.rename(stage, destination)
}
