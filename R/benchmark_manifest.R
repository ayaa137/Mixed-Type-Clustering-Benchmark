# Read a version 1.0 benchmark dataset without running any fit or generation.
read_benchmark_manifest <- function(path, root = ".") {
  read_benchmark_dataset(path, root, validate_truth = TRUE)
}

# Load fit inputs without opening the true-label CSV.
read_benchmark_features <- function(path, root = ".") {
  read_benchmark_dataset(path, root, validate_truth = FALSE)
}

read_benchmark_dataset <- function(path, root, validate_truth) {
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  manifest <- yaml::read_yaml(benchmark_input_path(root, path), eval.expr = FALSE)
  fields <- c("schema_version", "dataset_id", "scenario_id", "scenario_number",
              "repetition", "scenario", "generation", "features", "files")
  if (!benchmark_manifest_mapping(manifest, fields) ||
      !identical(manifest$schema_version, "1.0")) {
    stop("Expected benchmark manifest schema_version '1.0'.", call. = FALSE)
  }

  integer_in <- function(value, lower, upper) {
    is.numeric(value) && length(value) == 1L && is.finite(value) &&
      value == trunc(value) && value >= lower && value <= upper
  }
  number <- manifest$scenario_number
  repetition <- manifest$repetition
  if (!integer_in(number, 1L, 96L) || !integer_in(repetition, 1L, 10L)) {
    stop("Invalid scenario_number or repetition.", call. = FALSE)
  }
  registry <- utils::read.csv(benchmark_input_path(root, "config/scenario_registry.csv"),
                              stringsAsFactors = FALSE)
  scenario <- registry[which(registry$scenario_number == number), , drop = FALSE]
  scenario_id <- sprintf("bench_s%03d", number)
  dataset_id <- sprintf("%s_r%02d", scenario_id, repetition)
  if (nrow(scenario) != 1L || !identical(scenario$scenario_id, scenario_id) ||
      !identical(manifest$scenario_id, scenario_id) ||
      !identical(manifest$dataset_id, dataset_id)) {
    stop("Manifest identity does not match the scenario registry.", call. = FALSE)
  }

  expected <- list(n_observations = scenario$n, n_features = scenario$p,
                   n_clusters = scenario$K, variable_composition = scenario$composition,
                   cluster_overlap = scenario$BarOmega, cluster_balance = scenario$PiLow)
  if (!benchmark_manifest_mapping(manifest$scenario, names(expected)) ||
      !all(vapply(names(expected), function(field) {
        value <- manifest$scenario[[field]]
        reference <- expected[[field]]
        if (is.numeric(reference)) {
          is.numeric(value) && length(value) == 1L && isTRUE(value == reference)
        } else {
          identical(value, reference)
        }
      }, logical(1)))) {
    stop("Manifest scenario parameters do not match the registry.", call. = FALSE)
  }
  seed <- 20260000L + number * 100L + repetition
  if (!benchmark_manifest_mapping(manifest$generation, c("seed", "rng_kind")) ||
      !integer_in(manifest$generation$seed, seed, seed) ||
      !is.character(manifest$generation$rng_kind) || length(manifest$generation$rng_kind) != 3L ||
      anyNA(manifest$generation$rng_kind) || any(!nzchar(trimws(manifest$generation$rng_kind)))) {
    stop("Invalid generation seed or RNG kinds.", call. = FALSE)
  }

  schema <- manifest$features
  if (!is.list(schema) || length(schema) != scenario$p ||
      !is.null(names(schema)) ||
      !all(vapply(schema, benchmark_manifest_mapping, logical(1), fields = c("name", "type")))) {
    stop("Feature schema must describe every registry feature.", call. = FALSE)
  }
  feature_names <- vapply(schema, function(feature) {
    if (!benchmark_manifest_string(feature$name)) {
      stop("Invalid feature name.", call. = FALSE)
    }
    feature$name
  }, character(1))
  types <- vapply(schema, function(feature) {
    if (!benchmark_manifest_string(feature$type) ||
        !feature$type %in% c("numeric", "categorical", "ordinal")) {
      stop("Invalid declared feature type.", call. = FALSE)
    }
    feature$type
  }, character(1))
  counts <- c(sum(types == "numeric"), sum(types == "categorical"), sum(types == "ordinal"))
  if (anyDuplicated(feature_names) ||
      any(feature_names %in% c("observation_id", "true_cluster", "predicted_cluster")) ||
      !identical(counts, c(scenario$n_numeric, scenario$n_nominal, scenario$n_ordinal))) {
    stop("Feature names or type counts do not match the benchmark schema.", call. = FALSE)
  }
  for (i in which(types != "numeric")) {
    feature <- schema[[i]]
    ordered <- types[i] == "ordinal"
    levels <- feature$levels
    level_count <- if (ordered) 8L else 4L
    if (!benchmark_manifest_mapping(feature, c("levels", "ordered")) ||
        !identical(feature$ordered, ordered) || !is.character(levels) ||
        length(levels) != level_count) {
      stop("Invalid factor levels or ordered flag for ", feature_names[i], ".", call. = FALSE)
    }
    # The unique sequence in YAML declares the low-to-high order for ordinal levels.
    if (anyNA(levels) || anyDuplicated(levels) ||
        any(!nzchar(trimws(levels)) | levels == "NA")) {
      stop("Invalid factor levels for ", feature_names[i], ".", call. = FALSE)
    }
  }
  for (i in which(types == "numeric")) {
    if (!is.null(schema[[i]]$levels) || !is.null(schema[[i]]$ordered)) {
      stop("Numeric features must not declare factor levels or ordering.", call. = FALSE)
    }
  }

  required_inputs <- if (validate_truth) c("features", "true_labels") else "features"
  if (!benchmark_manifest_mapping(manifest$files, required_inputs)) {
    stop("Missing manifest input files.", call. = FALSE)
  }
  dataset_dir <- paste0("data/simulated/", dataset_id, "/")
  features <- read_benchmark_csv(root, manifest$files$features, paste0(dataset_dir, "features.csv"))
  if (validate_truth) {
    labels <- read_benchmark_csv(root, manifest$files$true_labels, paste0(dataset_dir, "true_labels.csv"))
  }
  if (nrow(features) != scenario$n || !identical(names(features), feature_names)) {
    stop("Feature CSV dimensions or column order do not match the manifest.", call. = FALSE)
  }
  for (i in seq_along(schema)) {
    values <- features[[i]]
    if (types[i] == "numeric") {
      values <- suppressWarnings(as.numeric(values))
      if (any(!is.finite(values))) {
        stop("Invalid or missing numeric values in ", feature_names[i], ".", call. = FALSE)
      }
    } else {
      if (anyNA(values) || !all(values %in% schema[[i]]$levels)) {
        stop("Missing or unknown factor level in ", feature_names[i], ".", call. = FALSE)
      }
      values <- factor(values, levels = schema[[i]]$levels, ordered = schema[[i]]$ordered)
    }
    features[[i]] <- values
  }

  ids <- seq_len(scenario$n)
  result <- list(features = features, observation_id = ids,
                 dataset_id = dataset_id, scenario_id = scenario_id,
                 scenario_number = as.integer(number), repetition = as.integer(repetition),
                 metadata = manifest)
  if (validate_truth) {
    validate_benchmark_truth(labels, ids, scenario$K)
  } else {
    result$K <- scenario$K
    result$feature_sha256 <- tolower(manifest$files$features$sha256)
    result$metadata <- manifest[c("schema_version", "scenario", "features")]
    result$metadata$feature_path <- manifest$files$features$path
  }
  result
}

