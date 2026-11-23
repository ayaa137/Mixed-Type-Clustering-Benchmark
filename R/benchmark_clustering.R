benchmark_methods <- c("huang", "gower_kproto", "gower_pam")

benchmark_dataset_paths <- function(dataset_id) {
  if (length(dataset_id) != 1L || !isTRUE(grepl("^bench_s[0-9]{3}_r[0-9]{2,}$", dataset_id))) {
    stop("Invalid benchmark dataset ID.", call. = FALSE)
  }
  prefix <- file.path("data/simulated", dataset_id)
  c(features = paste0(prefix, "_features.csv"), labels = paste0(prefix, "_labels.csv"),
    metadata = paste0(prefix, "_metadata.yml"), manifest = paste0(prefix, "_manifest.csv"))
}

benchmark_hash <- function(path) digest::digest(path, algo = "sha256", file = TRUE)

benchmark_input_records <- function(paths, root) {
  lapply(as.list(paths), function(path) {
    list(path = path, sha256 = benchmark_hash(file.path(root, path)))
  })
}

verify_benchmark_inputs <- function(dataset_id, roles, root) {
  paths <- benchmark_dataset_paths(dataset_id)
  manifest <- utils::read.csv(file.path(root, paths[["manifest"]]), colClasses = "character")
  if (!identical(names(manifest), c("dataset_id", "file_role", "relative_path", "sha256")) ||
      nrow(manifest) != 3L || anyNA(manifest) || !all(manifest$dataset_id == dataset_id) ||
      !setequal(manifest$file_role, names(paths)[1:3]) ||
      !identical(manifest$relative_path, unname(paths[manifest$file_role])) ||
      !all(grepl("^[0-9a-f]{64}$", manifest$sha256))) {
    stop("Invalid dataset manifest for ", dataset_id, ".", call. = FALSE)
  }
  # Hash only the requested artifacts. Clustering never opens the labels file.
  inputs <- benchmark_input_records(paths[roles], root)
  expected <- manifest$sha256[match(roles, manifest$file_role)]
  actual <- vapply(inputs, function(input) input$sha256, character(1), USE.NAMES = FALSE)
  if (!identical(actual, expected)) {
    stop("Dataset manifest SHA-256 mismatch for ", paste(roles[actual != expected], collapse = ", "),
         ".", call. = FALSE)
  }
  c(inputs, benchmark_input_records(paths["manifest"], root))
}

load_benchmark_clustering_data <- function(dataset_id, root = ".") {
  inputs <- verify_benchmark_inputs(dataset_id, c("features", "metadata"), root)
  metadata <- yaml::read_yaml(file.path(root, inputs$metadata$path), eval.expr = FALSE)
  scenario_id <- sub("_r[0-9]+$", "", dataset_id)
  repetition <- as.integer(sub("^.*_r", "", dataset_id))
  n <- metadata$n
  p <- metadata$p
  k <- metadata$K
  seed <- metadata$seed
  schema <- metadata$transformation$features
  if (!identical(metadata$dataset_id, dataset_id) || !identical(metadata$scenario_id, scenario_id) ||
      !isTRUE(metadata$repetition == repetition) || !is.integer(n) || length(n) != 1L ||
      !is.integer(p) || length(p) != 1L || !is.integer(k) || length(k) != 1L ||
      !is.integer(seed) || length(seed) != 1L || anyNA(c(n, p, k, seed)) ||
      k < 2L || k >= n || p < 2L || seed < 0L || seed > .Machine$integer.max - 100000L ||
      !is.list(schema) || is.null(names(schema)) || length(schema) != p ||
      anyDuplicated(names(schema)) || any(!grepl("^(numeric|categorical|ordinal)_[1-9][0-9]*$",
                                                names(schema)))) {
    stop("Invalid dataset identity, dimensions, seed or feature schema.", call. = FALSE)
  }
  features <- utils::read.csv(file.path(root, inputs$features$path), colClasses = "character",
                              check.names = FALSE, row.names = NULL)
  if (nrow(features) != n || !identical(names(features), names(schema))) {
    stop("Feature CSV rows or columns differ from its dataset schema.", call. = FALSE)
  }
  for (column in names(schema)) {
    spec <- schema[[column]]
    value <- features[[column]]
    type <- sub("_[0-9]+$", "", column)
    ordered <- type == "ordinal"
    if (!identical(spec$type, type) || !identical(spec$ordered, ordered) || anyNA(value)) {
      stop("Unexpected type, ordering or missing values for ", column, ".", call. = FALSE)
    }
    if (type == "numeric") {
      value <- suppressWarnings(as.numeric(value))
      if (any(!is.finite(value)) || diff(range(value)) == 0) {
        stop("Expected finite, varying values for ", column, ".", call. = FALSE)
      }
    } else {
      prefix <- if (ordered) "ord_" else "cat_"
      if (length(spec$levels) < 2L ||
          !identical(spec$levels, paste0(prefix, seq_along(spec$levels))) ||
          !setequal(value, spec$levels)) {
        stop("Unexpected or unpopulated factor levels for ", column, ".", call. = FALSE)
      }
      value <- factor(value, levels = spec$levels, ordered = ordered)
    }
    features[[column]] <- value
  }
  list(features = features, observation_id = seq_len(n), dataset_id = dataset_id,
       scenario_id = scenario_id, repetition = repetition, generation_seed = seed,
       K = k, inputs = inputs)
}

