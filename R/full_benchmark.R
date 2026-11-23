# Sources: benchmark_generation.R, benchmark_clustering.R, metrics.R,
# benchmark_metrics.R and benchmark_registry.R.
full_benchmark_paths <- function(id) {
  list(
    generation = benchmark_dataset_paths(id),
    clustering = stats::setNames(
      file.path("results/runs", paste0(id, c("_cluster_assignments.csv", "_clustering_metadata.yml"))),
      c("assignments", "clustering_metadata")
    ),
    evaluation = stats::setNames(
      file.path("results/metrics", paste0(id, c("_clustering_metrics.csv", "_evaluation_metadata.yml"))),
      c("metrics", "evaluation_metadata")
    )
  )
}

validate_full_generation <- function(run, root, paths) {
  id <- run$dataset_id
  inputs <- verify_benchmark_inputs(id, c("features", "metadata", "labels"), root)
  metadata <- yaml::read_yaml(file.path(root, paths[["metadata"]]), eval.expr = FALSE)
  generation <- metadata$generation
  mix <- generation$parameters$MixSim
  expected <- list(dataset_id = id, scenario_id = run$scenario_id, repetition = run$repetition,
                   seed = run$generation_seed, K = run$K, n = run$n, p = run$p,
                   composition = run$composition)
  pi <- generation$mixing_proportions
  if (!identical(metadata[names(expected)], expected) ||
      !identical(metadata$transformation$labels_used, FALSE) ||
      !identical(mix$K, run$K) || !identical(mix$p, run$p) ||
      !isTRUE(generation$parameters$simdataset$n == run$n) ||
      !isTRUE(mix$BarOmega == run$BarOmega && generation$requested_BarOmega == run$BarOmega) ||
      !isTRUE(mix$PiLow == run$PiLow && generation$PiLow == run$PiLow) ||
      !identical(generation$overlap_tolerance, 1e-6) ||
      !isTRUE(abs(generation$achieved_BarOmega - run$BarOmega) <= 1e-6) ||
      length(pi) != run$K || any(!is.finite(pi) | pi <= 0) || abs(sum(pi) - 1) > 1e-12 ||
      (run$PiLow == 1 && any(abs(pi - 1 / run$K) > 1e-12)) ||
      (run$PiLow < 1 && (min(pi) < run$PiLow - 1e-12 || diff(range(pi)) <= 1e-12))) {
    stop("Generation metadata or mixing proportions differ from the run plan.", call. = FALSE)
  }
  data <- load_benchmark_clustering_data(id, root)
  nominal <- switch(run$composition, C = run$p - 1L, O = 0L, E = (run$p - 1L) %/% 2L)
  ordinal <- run$p - 1L - nominal
  names_for <- function(prefix, count) {
    if (count) paste0(prefix, seq_len(count)) else character()
  }
  expected_columns <- c("numeric_1", names_for("categorical_", nominal), names_for("ordinal_", ordinal))
  factors <- data$features[-1L]
  level_counts <- c(rep(4L, nominal), rep(8L, ordinal))
  if (!identical(names(data$features), expected_columns) ||
      !identical(unname(lengths(lapply(factors, levels))), level_counts) ||
      !all(vapply(factors, function(x) diff(range(table(x))) <= 1L, logical(1)))) {
    stop("Feature schema or factor level counts differ from the run plan.", call. = FALSE)
  }
  labels <- utils::read.csv(file.path(root, paths[["labels"]]))
  if (!identical(names(labels), c("observation_id", "true_cluster")) ||
      !identical(labels$observation_id, seq_len(run$n)) ||
      !benchmark_valid_partition(labels$true_cluster, run$n, run$K) ||
      !identical(as.integer(unlist(generation$cluster_counts)), tabulate(labels$true_cluster, run$K))) {
    stop("Generating labels, observation ID alignment or cluster counts are invalid.", call. = FALSE)
  }
  list(inputs = inputs, labels = labels)
}