benchmark_manifest_string <- function(value) {
  is.character(value) && length(value) == 1L && !is.na(value) &&
    nzchar(value) && identical(trimws(value), value)
}

benchmark_manifest_mapping <- function(value, fields) {
  is.list(value) && !anyDuplicated(names(value)) && all(fields %in% names(value))
}

benchmark_input_path <- function(root, path) {
  if (!benchmark_manifest_string(path) || grepl("[\\\\:]|^/|/$|//", path) ||
      any(strsplit(path, "/", fixed = TRUE)[[1]] %in% c(".", ".."))) {
    stop("Expected a safe repository-relative input path.", call. = FALSE)
  }
  resolved <- normalizePath(file.path(root, path), winslash = "/", mustWork = TRUE)
  prefix <- paste0(sub("/$", "", root), "/")
  if (.Platform$OS.type == "windows") {
    prefix <- tolower(prefix)
    target <- tolower(resolved)
  } else {
    target <- resolved
  }
  if (!startsWith(target, prefix) || dir.exists(resolved)) {
    stop("Input path must resolve to a file inside the repository.", call. = FALSE)
  }
  resolved
}

read_benchmark_csv <- function(root, input, expected_path) {
  if (!benchmark_manifest_mapping(input, c("path", "sha256")) ||
      !identical(input$path, expected_path)) {
    stop("Manifest input path must be ", expected_path, ".", call. = FALSE)
  }
  path <- benchmark_input_path(root, input$path)
  if (!benchmark_manifest_string(input$sha256) || !grepl("^[[:xdigit:]]{64}$", input$sha256) ||
      !identical(unname(tools::sha256sum(path)), tolower(input$sha256))) {
    stop("SHA-256 mismatch for ", expected_path, ".", call. = FALSE)
  }
  utils::read.csv(path, colClasses = "character", check.names = FALSE, row.names = NULL,
                  na.strings = c("", "NA"), fill = FALSE)
}

benchmark_csv_integers <- function(values) {
  values[!grepl("^[1-9][0-9]*$", values)] <- NA_character_
  suppressWarnings(as.integer(values))
}

validate_benchmark_truth <- function(labels, ids, K) {
  if (!identical(names(labels), c("observation_id", "true_cluster")) || nrow(labels) != length(ids)) {
    stop("True-label CSV dimensions or columns are invalid.", call. = FALSE)
  }
  label_ids <- benchmark_csv_integers(labels$observation_id)
  true_clusters <- benchmark_csv_integers(labels$true_cluster)
  if (anyNA(label_ids) || anyDuplicated(label_ids) || !setequal(label_ids, ids)) {
    stop("True-label observation IDs must match the feature rows exactly.", call. = FALSE)
  }
  if (anyNA(true_clusters) || !setequal(true_clusters, seq_len(K))) {
    stop("True labels must contain exactly the registry generating clusters.", call. = FALSE)
  }
}
