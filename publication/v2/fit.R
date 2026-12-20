# Adapted from ce86ea2 R/benchmark_clustering.R. Replace scalar seed reset with scoped CMRG state.
fit_v2 <- function(features, method, k, state) {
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
    method = method, state = state,
    rng = if (is_kproto) kinds else NULL,
    parameters = parameters, ordinal_handling = ordinal_handling, gower = gower_configuration,
    package_versions = stats::setNames(list(NA_character_), package),
    status = "failure", warnings = character(), messages = character(), errors = character(),
    assignment = rep(NA_integer_, nrow(features))
  )
  started <- proc.time()[["elapsed"]]
  tryCatch(withCallingHandlers({
    result$package_versions[[package]] <- as.character(utils::packageVersion(package))
    if (is_kproto) {
      fit <- with_state(state, do.call(clustMixType::kproto, c(list(x = features), parameters)))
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
