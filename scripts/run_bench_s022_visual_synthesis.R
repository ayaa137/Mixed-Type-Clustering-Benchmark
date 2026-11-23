# Source from the repository root. All entry points return in-memory results.
source("R/benchmark_manifest.R")
source("R/benchmark_visualization.R")
source("R/benchmark_result_bundle.R")

s022_ids <- sprintf("bench_s022_r%02d", 1:5)
s022_methods <- c("famd", "umap")
s022_settings <- list(seed = 20261119L, fitted_neighbors = 15L, evaluation_k = 15L)

s022_verify_file <- function(root, path, expected) {
  if (!benchmark_manifest_string(expected) || !grepl("^[a-f0-9]{64}$", expected)) {
    stop("Missing or invalid pinned SHA-256 for ", path)
  }
  file <- benchmark_input_path(root, path)
  if (!identical(unname(tools::sha256sum(file)), expected)) stop("SHA-256 mismatch: ", path)
  file
}

read_s022_archive <- function(root, dataset, case, registry_sha256) {
  directory <- "results/visual_evaluation/cross_scenario/eight-case-r01"
  id <- s022_ids[[1L]]
  filename <- paste0(id, ".rds")
  metadata_file <- s022_verify_file(root, paste0(directory, "/run_metadata.yml"),
    "32d14f920a49de72e3a221918290134be8964c6dbc55a39f64a1ed875f4904b9")
  metadata <- yaml::read_yaml(metadata_file, eval.expr = FALSE)
  original <- metadata$cases[[id]]
  archive_path <- paste0(directory, "/", filename)
  if (!identical(case$archive_path, archive_path) ||
      !identical(case$archive_sha256, metadata$outputs[[filename]]) ||
      !identical(original$status, "success") ||
      !identical(original$source$manifest_sha256, case$manifest_sha256) ||
      !identical(original$source$feature_sha256, dataset$feature_sha256) ||
      !identical(original$source$registry_sha256, registry_sha256) ||
      !identical(original$scenario, dataset$metadata$scenario) ||
      !identical(original$generation_seed, case$generation_seed) ||
      !identical(original$settings$umap$seed, s022_settings$seed) ||
      !identical(original$settings$umap$n_neighbors, s022_settings$fitted_neighbors)) {
    stop("Archived r01 provenance or settings mismatch.")
  }
  archive <- readRDS(s022_verify_file(root, archive_path, case$archive_sha256))
  comparison <- utils::read.csv(s022_verify_file(root, paste0(directory, "/comparison.csv"),
    metadata$outputs[["comparison.csv"]]), check.names = FALSE)
  rows <- comparison[comparison$dataset_id == id, ]
  if (!identical(rows$method, s022_methods) || !all(rows$k == s022_settings$evaluation_k) ||
      !isTRUE(all.equal(rows, archive$summary, check.attributes = FALSE, tolerance = 1e-14)) ||
      !all(vapply(archive$coordinates[s022_methods], function(x) {
        identical(x$observation_id, dataset$observation_id) &&
          all(is.finite(x$dim_1)) && all(is.finite(x$dim_2))
      }, logical(1)))) stop("Archived r01 coordinates or metrics mismatch.")
  list(rows = archive$summary, coordinates = archive$coordinates, provenance = original,
       archive_sha256 = case$archive_sha256)
}

