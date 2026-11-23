# Source R/benchmark_manifest.R and R/benchmark_result_bundle.R for the file-based
# overlay entry point. Fit input is the feature-only reader's return value.
fit_benchmark_embeddings <- function(dataset, umap_seed = 20261119L, umap_n_neighbors = 15L) {
  # R integer NA occupies -2147483648, leaving the symmetric range below.
  if (!is.numeric(umap_seed) || is.object(umap_seed) || !is.null(dim(umap_seed)) ||
      length(umap_seed) != 1L || !is.finite(umap_seed) || umap_seed != trunc(umap_seed) ||
      abs(umap_seed) > .Machine$integer.max) {
    stop("umap_seed must be a single finite whole number in [-2147483647, 2147483647].",
         call. = FALSE)
  }
  umap_seed <- as.integer(umap_seed)
  features <- dataset$features
  ids <- dataset$observation_id
  if (!is.data.frame(features) || !nrow(features) %in% c(100L, 1000L) ||
      !ncol(features) %in% c(3L, 9L) || anyDuplicated(names(features)) ||
      any(names(features) %in% c("observation_id", "true_cluster", "predicted_cluster")) ||
      !is.numeric(ids) || !is.null(dim(ids)) || anyDuplicated(ids) ||
      length(ids) != nrow(features) || !setequal(ids, seq_len(nrow(features)))) {
    stop("Invalid benchmark feature dimensions or observation IDs.", call. = FALSE)
  }
  if (!benchmark_visual_identity(dataset$dataset_id, dataset$feature_sha256) ||
      length(dataset$K) != 1L || !dataset$K %in% c(3L, 8L)) {
    stop("Invalid benchmark dataset identity, feature hash or K.", call. = FALSE)
  }
  if (!is.numeric(umap_n_neighbors) || is.object(umap_n_neighbors) || !is.null(dim(umap_n_neighbors)) ||
      length(umap_n_neighbors) != 1L || !is.finite(umap_n_neighbors) ||
      umap_n_neighbors != trunc(umap_n_neighbors) ||
      umap_n_neighbors < 2L || umap_n_neighbors >= nrow(features)) {
    stop("umap_n_neighbors must be a single finite whole number with 2 <= umap_n_neighbors < nrow(dataset$features).",
         call. = FALSE)
  }
  umap_n_neighbors <- as.integer(umap_n_neighbors)
  gower <- benchmark_visual_gower(features, ids)
  ordinal <- vapply(features, is.ordered, logical(1))
  features <- as.data.frame(features)
  rownames(features) <- as.character(ids)
  caller_kind <- RNGkind()
  caller_seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  on.exit({
    do.call(RNGkind, as.list(caller_kind))
    if (!is.null(caller_seed)) {
      assign(".Random.seed", caller_seed, envir = .GlobalEnv)
    } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  })
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  rng_kind <- RNGkind()
  famd_seed <- 20261119L
  famd_features <- features
  # Indicator encoding discards ordinal order without assigning level spacing.
  famd_features[ordinal] <- lapply(features[ordinal], function(x) {
    factor(x, levels = levels(x), ordered = FALSE)
  })
  set.seed(famd_seed)
  famd <- FactoMineR::FAMD(famd_features, ncp = 2, graph = FALSE)
  inertia <- famd$eig[1:2, 2]
  eigenvalues <- famd$eig[1:2, 1]
  if (any(!is.finite(inertia)) || any(!is.finite(eigenvalues)) ||
      any(eigenvalues <= sqrt(.Machine$double.eps))) {
    stop("FAMD must return two usable dimensions.", call. = FALSE)
  }
  famd_coordinates <- benchmark_visual_coordinates(famd$ind$coord, ids, "FAMD")

  settings <- list(n_components = 2L, n_neighbors = umap_n_neighbors, min_dist = 0.1, spread = 1,
                   init = "spectral", n_threads = 1L, n_sgd_threads = 1L,
                   fast_sgd = FALSE, ret_model = FALSE, seed = umap_seed,
                   n_epochs = 500L, batch = FALSE, verbose = FALSE)
  set.seed(settings$seed)
  umap <- do.call(uwot::umap, c(list(X = gower$distances), settings))
  list(dataset_id = dataset$dataset_id, feature_sha256 = dataset$feature_sha256, K = dataset$K,
       famd = list(coordinates = famd_coordinates, eigenvalues = famd$eig),
       umap = list(coordinates = benchmark_visual_coordinates(umap, ids, "UMAP")),
       metadata = list(
         R = as.character(getRversion()), platform = R.version$platform,
         packages = vapply(c("FactoMineR", "cluster", "uwot", "ggplot2"), function(package) {
           as.character(utils::packageVersion(package))
         }, character(1)),
         ordinal_levels = lapply(features[ordinal], levels),
         famd = list(ncp = 2L, graph = FALSE, seed = famd_seed),
         famd_ordinal = "Nominal indicators discard ordinal order.",
         gower = gower$geometry,
         umap = settings, rng_kind = rng_kind
       ))
}

