# Pilot 001 only. Reference: Section 4.2, Table 2 of
# https://doi.org/10.1007/s11634-024-00595-5

validate_pilot_config <- function(config) {
  expected <- list(
    scenario_id = "pilot_001", seed = 20261119, clusters = 3,
    observations = 100, variables = 3, variable_composition = "E",
    cluster_overlap = 0.01, cluster_balance = 1,
    categorical_levels = 4, ordinal_levels = 8, repetition = 1
  )
  if (!is.list(config) || is.null(names(config)) ||
      anyDuplicated(names(config)) || !setequal(names(config), names(expected))) {
    stop("Pilot configuration must contain exactly: ",
         paste(names(expected), collapse = ", "), call. = FALSE)
  }
  for (field in names(expected)) {
    value <- config[[field]]
    target <- expected[[field]]
    valid_type <- if (is.numeric(target)) is.numeric(value) else is.character(value)
    if (!valid_type || length(value) != 1L || anyNA(value) ||
        !isTRUE(value == target)) {
      stop("Invalid Pilot 001 configuration: '", field, "' must be ",
           target, ". Only Pilot 001 is supported.", call. = FALSE)
    }
  }
  invisible(config)
}

read_pilot_config <- function(path = "config/pilot_config.yml") {
  if (!requireNamespace("yaml", quietly = TRUE)) {
    stop("Package 'yaml' is required.", call. = FALSE)
  }
  if (!file.exists(path)) stop("Configuration file not found: ", path, call. = FALSE)
  config <- yaml::read_yaml(path, eval.expr = FALSE)
  validate_pilot_config(config)
  config
}

set_pilot_seed <- function(config) {
  validate_pilot_config(config)
  # Pin RNG kinds so earlier interactive RNG settings do not change results.
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  set.seed(config$seed)
  invisible(config$seed)
}

generate_continuous_pilot <- function(config) {
  validate_pilot_config(config)
  if (!requireNamespace("MixSim", quietly = TRUE)) {
    stop("Package 'MixSim' is required.", call. = FALSE)
  }
  # Table 2 maps overlap to BarOmega and balance to PiLow.
  # Assumption: retain documented MixSim defaults for unspecified covariance
  # shape, heterogeneity, eccentricity and mean range; explicitly record them.
  model <- MixSim::MixSim(
    BarOmega = config$cluster_overlap, K = config$clusters,
    p = config$variables, PiLow = config$cluster_balance,
    sph = FALSE, hom = FALSE, ecc = 0.90, int = c(0, 1),
    resN = 100, eps = 1e-6, lim = 1e6
  )
  if (!isTRUE(model$fail == 0)) {
    stop("MixSim failed to generate the requested overlap within resN = 100.",
         call. = FALSE)
  }
  if (!is.finite(model$BarOmega) ||
      abs(model$BarOmega - config$cluster_overlap) > 1e-6) {
    stop("MixSim average overlap missed target 0.01 (tolerance 1e-6).", call. = FALSE)
  }
  # Assumption: balance=1 means equal generating probabilities (PiLow=1),
  # using native simdataset allocation, not forced equal observed counts.
  # Installed MixSim 1.1.8 uses 1 + Multinomial(n-K, Pi) per component.
  # Thus realized sizes fluctuate; 100 also cannot be divided equally by 3.
  simulated <- MixSim::simdataset(
    n = config$observations, Pi = model$Pi, Mu = model$Mu, S = model$S,
    n.noise = 0, n.out = 0
  )
  # Assumption: shuffle grouped simdataset rows jointly with their labels to
  # avoid encoding generating membership through contiguous row blocks.
  row_order <- sample.int(config$observations)
  list(continuous = simulated$X[row_order, , drop = FALSE],
       true_labels = as.integer(simulated$id[row_order]), model = model)
}

