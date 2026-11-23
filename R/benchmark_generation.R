read_benchmark_scenario <- function(scenario_id, path = "config/benchmark_scenarios.csv") {
  registry <- utils::read.csv(path, colClasses = c(
    scenario_id = "character", clusters = "integer", observations = "integer",
    variables = "integer", variable_composition = "character",
    cluster_overlap = "numeric", cluster_balance = "numeric",
    categorical_levels = "integer", ordinal_levels = "integer",
    repetitions = "integer", seed_start = "integer"
  ))
  matches <- which(registry$scenario_id == scenario_id)
  if (length(matches) != 1L) {
    stop("Expected one registry entry for ", scenario_id, ".", call. = FALSE)
  }
  as.list(registry[matches, , drop = FALSE])
}

read_benchmark_plan_scenario <- function(scenario_id, path = "config/benchmark_run_plan.csv") {
  plan <- utils::read.csv(path)
  runs <- plan[which(plan$scenario_id == scenario_id), , drop = FALSE]
  runs <- runs[order(runs$repetition), , drop = FALSE]
  settings <- unique(runs[c("K", "n", "p", "composition", "BarOmega", "PiLow")])
  repetitions <- nrow(runs)
  if (nrow(settings) != 1L || anyNA(settings) ||
      !identical(runs$repetition, seq_len(repetitions)) ||
      !identical(runs$generation_seed, runs$generation_seed[1L] + runs$repetition - 1L) ||
      anyNA(runs$generation_seed)) {
    stop("Expected one consistent, consecutively seeded plan for ", scenario_id, ".", call. = FALSE)
  }
  if (!identical(runs$generation_ready, rep(TRUE, repetitions))) {
    stop("The generation plan is not ready for ", scenario_id, ".", call. = FALSE)
  }
  list(scenario_id = scenario_id, clusters = settings$K, observations = settings$n,
       variables = settings$p, variable_composition = settings$composition,
       cluster_overlap = settings$BarOmega, cluster_balance = settings$PiLow,
       categorical_levels = 4L, ordinal_levels = 8L,
       repetitions = repetitions, seed_start = runs$generation_seed[1L])
}

transform_benchmark_features <- function(continuous, scenario) {
  p <- scenario$variables
  composition <- scenario$variable_composition
  if (!composition %in% c("C", "O", "E") || p < 3L || p %% 2L != 1L) {
    stop("Expected composition C, O or E and an odd feature count of at least three.", call. = FALSE)
  }
  if (!is.matrix(continuous) || !is.numeric(continuous) ||
      !identical(dim(continuous), c(scenario$observations, scenario$variables)) ||
      any(!is.finite(continuous))) {
    stop("Expected a finite continuous matrix with the scenario dimensions.", call. = FALSE)
  }

  non_numeric <- p - 1L
  nominal_count <- switch(composition, C = non_numeric, O = 0L, E = non_numeric %/% 2L)
  last_nominal_column <- 1L + nominal_count
  features <- list(numeric_1 = continuous[, 1L])
  schema <- list(numeric_1 = list(type = "numeric", source_column = 1L, ordered = FALSE))
  for (source_column in seq.int(2L, scenario$variables)) {
    ordered <- source_column > last_nominal_column
    if (ordered) {
      name <- paste0("ordinal_", source_column - last_nominal_column)
      count <- scenario$ordinal_levels
      level_names <- paste0("ord_", seq_len(count))
      type <- "ordinal"
    } else {
      name <- paste0("categorical_", source_column - 1L)
      count <- scenario$categorical_levels
      level_names <- paste0("cat_", seq_len(count))
      type <- "categorical"
    }
    x <- continuous[, source_column]
    boundaries <- c(-Inf, stats::quantile(
      x, probs = seq_len(count - 1L) / count, type = 7, names = FALSE
    ), Inf)
    if (anyDuplicated(boundaries)) {
      stop("Duplicate quantile boundaries for ", name, ".", call. = FALSE)
    }
    features[[name]] <- cut(x, breaks = boundaries, labels = level_names,
                            right = TRUE, include.lowest = TRUE, ordered_result = ordered)
    schema[[name]] <- list(type = type, source_column = source_column,
                           levels = level_names, ordered = ordered, boundaries = boundaries)
  }
  list(features = as.data.frame(features), schema = schema)
}