benchmark_visual_gower <- function(features, ids) {
  if (!is.data.frame(features) || nrow(features) < 2L || anyDuplicated(names(features)) ||
      any(names(features) %in% c("observation_id", "true_cluster", "predicted_cluster"))) {
    stop("Expected a feature-only data frame.", call. = FALSE)
  }
  if (!benchmark_visual_ids(ids, nrow(features))) {
    stop("Expected one unique observation ID per feature row.", call. = FALSE)
  }
  if (sum(vapply(features, is.numeric, logical(1))) != 1L ||
      !all(vapply(features, function(x) {
        is.null(dim(x)) && !anyNA(x) && if (is.numeric(x)) {
          all(is.finite(x)) && length(unique(x)) > 1L
        } else {
          is.factor(x) && nlevels(x) == if (is.ordered(x)) 8L else 4L
        }
      }, logical(1)))) {
    stop("Expected finite, nonconstant numeric data and complete benchmark factors.", call. = FALSE)
  }
  features <- as.data.frame(features)
  rownames(features) <- as.character(ids)
  weights <- rep(1, ncol(features))
  distances <- cluster::daisy(features, metric = "gower", stand = FALSE, weights = weights)
  if (!inherits(distances, "dist") || any(!is.finite(distances)) ||
      any(distances < 0 | distances > 1) || !identical(attr(distances, "Labels"), as.character(ids))) {
    stop("Invalid Gower distances or distance labels.", call. = FALSE)
  }
  list(distances = distances,
       geometry = list(metric = "gower", stand = FALSE, weights = weights,
                       ordinal_scoring = "Range-normalized ordered level codes"))
}

benchmark_visual_ids <- function(ids, n) {
  is.numeric(ids) && is.null(dim(ids)) && length(ids) == n &&
    all(is.finite(ids) & ids > 0 & ids == floor(ids)) && !anyDuplicated(ids)
}

# Coordinates come from fit$famd$coordinates or fit$umap$coordinates.
# This measures fidelity to Gower neighborhoods, the input geometry for UMAP.
benchmark_knn_preservation <- function(features, observation_id, coordinates, k = 15L) {
  n <- length(observation_id)
  if (!is.numeric(k) || length(k) != 1L || !is.finite(k) || k != floor(k) || k < 1 || k >= n) {
    stop("Expected an integer k with 1 <= k < n.", call. = FALSE)
  }
  if (!benchmark_visual_ids(observation_id, n) || !is.data.frame(coordinates) ||
      !all(c("observation_id", "dim_1", "dim_2") %in% names(coordinates)) ||
      !benchmark_visual_ids(coordinates$observation_id, n) ||
      !setequal(observation_id, coordinates$observation_id)) {
    stop("Feature and embedding observation IDs must match exactly.", call. = FALSE)
  }
  axes <- coordinates[c("dim_1", "dim_2")]
  if (!all(vapply(axes, function(x) is.numeric(x) && is.null(dim(x)) && all(is.finite(x)),
                  logical(1)))) {
    stop("Expected two finite numeric embedding coordinates per observation.", call. = FALSE)
  }
  gower <- benchmark_visual_gower(features, observation_id)
  axes <- axes[match(observation_id, coordinates$observation_id), , drop = FALSE]
  embedded <- stats::dist(axes, method = "euclidean")
  if (any(!is.finite(embedded))) stop("Nonfinite embedding distances.", call. = FALSE)
  reference <- as.matrix(gower$distances)
  embedded <- as.matrix(embedded)
  diag(reference) <- diag(embedded) <- Inf
  neighbors <- function(row) order(row, observation_id)[seq_len(k)]
  sorted <- order(observation_id)
  ids <- observation_id[sorted]
  ordered_neighbor_ids <- function(distances) {
    stats::setNames(lapply(sorted, function(i) observation_id[neighbors(distances[i, ])]), ids)
  }
  original <- ordered_neighbor_ids(reference)
  projected <- ordered_neighbor_ids(embedded)
  scores <- mapply(function(a, b) length(intersect(a, b)) / k, original, projected,
                   USE.NAMES = FALSE)
  list(per_observation = data.frame(observation_id = ids, preservation = scores),
       neighbors = list(gower = original, embedding = projected),
       summary = c(mean = mean(scores), median = stats::median(scores), minimum = min(scores),
                   p10 = stats::quantile(scores, 0.1, names = FALSE, type = 7)),
       settings = list(k = as.integer(k), reference_geometry = gower$geometry,
                       embedding_geometry = "Euclidean distance in two dimensions",
                       tie_policy = "Exact distance ties use ascending numeric observation ID.",
                       quantile_type = 7L))
}

