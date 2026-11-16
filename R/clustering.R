# Pilot 001 clustering. Argument names and ordinal behavior checked against
# installed help for clustMixType::kproto, cluster::daisy and cluster::pam.

validate_clustering_features <- function(features) {
  if (!is.data.frame(features) || nrow(features) != 100L ||
      !identical(names(features), c("numeric_1", "categorical_1", "ordinal_1"))) {
    stop("Clustering requires only the 100 x 3 Pilot 001 features, with no labels or IDs.",
         call. = FALSE)
  }
  if (!is.numeric(features$numeric_1) || any(!is.finite(features$numeric_1)) ||
      diff(range(features$numeric_1)) == 0 || anyNA(features) ||
      !is.factor(features$categorical_1) || is.ordered(features$categorical_1) ||
      !identical(levels(features$categorical_1), paste0("cat_", 1:4)) ||
      !is.ordered(features$ordinal_1) ||
      !identical(levels(features$ordinal_1), paste0("ord_", 1:8)) ||
      any(table(features$categorical_1) == 0L) || any(table(features$ordinal_1) == 0L)) {
    stop("Pilot features must have finite, varying numeric values and populated nominal/ordered levels without missing values.",
         call. = FALSE)
  }
  invisible(TRUE)
}

load_pilot_clustering_data <- function(input_dir = "data/simulated") {
  if (!requireNamespace("yaml", quietly = TRUE)) {
    stop("Required package 'yaml' is not installed.", call. = FALSE)
  }
  # Load features and their schema only. The labels CSV is reserved for later
  # evaluation and is deliberately never opened by this clustering stage.
  feature_path <- file.path(input_dir, "pilot_001_features.csv")
  metadata_path <- file.path(input_dir, "pilot_001_metadata.yml")
  if (!all(file.exists(c(feature_path, metadata_path)))) {
    stop("Pilot inputs missing. Run Rscript scripts/01_generate_pilot.R first.", call. = FALSE)
  }
  metadata <- yaml::read_yaml(metadata_path, eval.expr = FALSE)
  scenario <- metadata$scenario
  schema <- metadata$transformation$features
  if (!identical(scenario$scenario_id, "pilot_001") ||
      !isTRUE(scenario$observations == 100) || !isTRUE(scenario$variables == 3) ||
      !isTRUE(scenario$clusters == 3) ||
      !identical(schema$numeric_1$type, "numeric") ||
      !identical(schema$categorical_1$type, "categorical") ||
      !identical(schema$categorical_1$levels, paste0("cat_", 1:4)) ||
      !identical(schema$categorical_1$ordered, FALSE) ||
      !identical(schema$ordinal_1$type, "ordinal") ||
      !identical(schema$ordinal_1$levels, paste0("ord_", 1:8)) ||
      !identical(schema$ordinal_1$ordered, TRUE)) {
    stop("Unexpected Pilot 001 scenario or feature schema in metadata.", call. = FALSE)
  }
  features <- utils::read.csv(feature_path, stringsAsFactors = FALSE, check.names = FALSE)
  if (!identical(names(features), c("numeric_1", "categorical_1", "ordinal_1"))) {
    stop("Feature CSV must contain only numeric_1, categorical_1, ordinal_1.", call. = FALSE)
  }
  features$numeric_1 <- suppressWarnings(as.numeric(features$numeric_1))
  for (column in c("categorical_1", "ordinal_1")) {
    if (anyNA(features[[column]]) || !all(features[[column]] %in% schema[[column]]$levels)) {
      stop("Missing or unknown feature levels in ", column, ".", call. = FALSE)
    }
    features[[column]] <- factor(features[[column]], levels = schema[[column]]$levels,
                                  ordered = schema[[column]]$ordered)
  }
  validate_clustering_features(features)
  # Observation IDs follow the generator's 1-based feature row export contract.
  # Return no generating parameters or labels to the method interface.
  list(features = features, observation_id = seq_len(nrow(features)),
       scenario_id = scenario$scenario_id)
}