generate_benchmark <- function(scenario, repetition = 1L) {
  if (!grepl("^bench_s[0-9]{3}$", scenario$scenario_id) ||
      !is.numeric(repetition) || length(repetition) != 1L || !is.finite(repetition) ||
      repetition != trunc(repetition) || repetition < 1L || repetition > scenario$repetitions) {
    stop("Expected a benchmark scenario ID and a repetition in its registered range.",
         call. = FALSE)
  }
  repetition <- as.integer(repetition)
  seed <- scenario$seed_start + repetition - 1L
  dataset_id <- sprintf("%s_r%02d", scenario$scenario_id, repetition)
  parameters <- list(
    BarOmega = scenario$cluster_overlap, K = scenario$clusters, p = scenario$variables,
    PiLow = scenario$cluster_balance, sph = FALSE, hom = FALSE, ecc = 0.90,
    int = c(0, 1), resN = 100L, eps = 1e-6, lim = 1e6
  )
  sampling <- list(n = scenario$observations, n.noise = 0, n.out = 0)
  rng <- c(kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
  RNGkind(rng[["kind"]], rng[["normal.kind"]], rng[["sample.kind"]])
  set.seed(seed)
  model <- do.call(MixSim::MixSim, parameters)
  if (!isTRUE(model$fail == 0)) {
    stop("MixSim failed to generate the requested mixture within resN = 100.", call. = FALSE)
  }
  tolerance <- 1e-6
  if (!is.finite(model$BarOmega) || abs(model$BarOmega - parameters$BarOmega) > tolerance) {
    stop("MixSim average overlap missed the target (tolerance 1e-6).", call. = FALSE)
  }
  # Keep the native mixing proportions associated with the overlap calculation.
  # For PiLow = 0.05, MixSim draws unequal weights subject to a lower bound.
  simulated <- do.call(MixSim::simdataset, c(sampling, model[c("Pi", "Mu", "S")]))
  row_order <- sample.int(scenario$observations)
  transformed <- transform_benchmark_features(simulated$X[row_order, , drop = FALSE], scenario)
  labels <- data.frame(observation_id = seq_len(scenario$observations),
                       true_cluster = as.integer(simulated$id[row_order]))
  counts <- tabulate(labels$true_cluster, nbins = scenario$clusters)
  metadata <- list(
    dataset_id = dataset_id, scenario_id = scenario$scenario_id,
    repetition = repetition, seed = seed, K = scenario$clusters, n = scenario$observations,
    p = scenario$variables, composition = scenario$variable_composition,
    software = list(R = as.character(getRversion()),
                    MixSim = as.character(utils::packageVersion("MixSim")),
                    yaml = as.character(utils::packageVersion("yaml")),
                    digest = as.character(utils::packageVersion("digest"))),
    rng = as.list(rng),
    generation = list(
      method = "MixSim::MixSim + MixSim::simdataset",
      requested_BarOmega = parameters$BarOmega, achieved_BarOmega = model$BarOmega,
      overlap_tolerance = tolerance, PiLow = parameters$PiLow,
      mixing_proportions = model$Pi,
      cluster_counts = as.list(stats::setNames(counts, paste0("cluster_", seq_along(counts)))),
      parameters = list(MixSim = parameters, simdataset = sampling),
      means = lapply(seq_len(scenario$clusters), function(k) unname(model$Mu[k, ])),
      covariances = lapply(seq_len(scenario$clusters), function(k) {
        lapply(seq_len(scenario$variables), function(j) unname(model$S[j, , k]))
      }),
      allocation = "Native simdataset allocation; rows shuffled jointly with labels"
    ),
    transformation = list(
      method = "Pooled empirical quantiles, type 7, right-closed bins, infinite endpoints",
      assumption = paste("Implementation assumption pending methodological confirmation.",
                         "The overlap target applies to the continuous mixture."),
      labels_used = FALSE, features = transformed$schema
    ),
    export = list(
      alignment = "Labels observation_id is the 1-based feature CSV data row number",
      csv_note = "Restore factor levels and ordering using transformation.features"
    )
  )
  list(features = transformed$features, labels = labels, metadata = metadata)
}

benchmark_generation_paths <- function(dataset_id) {
  if (!isTRUE(grepl("^bench_s[0-9]{3}_r[0-9]{2,}$", dataset_id))) {
    stop("Invalid benchmark dataset ID.", call. = FALSE)
  }
  file.path("data/simulated", paste0(dataset_id, c("_features.csv", "_labels.csv",
                                                   "_metadata.yml", "_manifest.csv")))
}

write_benchmark_artifacts <- function(dataset, root = ".", overwrite = TRUE) {
  dataset_id <- dataset$metadata$dataset_id
  relative_paths <- benchmark_generation_paths(dataset_id)
  paths <- file.path(root, relative_paths)
  if (!overwrite && any(file.exists(paths))) {
    stop("Benchmark output already exists for ", dataset_id, ".", call. = FALSE)
  }
  output <- dirname(paths[1L])
  dir.create(output, recursive = TRUE, showWarnings = FALSE)
  stage <- tempfile(paste0(".", dataset_id, "_"), tmpdir = output)
  if (!dir.create(stage)) stop("Could not stage benchmark artifacts.", call. = FALSE)
  staged <- file.path(stage, basename(paths))
  on.exit(unlink(stage, recursive = TRUE))

  utils::write.csv(dataset$features, staged[1L], row.names = FALSE)
  utils::write.csv(dataset$labels, staged[2L], row.names = FALSE)
  yaml::write_yaml(dataset$metadata, staged[3L], precision = 17)
  manifest <- data.frame(
    dataset_id = dataset_id, file_role = c("features", "labels", "metadata"),
    relative_path = relative_paths[1:3],
    sha256 = vapply(staged[1:3], digest::digest, character(1), algo = "sha256", file = TRUE)
  )
  utils::write.csv(manifest, staged[4L], row.names = FALSE)
  # Publish the manifest last so its hashes describe the completed export.
  for (i in seq_along(paths)) {
    if (!file.rename(staged[i], paths[i])) {
      stop("Could not publish benchmark artifact: ", paths[i], call. = FALSE)
    }
  }
  invisible(manifest)
}