# dataset is a validated feature-only load, and saved is the demo RDS object.
benchmark_pairwise_distance_ranks <- function(dataset, saved) {
  if (!benchmark_visual_identity(dataset$dataset_id, dataset$feature_sha256) ||
      !identical(dataset$dataset_id, saved$dataset_id) ||
      !identical(dataset$feature_sha256, saved$provenance$feature_sha256)) {
    stop("Saved coordinate provenance must match the dataset ID and feature SHA-256.", call. = FALSE)
  }
  ids <- dataset$observation_id
  n <- length(ids)
  if (n < 3L || !benchmark_visual_ids(ids, n) || nrow(dataset$features) != n ||
      !benchmark_visual_ids(saved$observation_id, n) || !setequal(saved$observation_id, ids)) {
    stop("Expected matching unique observation IDs and at least three observations.", call. = FALSE)
  }
  sorted <- order(ids)
  ids <- ids[sorted]
  gower <- benchmark_visual_gower(dataset$features[sorted, , drop = FALSE], ids)
  projected <- function(method) {
    xy <- saved$coordinates[[method]]
    if (!is.data.frame(xy) || !all(c("observation_id", "dim_1", "dim_2") %in% names(xy)) ||
        !benchmark_visual_ids(xy$observation_id, n) || !setequal(xy$observation_id, ids)) {
      stop(method, " coordinate observation IDs must match exactly.", call. = FALSE)
    }
    axes <- xy[match(ids, xy$observation_id), c("dim_1", "dim_2"), drop = FALSE]
    if (!all(vapply(axes, function(x) is.numeric(x) && is.null(dim(x)) && all(is.finite(x)),
                    logical(1)))) {
      stop(method, " requires two finite numeric coordinate columns.", call. = FALSE)
    }
    distances <- as.numeric(stats::dist(axes, method = "euclidean"))
    if (any(!is.finite(distances))) stop(method, " has nonfinite Euclidean distances.", call. = FALSE)
    distances
  }
  # The packed lower triangle stores pairs in the order (1,2), (1,3), ..., (2,3), ...
  pairs <- utils::combn(ids, 2L)
  result <- data.frame(id_1 = pairs[1L, ], id_2 = pairs[2L, ],
                       gower_distance = as.numeric(gower$distances),
                       famd_distance = projected("famd"), umap_distance = projected("umap"))
  for (method in c("gower", "famd", "umap")) {
    ranks <- rank(result[[paste0(method, "_distance")]], ties.method = "average")
    result[[paste0(method, "_rank")]] <- ranks
    # Across all M unordered pairs, map rank 1 to 0% and rank M to 100%.
    result[[paste0(method, "_percentile")]] <- 100 * (ranks - 1) / (nrow(result) - 1)
  }
  result
}

benchmark_visual_identity <- function(dataset_id, feature_sha256) {
  is.character(dataset_id) && length(dataset_id) == 1L && !is.na(dataset_id) &&
    grepl("^bench_s[0-9]{3}_r(0[1-9]|10)$", dataset_id) &&
    is.character(feature_sha256) && length(feature_sha256) == 1L && !is.na(feature_sha256) &&
    grepl("^[0-9a-f]{64}$", feature_sha256)
}

benchmark_visual_coordinates <- function(coordinates, ids, method) {
  if (!is.matrix(coordinates) || !identical(dim(coordinates), c(length(ids), 2L)) ||
      !identical(rownames(coordinates), as.character(ids)) || any(!is.finite(coordinates)) ||
      qr(scale(coordinates, center = TRUE, scale = FALSE))$rank != 2L) {
    stop(method, " must return two usable dimensions in observation ID order.", call. = FALSE)
  }
  data.frame(observation_id = ids, dim_1 = coordinates[, 1], dim_2 = coordinates[, 2],
             row.names = NULL)
}