benchmark_valid_partition <- function(assignment, n, k) {
  is.numeric(assignment) && length(assignment) == n && !anyNA(assignment) &&
    setequal(unique(assignment), seq_len(k))
}

fit_benchmark_clustering_method <- function(features, method, k, seed) {
  method <- match.arg(method, benchmark_methods)
  weights <- rep(1, ncol(features))
  is_kproto <- method != "gower_pam"
  package <- if (is_kproto) "clustMixType" else "cluster"
  parameters <- if (is_kproto) {
    list(k = k, type = if (method == "huang") "huang" else "gower",
         nstart = 20L, iter.max = 100L, init = NULL,
         lambda = if (method == "huang") NULL else weights,
         na.rm = "no", keep.data = FALSE, verbose = FALSE)
  } else {
    list(daisy = list(metric = "gower", stand = FALSE, weights = weights, type = list()),
         pam = list(k = k, diss = TRUE, variant = "original", medoids = NULL,
                    do.swap = TRUE, cluster.only = TRUE, keep.diss = FALSE,
                    keep.data = FALSE, trace.lev = 0L))
  }
  ordinal_handling <- switch(method,
    huang = "Ordered factors retained as input; Huang distance uses nominal simple matching.",
    gower_kproto = "Ordered factors use range-normalized empirical ranks with average ranks for ties.",
    gower_pam = "daisy uses ordered factor level codes, then range-normalizes them.")
  gower_configuration <- switch(method,
    huang = NULL,
    gower_kproto = list(metric = "kproto Gower", lambda = weights,
                        numeric = "Range normalization", nominal = "Simple matching"),
    gower_pam = list(metric = "daisy Gower", weights = weights,
                     numeric = "Range normalization", nominal = "Simple matching"))
  result <- list(
    method = method, seed = if (is_kproto) seed else NULL,
    rng = if (is_kproto) c("Mersenne-Twister", "Inversion", "Rejection") else NULL,
    parameters = parameters, ordinal_handling = ordinal_handling, gower = gower_configuration,
    package_versions = stats::setNames(list(NA_character_), package),
    status = "failure", warnings = character(), messages = character(), errors = character(),
    assignment = rep(NA_integer_, nrow(features))
  )
  started <- proc.time()[["elapsed"]]
  tryCatch(withCallingHandlers({
    result$package_versions[[package]] <- as.character(utils::packageVersion(package))
    if (is_kproto) {
      RNGkind("Mersenne-Twister", "Inversion", "Rejection")
      set.seed(seed)
      fit <- do.call(clustMixType::kproto, c(list(x = features), parameters))
      assignment <- fit$cluster
      result$effective_lambda <- fit$lambda
      result$iterations <- fit$iter
      result$converged <- isTRUE(tail(fit$trace$moved, 1L) == 0L)
      if (!result$converged) warning("Selected k-prototypes fit did not report convergence.",
                                     call. = FALSE)
    } else {
      dissimilarity <- do.call(cluster::daisy, c(list(x = features), parameters$daisy))
      if (any(!is.finite(dissimilarity))) stop("Non-finite Gower dissimilarity.", call. = FALSE)
      assignment <- do.call(cluster::pam, c(list(x = dissimilarity), parameters$pam))
    }
    if (!benchmark_valid_partition(assignment, nrow(features), k)) {
      stop("Method did not return a complete partition with the requested K.", call. = FALSE)
    }
    result$assignment <- as.integer(assignment)
    result$status <- "success"
  }, warning = function(condition) {
    result$warnings <<- c(result$warnings, conditionMessage(condition))
    invokeRestart("muffleWarning")
  }, message = function(condition) {
    result$messages <<- c(result$messages, conditionMessage(condition))
    invokeRestart("muffleMessage")
  }), error = function(condition) {
    result$errors <<- c(result$errors, conditionMessage(condition))
  })
  result$runtime_seconds <- unname(proc.time()[["elapsed"]] - started)
  result
}