validate_full_clustering <- function(run, root, paths, generation) {
  inputs <- benchmark_input_records(paths, root)
  metadata <- yaml::read_yaml(file.path(root, paths[["clustering_metadata"]]), eval.expr = FALSE)
  expected <- list(dataset_id = run$dataset_id, scenario_id = run$scenario_id,
                   repetition = run$repetition, generation_seed = run$generation_seed,
                   observations = run$n, clusters_requested = run$K, true_labels_used = FALSE)
  if (!identical(metadata[names(expected)], expected) ||
      !identical(metadata$inputs, generation$inputs[c("features", "metadata", "manifest")]) ||
      !identical(metadata$output, inputs$assignments)) {
    stop("Clustering metadata or SHA-256 provenance does not match its inputs and outputs.",
         call. = FALSE)
  }
  assignments <- utils::read.csv(file.path(root, paths[["assignments"]]))
  if (!identical(assignments$observation_id, seq_len(run$n))) {
    stop("Clustering observation ID alignment does not match the run plan.", call. = FALSE)
  }
  if (!identical(names(metadata$methods), benchmark_methods)) {
    stop("Clustering metadata is missing method records.", call. = FALSE)
  }
  for (method in benchmark_methods) {
    record <- metadata$methods[[method]]
    partition <- assignments[[paste0(method, "_cluster")]]
    seed <- if (method == "gower_pam") NULL else run$generation_seed + 100000L
    if (!identical(record$seed, seed) ||
        !isTRUE(record$status %in% c("success", "failure")) ||
        (record$status == "success" && !benchmark_valid_partition(partition, run$n, run$K)) ||
        (record$status == "failure" && (!all(is.na(partition)) || !length(record$errors)))) {
      stop("Invalid partition, status or seed for ", method, ".", call. = FALSE)
    }
  }
  recomputed <- evaluate_benchmark_partitions(generation$labels, assignments, metadata)
  list(inputs = inputs, recomputed = recomputed, metadata = metadata)
}

validate_full_evaluation <- function(run, root, paths, generation, clustering) {
  metadata <- yaml::read_yaml(file.path(root, paths[["evaluation_metadata"]]), eval.expr = FALSE)
  expected <- list(dataset_id = run$dataset_id, scenario_id = run$scenario_id,
                   repetition = run$repetition, generation_seed = run$generation_seed,
                   observations = run$n)
  output <- benchmark_input_records(paths["metrics"], root)[[1L]]
  if (!identical(metadata[names(expected)], expected) ||
      !identical(metadata$inputs, c(generation$inputs, clustering$inputs)) ||
      !identical(metadata$output, output)) {
    stop("Evaluation metadata or SHA-256 provenance does not match its inputs and outputs.",
         call. = FALSE)
  }
  if (!identical(metadata$alignment$id_column, "observation_id") ||
      !identical(metadata$alignment$matched_rows, run$n)) {
    stop("Evaluation observation ID alignment metadata is invalid.", call. = FALSE)
  }
  saved <- utils::read.csv(file.path(root, paths[["metrics"]]),
                           colClasses = c(warnings = "character", errors = "character"))
  recomputed <- clustering$recomputed
  rownames(recomputed) <- NULL
  if (!isTRUE(all.equal(saved, recomputed, tolerance = 1e-14))) {
    stop("Saved metrics do not reproduce from the verified labels and assignments.", call. = FALSE)
  }
  saved
}

copy_full_stage_inputs <- function(paths, root, staging) {
  for (path in paths) {
    destination <- file.path(staging, path)
    dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
    if (!file.copy(file.path(root, path), destination)) {
      stop("Could not stage input ", path, ".", call. = FALSE)
    }
  }
}

