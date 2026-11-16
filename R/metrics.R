# Numerical evaluation of the saved Pilot 001 partitions.
# True labels are loaded here, independently of R/clustering.R.

validate_evaluation_ids <- function(data, description) {
  ids <- data$observation_id
  if (!is.numeric(ids) || length(ids) != 100L || anyNA(ids) ||
      any(!is.finite(ids)) || anyDuplicated(ids) || !setequal(ids, seq_len(100))) {
    stop(description, " must contain exactly the unique observation IDs 1 through 100.",
         call. = FALSE)
  }
  invisible(TRUE)
}

load_pilot_true_labels <- function(path = "data/simulated/pilot_001_labels.csv") {
  if (!file.exists(path)) stop("True-label file not found: ", path, call. = FALSE)
  labels <- utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE)
  if (!identical(names(labels), c("observation_id", "true_cluster"))) {
    stop("True-label CSV must contain only observation_id and true_cluster.", call. = FALSE)
  }
  validate_evaluation_ids(labels, "True-label CSV")
  if (anyNA(labels$true_cluster) || any(trimws(as.character(labels$true_cluster)) == "") ||
      length(unique(labels$true_cluster)) != 3L) {
    stop("Pilot true labels must be complete and contain exactly 3 generating clusters.", call. = FALSE)
  }
  labels
}

load_pilot_assignments <- function(path = "results/runs/pilot_001_cluster_assignments.csv") {
  if (!file.exists(path)) stop("Assignment file not found: ", path, call. = FALSE)
  assignments <- utils::read.csv(path, stringsAsFactors = FALSE, check.names = FALSE)
  expected <- c("observation_id", "huang_cluster", "gower_kproto_cluster", "gower_pam_cluster")
  if (!identical(names(assignments), expected)) {
    stop("Assignment CSV must contain exactly: ", paste(expected, collapse = ", "), call. = FALSE)
  }
  validate_evaluation_ids(assignments, "Assignment CSV")
  # Missing predictions are allowed on loading because failed clustering runs
  # deliberately export NA. Evaluate only methods marked successful below.
  assignments
}

align_pilot_observations <- function(labels, assignments) {
  validate_evaluation_ids(labels, "True labels")
  validate_evaluation_ids(assignments, "Predictions")
  if (!setequal(labels$observation_id, assignments$observation_id)) {
    stop("True-label and predicted observation IDs do not match exactly.", call. = FALSE)
  }
  # Exact one-to-one join by ID. CSV row order may differ. No observations are
  # discarded and no cluster numbers are mapped or relabeled.
  assignments <- assignments[match(labels$observation_id, assignments$observation_id), , drop = FALSE]
  if (!identical(as.integer(labels$observation_id), as.integer(assignments$observation_id))) {
    stop("Observation ID alignment failed.", call. = FALSE)
  }
  rownames(assignments) <- NULL
  assignments
}

calculate_ari <- function(true_labels, predicted_labels) {
  if (!requireNamespace("mclust", quietly = TRUE)) {
    stop("Required ARI package 'mclust' is not installed.", call. = FALSE)
  }
  # mclust help specifies numeric or character label vectors. Convert factors
  # to their values without attempting to match cluster names across methods.
  if (is.factor(true_labels)) true_labels <- as.character(true_labels)
  if (is.factor(predicted_labels)) predicted_labels <- as.character(predicted_labels)
  valid_labels <- function(labels) {
    (is.numeric(labels) || is.character(labels)) && is.null(dim(labels)) &&
      !anyNA(labels) && all(trimws(as.character(labels)) != "") &&
      (!is.numeric(labels) || all(is.finite(labels)))
  }
  if (!valid_labels(true_labels) || !valid_labels(predicted_labels) ||
      length(true_labels) != length(predicted_labels) || length(true_labels) < 2L) {
    stop("ARI requires complete label vectors of equal length (at least 2 observations).", call. = FALSE)
  }
  score <- mclust::adjustedRandIndex(true_labels, predicted_labels)
  if (length(score) != 1L || !is.finite(score) || score < -1 - 1e-12 || score > 1 + 1e-12) {
    stop("ARI implementation returned an undefined or invalid value.", call. = FALSE)
  }
  unname(score)
}

evaluate_pilot_clustering <- function(labels, assignments, clustering_metadata) {
  assignments <- align_pilot_observations(labels, assignments)
  methods <- c(huang = "huang_cluster", gower_kproto = "gower_kproto_cluster",
               gower_pam = "gower_pam_cluster")
  if (!identical(clustering_metadata$scenario_id, "pilot_001") ||
      !isTRUE(clustering_metadata$observations == 100) ||
      !isTRUE(clustering_metadata$clusters_requested == 3) ||
      !setequal(names(clustering_metadata$methods), names(methods))) {
    stop("Clustering metadata must describe Pilot 001 and all three methods.", call. = FALSE)
  }
  rows <- lapply(names(methods), function(method) {
    run <- clustering_metadata$methods[[method]]
    if (!identical(run$method, method) || length(run$status) != 1L ||
        !run$status %in% c("success", "failure") ||
        !is.numeric(run$runtime_seconds) || length(run$runtime_seconds) != 1L ||
        !is.finite(run$runtime_seconds) || run$runtime_seconds < 0) {
      stop("Missing or invalid clustering status/runtime for ", method, ".", call. = FALSE)
    }
    warnings <- as.character(unlist(run$warnings, use.names = FALSE))
    errors <- as.character(unlist(run$errors, use.names = FALSE))
    score <- NA_real_
    status <- "clustering_failure"
    if (run$status == "success") {
      status <- "evaluation_failure"
      score <- tryCatch(withCallingHandlers({
        predicted <- assignments[[methods[[method]]]]
        if (length(unique(predicted[!is.na(predicted)])) != 3L) {
          stop("Successful Pilot clustering must have exactly 3 predicted clusters.", call. = FALSE)
        }
        calculate_ari(labels$true_cluster, predicted)
      }, warning = function(condition) {
        warnings <<- c(warnings, conditionMessage(condition))
        invokeRestart("muffleWarning")
      }), error = function(condition) {
        errors <<- c(errors, conditionMessage(condition))
        NA_real_
      })
      if (is.finite(score)) status <- "success"
    } else {
      warnings <- c(warnings, "ARI skipped because clustering metadata records failure.")
    }
    data.frame(method = method, ari = score, runtime_seconds = run$runtime_seconds,
               status = status, warnings = paste(unique(warnings), collapse = "\n"),
               errors = paste(unique(errors), collapse = "\n"), stringsAsFactors = FALSE)
  })
  results <- do.call(rbind, rows)
  # Descending ARI ranking, with method names breaking ties and failures last.
  results <- results[order(-results$ari, results$method, na.last = TRUE), , drop = FALSE]
  rownames(results) <- NULL
  results
}
