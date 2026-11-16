pilot_check <- function(condition, message) {
  if (!isTRUE(condition)) stop("Pilot validation failed: ", message, call. = FALSE)
  invisible(TRUE)
}

validate_pilot_data <- function(pilot, config, print_counts = TRUE) {
  validate_pilot_config(config)
  x <- pilot$features
  labels <- pilot$true_labels
  pilot_check(is.data.frame(x), "features must be a data frame.")
  pilot_check(nrow(x) == config$observations, "expected exactly 100 observations.")
  pilot_check(ncol(x) == config$variables, "expected exactly 3 feature variables.")
  # Allowlist excludes label columns and observation IDs from clustering input.
  pilot_check(identical(names(x), c("numeric_1", "categorical_1", "ordinal_1")),
              "feature columns must be numeric_1, categorical_1, ordinal_1 only (no labels/IDs).")
  pilot_check(is.numeric(labels) && length(labels) == nrow(x) && !anyNA(labels) &&
                setequal(unique(labels), seq_len(config$clusters)),
              "true labels must align with rows and contain exactly clusters 1, 2, 3.")
  pilot_check(sum(vapply(x, is.numeric, logical(1))) == 1L && is.numeric(x$numeric_1),
              "expected one numeric variable in numeric_1.")
  nominal <- vapply(x, function(v) is.factor(v) && !is.ordered(v), logical(1))
  pilot_check(sum(nominal) == 1L && nominal[["categorical_1"]],
              "expected one unordered factor in categorical_1.")
  pilot_check(sum(vapply(x, is.ordered, logical(1))) == 1L && is.ordered(x$ordinal_1),
              "expected one ordered factor in ordinal_1.")
  pilot_check(identical(levels(x$categorical_1), paste0("cat_", seq_len(config$categorical_levels))),
              "nominal variable must have 4 defined levels.")
  pilot_check(identical(levels(x$ordinal_1), paste0("ord_", seq_len(config$ordinal_levels))),
              "ordinal variable must have 8 defined levels in ascending order.")
  pilot_check(!anyNA(x) && all(is.finite(x$numeric_1)),
              "features contain missing or non-finite values.")
  for (column in c("categorical_1", "ordinal_1")) {
    counts <- as.integer(table(x[[column]]))
    pilot_check(all(counts > 0L) && diff(range(counts)) <= 1L,
                paste(column, "must have populated, approximately equal-size levels."))
  }
  counts <- table(factor(labels, levels = seq_len(config$clusters)))
  pilot_check(identical(pilot$metadata$scenario[names(config)], config),
              "scenario metadata differs from pilot_config.yml.")
  generation <- pilot$metadata$generation
  pilot_check(is.numeric(generation$mixing_proportions) &&
                length(generation$mixing_proportions) == config$clusters &&
                all(abs(generation$mixing_proportions - 1 / config$clusters) < 1e-12),
              "balanced generating proportions must each equal 1/3.")
  pilot_check(is.numeric(generation$achieved_average_overlap) &&
                length(generation$achieved_average_overlap) == 1L &&
                is.finite(generation$achieved_average_overlap) &&
                abs(generation$achieved_average_overlap - config$cluster_overlap) <= 1e-6,
              "achieved continuous average overlap must match 0.01 within 1e-6.")
  pilot_check(identical(as.integer(unlist(generation$cluster_counts)), as.integer(counts)),
              "metadata cluster counts differ from true labels.")
  for (column in c("categorical_1", "ordinal_1")) {
    schema <- pilot$metadata$transformation$features[[column]]
    pilot_check(identical(schema$levels, levels(x[[column]])) &&
                  identical(schema$ordered, is.ordered(x[[column]])),
                paste("metadata levels/ordering differ for", column))
  }
  if (print_counts) {
    cat("Generating cluster counts (equal probabilities; realized sizes vary):\n")
    print(counts)
  }
  invisible(TRUE)
}

validate_pilot_reproducibility <- function(pilot, config) {
  repeated <- generate_pilot(config)
  pilot_check(identical(pilot$features, repeated$features),
              "same seed did not reproduce identical features.")
  pilot_check(identical(pilot$true_labels, repeated$true_labels),
              "same seed did not reproduce identical generating labels.")
  pilot_check(identical(pilot$metadata, repeated$metadata),
              "same seed did not reproduce identical metadata.")
  invisible(TRUE)
}

validate_pilot <- function(pilot, config) {
  validate_pilot_data(pilot, config)
  validate_pilot_reproducibility(pilot, config)
  invisible(TRUE)
}