discretize_pilot_variable <- function(x, levels, ordered = FALSE) {
  if (!is.numeric(x) || anyNA(x) || any(!is.finite(x))) {
    stop("Discretization requires finite continuous values.", call. = FALSE)
  }
  # Section 4.2 specifies equal-size levels but not a quantile convention.
  # Assumption: pooled type-7 empirical quantiles, right-closed bins, infinite
  # endpoints. For n=100, eight bins contain 12 or 13 observations each.
  # No labels enter this transformation. Ties are not split; duplicate
  # boundaries fail explicitly rather than silently reducing defined levels.
  breaks <- c(-Inf, as.numeric(stats::quantile(
    x, probs = seq_len(levels - 1L) / levels, type = 7, names = FALSE
  )), Inf)
  if (anyDuplicated(breaks)) {
    stop("Duplicate quantile boundaries prevent the requested levels.", call. = FALSE)
  }
  level_names <- paste0(if (ordered) "ord_" else "cat_", seq_len(levels))
  value <- cut(x, breaks = breaks, labels = level_names, right = TRUE,
               include.lowest = TRUE, ordered_result = ordered)
  list(value = value, boundaries = breaks[is.finite(breaks)])
}

transform_pilot_features <- function(continuous, config) {
  validate_pilot_config(config)
  if (!is.matrix(continuous) || !is.numeric(continuous) ||
      !identical(dim(continuous), c(as.integer(config$observations),
                                  as.integer(config$variables))) ||
      any(!is.finite(continuous))) {
    stop("Expected a finite 100 x 3 continuous matrix.", call. = FALSE)
  }
  # Assumption: fixed mapping X1 numeric, X2 nominal, X3 ordinal for E.
  # Nominal bins originate from a continuous variable but expose no ordering.
  # Leave the numeric variable on its original simulated scale.
  nominal <- discretize_pilot_variable(continuous[, 2], config$categorical_levels)
  ordinal <- discretize_pilot_variable(continuous[, 3], config$ordinal_levels, TRUE)
  list(
    features = data.frame(numeric_1 = continuous[, 1],
                          categorical_1 = nominal$value, ordinal_1 = ordinal$value),
    schema = list(
      numeric_1 = list(type = "numeric", source_column = 1L),
      categorical_1 = list(type = "categorical", source_column = 2L,
                           levels = levels(nominal$value), ordered = FALSE,
                           boundaries = nominal$boundaries),
      ordinal_1 = list(type = "ordinal", source_column = 3L,
                       levels = levels(ordinal$value), ordered = TRUE,
                       boundaries = ordinal$boundaries)
    )
  )
}

generate_pilot <- function(config) {
  set_pilot_seed(config)
  underlying <- generate_continuous_pilot(config)
  transformed <- transform_pilot_features(underlying$continuous, config)
  model <- underlying$model
  metadata <- list(
    scenario = config,
    reference = "https://doi.org/10.1007/s11634-024-00595-5 (Section 4.2, Table 2)",
    software = list(R = as.character(getRversion()),
                    MixSim = as.character(utils::packageVersion("MixSim")),
                    yaml = as.character(utils::packageVersion("yaml"))),
    rng = as.list(RNGkind()),
    generation = list(
      method = "MixSim::MixSim + MixSim::simdataset",
      overlap_measure = "BarOmega (average pairwise overlap, continuous mixture)",
      achieved_average_overlap = model$BarOmega,
      achieved_maximum_overlap = model$MaxOmega,
      overlap_tolerance = 1e-6, mixing_proportions = model$Pi,
      balance_interpretation = "Equal generating probabilities; realized counts vary",
      allocation = "Native simdataset allocation; rows shuffled jointly with labels",
      cluster_counts = as.list(setNames(
        as.integer(table(factor(underlying$true_labels, levels = seq_len(config$clusters)))),
        paste0("cluster_", seq_len(config$clusters))
      )),
      parameters = list(sph = FALSE, hom = FALSE, ecc = 0.90,
                         int = c(0, 1), resN = 100L, eps = 1e-6, lim = 1e6),
      means = lapply(seq_len(config$clusters), function(k) unname(model$Mu[k, ])),
      covariances = lapply(seq_len(config$clusters), function(k) {
        lapply(seq_len(config$variables), function(j) unname(model$S[j, , k]))
      })
    ),
    transformation = list(
      method = "Pooled empirical quantiles, type 7, right-closed bins, infinite endpoints",
      labels_used = FALSE,
      overlap_note = "Target controls continuous mixture; discretized overlap is not guaranteed",
      features = transformed$schema
    ),
    export = list(
      feature_columns = names(transformed$features),
      labels_columns = c("observation_id", "true_cluster"),
      alignment = "Labels observation_id is the 1-based feature CSV data row number",
      csv_note = "CSV loses factor types; restore levels and ordering using transformation.features"
    )
  )
  list(features = transformed$features, true_labels = underlying$true_labels,
       metadata = metadata)
}