preflight_s022_visual_synthesis <- function(path, root = ".", archive_root = ".") {
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  archive_root <- normalizePath(archive_root, winslash = "/", mustWork = TRUE)
  manifest <- yaml::read_yaml(benchmark_input_path(root, path), eval.expr = FALSE)
  registry_hash <- "06c24bb0d7c21d665170f38c3067c20dafc9a205977353f4ddf919cdf4233f70"
  if (!benchmark_manifest_mapping(manifest, c("schema_version", "scenario_id",
                                                "registry_sha256", "cases")) ||
      !identical(manifest$schema_version, "1.0") ||
      !identical(manifest$scenario_id, "bench_s022") ||
      !identical(manifest$registry_sha256, registry_hash) ||
      !is.list(manifest$cases) || !identical(sort(names(manifest$cases)), s022_ids)) {
    stop("Expected schema 1.0 with exactly the five registered s022 cases and pinned registry.")
  }
  s022_verify_file(root, "config/scenario_registry.csv", registry_hash)
  cases <- lapply(seq_along(s022_ids), function(i) {
    id <- s022_ids[[i]]
    entry <- manifest$cases[[id]]
    fields <- c("repetition", "generation_seed", "manifest_path", "manifest_sha256",
                "feature_sha256", "mode")
    if (i == 1L) fields <- c(fields, "archive_path", "archive_sha256")
    expected_path <- paste0("data/simulated/", id, "/manifest.yml")
    if (!benchmark_manifest_mapping(entry, fields) ||
        !identical(entry$manifest_path, expected_path) || !identical(entry$repetition, i) ||
        !identical(entry$generation_seed, 20262200L + i) ||
        !identical(entry$mode, if (i == 1L) "archive" else "fit")) {
      stop("Invalid case specification for ", id)
    }
    s022_verify_file(root, entry$manifest_path, entry$manifest_sha256)
    dataset <- read_benchmark_features(entry$manifest_path, root)
    s022_verify_file(root, dataset$metadata$feature_path, entry$feature_sha256)
    if (!identical(dataset$dataset_id, id) || !identical(dataset$repetition, i) ||
        !identical(dataset$observation_id, 1:100) ||
        !identical(dataset$feature_sha256, entry$feature_sha256)) {
      stop("Feature identity or observation IDs mismatch for ", id)
    }
    list(dataset = dataset, input = entry)
  })
  names(cases) <- s022_ids
  baseline <- read_s022_archive(archive_root, cases[[1L]]$dataset, cases[[1L]]$input, registry_hash)
  list(cases = cases, baseline = baseline, registry_sha256 = registry_hash)
}

summarize_s022_projection <- function(dataset, coordinates) {
  ids <- dataset$observation_id
  if (!identical(coordinates$observation_id, ids)) stop("Embedding observation IDs mismatch.")
  local <- benchmark_knn_preservation(dataset$features, ids, coordinates,
                                      k = s022_settings$evaluation_k)$summary
  # The paired production helper requires both coordinate slots. Supplying the
  # same projection in each slot permits independent evaluation of either method.
  saved <- list(dataset_id = dataset$dataset_id, observation_id = ids,
                provenance = list(feature_sha256 = dataset$feature_sha256),
                coordinates = list(famd = coordinates, umap = coordinates))
  ranks <- benchmark_pairwise_distance_ranks(dataset, saved)
  rho <- stats::cor(ranks$gower_rank, ranks$famd_rank)
  if (!is.finite(rho)) stop("Nonfinite pairwise rank agreement.")
  c(mean_preservation = local[["mean"]], median_preservation = local[["median"]],
    minimum_preservation = local[["minimum"]], p10_preservation = local[["p10"]],
    spearman = rho)
}