run_pilot_clustering_method <- function(features, method,
                                        seed = 20261119L, nstart = 20L) {
  method <- match.arg(method, c("huang", "gower_kproto", "gower_pam"))
  is_kproto <- method != "gower_pam"
  package <- if (is_kproto) "clustMixType" else "cluster"
  # Assumption: nstart=20 for both k-prototypes variants, choosing the package's
  # minimum-objective fit across random starts. This pilot choice is not tuned
  # against labels and is not a claim to reproduce the paper's initialization.
  parameters <- if (is_kproto) {
    list(k = 3L, type = if (method == "huang") "huang" else "gower",
         nstart = nstart, iter.max = 100L, init = NULL,
         lambda = if (method == "huang") NULL else rep(1, 3),
         na.rm = "no", keep.data = FALSE, verbose = FALSE)
  } else {
    list(daisy = list(metric = "gower", stand = FALSE, weights = rep(1, 3),
                      type = list()),
         pam = list(k = 3L, diss = TRUE, variant = "original", medoids = NULL,
                    nstart = NA_integer_, do.swap = TRUE, cluster.only = TRUE,
                    keep.diss = FALSE, keep.data = FALSE, trace.lev = 0L))
  }
  ordinal_handling <- switch(method,
    huang = "Ordered factor retained as input but treated as nominal by Huang simple matching",
    gower_kproto = "Ordered factor treated using range-normalized empirical ranks (average ranks for ties)",
    gower_pam = "daisy ordered-factor standard scoring uses level codes, then range normalization")
  result <- list(
    method = method, assignment = rep(NA_integer_, nrow(features)),
    status = "failure", runtime_seconds = NA_real_,
    seed = if (is_kproto) seed else NULL,
    rng = if (is_kproto) c("Mersenne-Twister", "Inversion", "Rejection") else NULL,
    parameters = parameters, ordinal_handling = ordinal_handling,
    package_versions = setNames(list(NA_character_), package),
    warnings = character(), messages = character(), errors = character(),
    diagnostics = list()
  )
  started <- proc.time()[["elapsed"]]
  tryCatch(withCallingHandlers({
    validate_clustering_features(features)
    if (!requireNamespace(package, quietly = TRUE)) {
      stop("Required package '", package, "' is not installed.", call. = FALSE)
    }
    result$package_versions[[package]] <- as.character(utils::packageVersion(package))
    if (is_kproto) {
      if (!is.numeric(seed) || length(seed) != 1L || !is.finite(seed) ||
          seed < 0 || seed > .Machine$integer.max || seed != floor(seed) ||
          !is.numeric(nstart) || length(nstart) != 1L || !is.finite(nstart) ||
          nstart < 1 || nstart != floor(nstart)) {
        stop("seed must be a valid nonnegative integer and nstart a positive integer.", call. = FALSE)
      }
      RNGkind("Mersenne-Twister", "Inversion", "Rejection")
      set.seed(seed)
      # Pass only validated features. No IDs or metadata enter kproto.
      fit <- do.call(clustMixType::kproto, c(list(x = features), parameters))
      assignment <- fit$cluster
      result$diagnostics <- list(effective_lambda = fit$lambda,
                                  iterations = fit$iter,
                                  converged = isTRUE(tail(fit$trace$moved, 1) == 0))
      if (!result$diagnostics$converged) {
        warning("Selected k-prototypes fit did not report convergence before the iteration limit.",
                call. = FALSE)
      }
    } else {
      # daisy recognizes unordered and ordered factors directly. Its ordinal
      # standard scores differ from kproto's empirical ranks when ties differ.
      # Keep native daisy behavior and record this methodological distinction.
      dissimilarity <- do.call(cluster::daisy, c(list(x = features), parameters$daisy))
      if (any(!is.finite(dissimilarity))) stop("Gower dissimilarity contains non-finite values.")
      assignment <- do.call(cluster::pam, c(list(x = dissimilarity), parameters$pam))
    }
    # verbose=FALSE can hide kproto cluster reductions. Treat a reduced result
    # as failure explicitly instead of silently exporting fewer than K clusters.
    if (!is.numeric(assignment) || length(assignment) != nrow(features) ||
        anyNA(assignment) || !setequal(unique(assignment), 1:3)) {
      stop("Method did not return one valid assignment per observation in exactly 3 clusters.",
           call. = FALSE)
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

run_pilot_clustering <- function(features, seed = 20261119L, nstart = 20L) {
  methods <- c("huang", "gower_kproto", "gower_pam")
  setNames(lapply(methods, function(method) {
    run_pilot_clustering_method(features, method, seed = seed, nstart = nstart)
  }), methods)
}