write_benchmark_results <- function(data, metadata, csv, yml, root) {
  paths <- file.path(root, c(csv, yml))
  output <- dirname(paths[1L])
  dir.create(output, recursive = TRUE, showWarnings = FALSE)
  staged <- tempfile(c(".benchmark_csv_", ".benchmark_yml_"), tmpdir = output)
  on.exit(unlink(staged))
  utils::write.csv(data, staged[1L], row.names = FALSE, na = "NA")
  metadata$output <- list(path = csv, sha256 = benchmark_hash(staged[1L]))
  yaml::write_yaml(metadata, staged[2L], precision = 17)
  # Publish the provenance record last. Readers can detect an unmatched pair
  # from the recorded CSV hash if publication is interrupted.
  for (i in seq_along(paths)) {
    if (!file.rename(staged[i], paths[i])) {
      stop("Could not publish benchmark result: ", paths[i], call. = FALSE)
    }
  }
  invisible(metadata)
}

run_benchmark_clustering <- function(dataset_id, root = ".") {
  dataset <- load_benchmark_clustering_data(dataset_id, root)
  seed <- dataset$generation_seed + 100000L
  runs <- stats::setNames(lapply(benchmark_methods, function(method) {
    fit_benchmark_clustering_method(dataset$features, method, dataset$K, seed)
  }), benchmark_methods)
  assignments <- data.frame(dataset_id = dataset_id, observation_id = dataset$observation_id)
  for (method in benchmark_methods) {
    assignments[[paste0(method, "_cluster")]] <- runs[[method]]$assignment
  }
  metadata <- list(
    dataset_id = dataset_id, scenario_id = dataset$scenario_id, repetition = dataset$repetition,
    generation_seed = dataset$generation_seed, observations = nrow(dataset$features),
    clusters_requested = dataset$K, feature_columns = names(dataset$features),
    true_labels_used = FALSE, observation_id_contract = "1-based feature CSV data row number",
    seed_rule = "Reset generation seed + 100000 for each k-prototypes fit; PAM BUILD + SWAP is deterministic.",
    runtime_definition = paste("Elapsed seconds per clustering method, including package loading,",
                               "seed setup and fit; PAM includes daisy; excludes file I/O."),
    software = list(R = as.character(getRversion()), yaml = as.character(utils::packageVersion("yaml")),
                    digest = as.character(utils::packageVersion("digest"))),
    inputs = dataset$inputs,
    methods = lapply(runs, function(run) run[names(run) != "assignment"])
  )
  prefix <- file.path("results/runs", dataset_id)
  write_benchmark_results(assignments, metadata, paste0(prefix, "_cluster_assignments.csv"),
                          paste0(prefix, "_clustering_metadata.yml"), root)
}