run_bench_s022_visual_synthesis <- function(path, root = ".", archive_root = ".") {
  inputs <- preflight_s022_visual_synthesis(path, root, archive_root)
  metrics <- c("mean_preservation", "median_preservation", "minimum_preservation",
               "p10_preservation", "spearman")
  capture <- function(operation) {
    warnings <- character()
    value <- tryCatch(withCallingHandlers(operation(), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
      invokeRestart("muffleWarning")
    }), error = identity)
    list(value = value, warnings = warnings)
  }
  values <- lapply(s022_ids, function(id) {
    dataset <- inputs$cases[[id]]$dataset
    archived <- identical(id, s022_ids[[1L]])
    fit <- if (!archived) capture(function() fit_benchmark_embeddings(
      dataset, umap_seed = s022_settings$seed, umap_n_neighbors = s022_settings$fitted_neighbors))
    if (!archived && !inherits(fit$value, "error") &&
        (!identical(fit$value$dataset_id, id) ||
         !identical(fit$value$feature_sha256, dataset$feature_sha256))) {
      fit$value <- simpleError("Fitted dataset ID or feature hash mismatch.")
    }
    diagnostics <- lapply(s022_methods, function(method) {
      if (archived) {
        rows <- inputs$baseline$rows
        result <- list(value = unlist(rows[rows$method == method, metrics]), warnings = character())
      } else if (inherits(fit$value, "error")) {
        result <- fit
      } else {
        result <- capture(function() summarize_s022_projection(dataset, fit$value[[method]]$coordinates))
        result$warnings <- c(fit$warnings, result$warnings)
      }
      failed <- inherits(result$value, "error")
      list(status = if (failed) "failed" else "success",
           stage = if (archived) "archive" else if (inherits(fit$value, "error")) "joint_fit" else "diagnostics",
           metrics = if (failed) setNames(rep(NA_real_, length(metrics)), metrics) else result$value,
           warnings = result$warnings, error = if (failed) conditionMessage(result$value) else "")
    })
    names(diagnostics) <- s022_methods
    list(diagnostics = diagnostics,
         coordinates = if (archived) inputs$baseline$coordinates else if (!inherits(fit$value, "error"))
           lapply(fit$value[s022_methods], function(x) x$coordinates),
         settings = if (archived) inputs$baseline$provenance$settings else if (!inherits(fit$value, "error"))
           fit$value$metadata)
  })
  names(values) <- s022_ids
  rows <- lapply(s022_ids, function(id) {
    row <- list(dataset_id = id, feature_sha256 = inputs$cases[[id]]$dataset$feature_sha256)
    for (method in s022_methods) {
      result <- values[[id]]$diagnostics[[method]]
      fields <- c(list(status = result$status), as.list(result$metrics))
      row[paste(method, names(fields), sep = "_")] <- fields
    }
    row$local_difference <- row$umap_mean_preservation - row$famd_mean_preservation
    row$global_difference <- row$umap_spearman - row$famd_spearman
    as.data.frame(row)
  })
  summaries <- do.call(rbind, rows)
  paired <- do.call(rbind, lapply(c("local_difference", "global_difference"), function(metric) {
    x <- summaries[[metric]]
    x <- x[is.finite(x)]
    bounds <- if (length(x)) range(x) else rep(NA_real_, 2L)
    data.frame(metric = metric, pairs = length(x),
               famd_success = sum(summaries$famd_status == "success"),
               umap_success = sum(summaries$umap_status == "success"),
               median = if (length(x)) median(x) else NA_real_,
               minimum = bounds[1], maximum = bounds[2], range = diff(bounds),
               sample_sd = if (length(x) > 1L) stats::sd(x) else NA_real_)
  }))
  list(summary = summaries, paired = paired, cases = values, settings = s022_settings,
       inputs = lapply(inputs$cases, function(x) x$input),
       registry_sha256 = inputs$registry_sha256, archive_provenance = inputs$baseline$provenance,
       numerical_status = "pending")
}

join_s022_numerical <- function(visual, run_ids = character(), root = ".") {
  if (!identical(visual$summary$dataset_id, s022_ids) || !is.character(run_ids) ||
      anyNA(run_ids) || anyDuplicated(names(run_ids)) ||
      length(names(run_ids)) != length(run_ids) || !all(names(run_ids) %in% s022_ids)) {
    stop("Expected five visual case rows and run IDs named by known dataset ID.")
  }
  joined <- lapply(s022_ids, function(id) {
    if (!id %in% names(run_ids)) return(list(status = "pending"))
    run <- run_ids[[id]]
    tryCatch({
      relative <- benchmark_result_path(id, run)
      if (!file.exists(file.path(root, relative))) return(list(status = "pending", run_id = run))
      bundle <- read_benchmark_result_bundle(id, run, root)
      expected <- visual$summary$feature_sha256[visual$summary$dataset_id == id]
      assignments <- bundle$assignments
      methods <- c("huang", "gower_kproto", "gower_pam")
      coverage <- vapply(methods, function(method) {
        identical(sort(assignments$observation_id[assignments$method == method]), 1:100)
      }, logical(1))
      if (!identical(bundle$metadata$dataset_id, id) ||
          !identical(tolower(bundle$metadata$inputs$features$sha256), expected) ||
          !all(coverage)) stop("Numerical identity, feature hash or observation IDs mismatch.")
      list(status = "available", run_id = run, metrics = bundle$metrics, assignments = assignments)
    }, error = function(e) list(status = "invalid", run_id = run, error = conditionMessage(e)))
  })
  setNames(joined, s022_ids)
}