# Invoke only after fitting. Validates the saved run and separately loads its truth.
plot_benchmark_run <- function(fit, run_id, root = ".") {
  root <- normalizePath(root, winslash = "/", mustWork = TRUE)
  bundle <- read_benchmark_result_bundle(fit$dataset_id, run_id, root)
  record <- bundle$metadata$inputs$true_labels
  truth <- read_benchmark_csv(root, record,
                             paste0("data/simulated/", fit$dataset_id, "/true_labels.csv"))
  truth$observation_id <- benchmark_csv_integers(truth$observation_id)
  truth$true_cluster <- benchmark_csv_integers(truth$true_cluster)
  plot_benchmark_partitions(fit, truth, bundle)
}

# The supplied truth and bundle are validated by plot_benchmark_run() for file inputs.
plot_benchmark_partitions <- function(fit, truth, bundle) {
  metadata <- bundle$metadata
  if (!benchmark_visual_identity(fit$dataset_id, fit$feature_sha256) ||
      !identical(fit$dataset_id, metadata$dataset_id) ||
      !identical(fit$feature_sha256, tolower(metadata$inputs$features$sha256)) ||
      !isTRUE(fit$K == metadata$scenario$n_clusters)) {
    stop("Plot inputs must match the embedding dataset, feature hash and K.", call. = FALSE)
  }
  titles <- c(true = "True generating clusters", huang = "Huang k-prototypes",
              gower_kproto = "Gower k-prototypes", gower_pam = "Gower PAM")
  methods <- names(titles)[-1L]
  ids <- fit$famd$coordinates$observation_id
  assignments <- bundle$assignments
  metrics <- bundle$metrics
  if (!identical(ids, fit$umap$coordinates$observation_id) ||
      !identical(assignments$dataset_id, rep(fit$dataset_id, nrow(assignments))) ||
      !identical(metrics$dataset_id, rep(fit$dataset_id, length(methods))) ||
      !all(assignments$method %in% methods) || anyDuplicated(metrics$method) ||
      !setequal(metrics$method, methods)) {
    stop("Plot inputs must match the embedding IDs, dataset and method identities.", call. = FALSE)
  }
  align <- function(partition, column, failed = FALSE) {
    key <- partition$observation_id
    if (length(key) != length(ids) || anyDuplicated(key) || !setequal(key, ids)) {
      stop("Expected exact observation ID coverage in every partition.", call. = FALSE)
    }
    cluster <- partition[[column]][match(ids, key)]
    if (length(cluster) != length(ids) ||
        !(if (failed) all(is.na(cluster)) else setequal(cluster, seq_len(fit$K)))) {
      stop("Invalid cluster labels for partition status.", call. = FALSE)
    }
    factor(cluster, levels = seq_len(fit$K))
  }
  colors <- list(true = align(truth, "true_cluster"))
  unavailable <- list()
  for (method in methods) {
    status <- metrics[match(method, metrics$method), , drop = FALSE]
    if (!status$clustering_status %in% c("success", "failure")) {
      stop("Invalid clustering status for ", method, ".", call. = FALSE)
    }
    failed <- status$clustering_status == "failure"
    partition <- assignments[assignments$method == method, , drop = FALSE]
    cluster <- align(partition, "predicted_cluster", failed)
    if (failed) unavailable[[method]] <- status else colors[[method]] <- cluster
  }
  panels <- function(coordinates, embedding, axes) {
    xlim <- range(coordinates$dim_1)
    ylim <- range(coordinates$dim_2)
    lapply(stats::setNames(names(colors), names(colors)), function(panel) {
      data <- transform(coordinates, cluster = colors[[panel]])
      ggplot2::ggplot(data, ggplot2::aes(dim_1, dim_2, colour = cluster)) +
        ggplot2::geom_point(size = 2, alpha = 0.8) +
        ggplot2::coord_equal(xlim = xlim, ylim = ylim) +
        ggplot2::labs(title = paste(fit$dataset_id, embedding, "-", titles[[panel]]),
                      x = axes[1], y = axes[2], colour = titles[[panel]]) +
        ggplot2::theme_minimal()
    })
  }
  list(famd = panels(fit$famd$coordinates, "FAMD",
                     sprintf("Dimension %d (%.1f%% inertia)", 1:2, fit$famd$eigenvalues[1:2, 2])),
       umap = panels(fit$umap$coordinates, "UMAP", c("UMAP 1", "UMAP 2")),
       unavailable = unavailable)
}