publish_full_stage <- function(paths, staging, root) {
  # Check all existing files before publishing any missing siblings. An
  # interrupted publication can be resumed if its existing bytes agree.
  for (path in paths[file.exists(file.path(root, paths))]) {
    if (!identical(benchmark_hash(file.path(root, path)), benchmark_hash(file.path(staging, path)))) {
      stop("SHA-256 mismatch for existing partial artifact ", path, ".", call. = FALSE)
    }
  }
  for (path in paths[!file.exists(file.path(root, paths))]) {
    destination <- file.path(root, path)
    dir.create(dirname(destination), recursive = TRUE, showWarnings = FALSE)
    local_stage <- tempfile(".full_stage_", tmpdir = dirname(destination))
    copied <- file.copy(file.path(staging, path), local_stage)
    # Link within the destination filesystem. This publishes the complete file
    # atomically and fails if a destination appeared after the existence check.
    linked <- copied && suppressWarnings(file.link(local_stage, destination))
    unlink(local_stage)
    if (!linked) stop("Could not publish missing artifact ", path, ".", call. = FALSE)
  }
}

full_benchmark_state <- function(ids) {
  state <- data.frame(dataset_id = ids, generation_status = "pending",
                      clustering = "pending", evaluation_status = "pending")
  for (method in benchmark_methods) state[[paste0(method, "_status")]] <- "pending"
  state$failure_message <- ""
  state$invalid_artifacts <- 0L
  state$missing_artifacts <- 0L
  state$hash_failures <- 0L
  state$alignment_failures <- 0L
  state
}

process_full_benchmark_dataset <- function(run, root = ".", generate = TRUE) {
  id <- run$dataset_id
  paths <- full_benchmark_paths(id)
  state <- full_benchmark_state(id)
  failure_metrics <- data.frame(method = benchmark_methods, ari = NA_real_,
                                runtime_seconds = NA_real_, status = "pending",
                                warnings = "", errors = "")
  protected <- id %in% sprintf("bench_s022_r%02d", 1:5)
  reused <- TRUE
  phase <- "generation"
  status_columns <- c(generation = "generation_status", clustering = "clustering",
                      evaluation = "evaluation_status")
  complete <- function(which) all(file.exists(file.path(root, paths[[which]])))
  run_stage <- function(stage, make) {
    if (complete(stage)) return(invisible(NULL))
    reused <<- FALSE
    if (protected || !generate) {
      stop("Missing ", if (protected) "protected " else "", stage, " artifacts.", call. = FALSE)
    }
    staging <- tempfile(paste0(id, "_", stage, "_"))
    dir.create(staging)
    on.exit(unlink(staging, recursive = TRUE))
    make(staging)
    publish_full_stage(paths[[stage]], staging, root)
  }
  metrics <- tryCatch({
    run_stage("generation", function(staging) {
      scenario <- read_benchmark_plan_scenario(run$scenario_id)
      dataset <- generate_benchmark(scenario, run$repetition)
      write_benchmark_artifacts(dataset, staging, overwrite = FALSE)
      validate_full_generation(run, staging, paths$generation)
    })
    generation <- validate_full_generation(run, root, paths$generation)
    state$generation_status <- "complete"

    phase <- "clustering"
    run_stage("clustering", function(staging) {
      copy_full_stage_inputs(paths$generation[c("features", "metadata", "manifest")], root, staging)
      run_benchmark_clustering(id, staging)
      validate_full_clustering(run, staging, paths$clustering, generation)
    })
    clustering <- validate_full_clustering(run, root, paths$clustering, generation)
    state$clustering <- "complete"
    for (method in benchmark_methods) {
      state[[paste0(method, "_status")]] <- clustering$metadata$methods[[method]]$status
    }
    failure_metrics$runtime_seconds <- clustering$recomputed$runtime_seconds[
      match(benchmark_methods, clustering$recomputed$method)]

    phase <- "evaluation"
    run_stage("evaluation", function(staging) {
      copy_full_stage_inputs(c(paths$generation, paths$clustering), root, staging)
      run_benchmark_evaluation(id, staging)
      validate_full_evaluation(run, staging, paths$evaluation, generation, clustering)
    })
    saved <- validate_full_evaluation(run, root, paths$evaluation, generation, clustering)
    state$evaluation_status <- "complete"
    state$failure_message <- paste(unique(saved$errors[nzchar(saved$errors)]), collapse = "\n")
    saved
  }, error = function(error) {
    message <- conditionMessage(error)
    state[[status_columns[[phase]]]] <<- "failure"
    for (column in unname(status_columns)) {
      if (state[[column]] == "pending") state[[column]] <<- "blocked"
    }
    for (method in benchmark_methods) {
      column <- paste0(method, "_status")
      if (state[[column]] == "pending") state[[column]] <<- "blocked"
    }
    state$failure_message <<- message
    state$hash_failures <<- as.integer(grepl("SHA-256|provenance", message))
    state$alignment_failures <<- as.integer(grepl("observation ID|alignment", message))
    state$invalid_artifacts <<- as.integer(complete(phase) || state$hash_failures > 0L)
    failure_metrics$status <- paste0(phase, "_failure")
    failure_metrics$errors <- message
    failure_metrics
  })
  state$missing_artifacts <- sum(!file.exists(file.path(root, unlist(paths, use.names = FALSE))))
  attributes <- run[c("scenario_id", "dataset_id", "repetition", "generation_seed",
                      "K", "n", "p", "composition", "BarOmega", "PiLow")]
  metrics <- cbind(attributes[rep(1L, nrow(metrics)), , drop = FALSE],
                   metrics[c("method", "ari", "runtime_seconds", "status", "warnings", "errors")])
  list(state = state, metrics = metrics, reused = reused && state$evaluation_status == "complete")
}

write_full_benchmark_csv <- function(data, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  staging <- tempfile(".full_benchmark_", tmpdir = dirname(path))
  on.exit(unlink(staging))
  utils::write.csv(data, staging, row.names = FALSE, na = "NA")
  if (!file.rename(staging, path)) stop("Could not publish ", path, ".", call. = FALSE)
}

run_full_benchmark <- function(plan, root = ".", workers = 1L) {
  checkpoint <- file.path(root, "results/runs/full_benchmark_checkpoint.csv")
  state <- full_benchmark_state(plan$dataset_id)
  if (file.exists(checkpoint)) {
    saved <- utils::read.csv(checkpoint, colClasses = c(failure_message = "character"))
    if (!identical(names(saved), names(state)) || !identical(saved$dataset_id, plan$dataset_id)) {
      stop("Existing checkpoint does not match this benchmark plan.", call. = FALSE)
    }
    state <- saved
  }
  write_full_benchmark_csv(state, checkpoint)

  pool <- NULL
  if (workers > 1L) {
    pool <- parallel::makePSOCKcluster(workers)
    on.exit(parallel::stopCluster(pool))
    invisible(parallel::clusterEvalQ(pool, {
      source("R/benchmark_generation.R")
      source("R/benchmark_clustering.R")
      source("R/metrics.R")
      source("R/benchmark_metrics.R")
      source("R/full_benchmark.R")
      NULL
    }))
  }
  summaries <- vector("list", nrow(plan))
  batch_size <- max(1L, 2L * workers)
  reused <- 0L
  started <- Sys.time()
  for (first in seq.int(1L, nrow(plan), by = batch_size)) {
    indices <- seq.int(first, min(first + batch_size - 1L, nrow(plan)))
    rows <- lapply(indices, function(i) plan[i, , drop = FALSE])
    results <- if (is.null(pool)) {
      lapply(rows, process_full_benchmark_dataset, root = root)
    } else {
      parallel::parLapplyLB(pool, rows, process_full_benchmark_dataset, root = root, chunk.size = 1L)
    }
    summaries[indices] <- lapply(results, function(result) result$metrics)
    state[indices, ] <- do.call(rbind, lapply(results, function(result) result$state))
    reused <- reused + sum(vapply(results, function(result) result$reused, logical(1)))
    write_full_benchmark_csv(state, checkpoint)
    failures <- state[indices, ]
    failures <- failures[nzchar(failures$failure_message), ]
    for (i in seq_len(nrow(failures))) {
      cat(failures$dataset_id[i], failures$failure_message[i], "\n")
    }
    cat(sprintf("Checked %d/%d datasets (reused %d), %.1f minutes elapsed.\n",
                max(indices), nrow(plan), reused,
                as.numeric(difftime(Sys.time(), started, units = "mins"))))
    flush.console()
  }
  list(state = state, metrics = do.call(rbind, summaries), reused = reused)
}
