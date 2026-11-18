# Pilot 001 FAMD. Load R/clustering.R for the shared loader and validator.
fit_pilot_famd <- function(features, observation_id) {
  validate_clustering_features(features)
  if (!is.numeric(observation_id) || !is.null(dim(observation_id)) ||
      length(observation_id) != nrow(features) ||
      any(!is.finite(observation_id)) || anyDuplicated(observation_id)) {
    stop("Expected one finite, unique observation ID per feature row.", call. = FALSE)
  }

  fit_features <- features[, c("numeric_1", "categorical_1", "ordinal_1"), drop = FALSE]
  # Use category indicators without assigning distances between ordinal levels.
  fit_features$ordinal_1 <- factor(fit_features$ordinal_1,
                                   levels = levels(features$ordinal_1), ordered = FALSE)
  fit <- FactoMineR::FAMD(fit_features, ncp = 2, graph = FALSE)
  coordinates <- fit$ind$coord
  eigenvalues <- fit$eig
  if (!is.matrix(coordinates) || !identical(dim(coordinates), c(nrow(features), 2L)) ||
      !identical(rownames(coordinates), rownames(fit_features)) ||
      any(!is.finite(coordinates)) || nrow(eigenvalues) < 2L ||
      any(!is.finite(eigenvalues[1:2, 1])) ||
      any(eigenvalues[1:2, 1] <= sqrt(.Machine$double.eps))) {
    stop("FAMD must return two usable dimensions in feature row order.", call. = FALSE)
  }

  list(
    coordinates = data.frame(observation_id = observation_id,
                             dim_1 = coordinates[, 1], dim_2 = coordinates[, 2],
                             row.names = NULL),
    eigenvalues = eigenvalues
  )
}

# Use the validated Pilot 001 features in their original row order.
compute_pilot_gower_distances <- function(features, observation_id) {
  validate_clustering_features(features)
  if (!is.numeric(observation_id) || !is.null(dim(observation_id)) ||
      length(observation_id) != nrow(features) || anyDuplicated(observation_id) ||
      !setequal(observation_id, seq_len(nrow(features)))) {
    stop("Expected the 100 unique observation IDs 1 through 100.", call. = FALSE)
  }

  # Match the Gower PAM specification, including ordered-level scoring.
  distances <- cluster::daisy(features, metric = "gower", stand = FALSE,
                              weights = c(1, 1, 1))
  distance_matrix <- as.matrix(distances)
  if (!identical(dim(distance_matrix), rep(nrow(features), 2L)) ||
      any(!is.finite(distance_matrix)) || any(distance_matrix < 0 | distance_matrix > 1) ||
      !isSymmetric(distance_matrix) || any(diag(distance_matrix) != 0)) {
    stop("Expected finite, symmetric Gower distances in [0, 1] with a zero diagonal.",
         call. = FALSE)
  }

  list(distances = distances, observation_id = observation_id)
}

fit_pilot_umap <- function(features, observation_id) {
  gower <- compute_pilot_gower_distances(features, observation_id)
  ids <- as.character(gower$observation_id)
  distances <- gower$distances
  attr(distances, "Labels") <- ids
  settings <- list(n_components = 2L, n_neighbors = 15L, min_dist = 0.1, spread = 1,
                   init = "spectral", n_threads = 1L, n_sgd_threads = 1L,
                   fast_sgd = FALSE, ret_model = FALSE, seed = 20261119L,
                   n_epochs = 500L, batch = FALSE, verbose = FALSE)

  caller_kind <- RNGkind()
  caller_seed <- get0(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  on.exit({
    do.call(RNGkind, as.list(caller_kind))
    if (!is.null(caller_seed)) {
      assign(".Random.seed", caller_seed, envir = .GlobalEnv)
    } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  RNGkind("Mersenne-Twister", "Inversion", "Rejection")
  rng_kind <- RNGkind()
  set.seed(settings$seed)
  embedding <- do.call(uwot::umap, c(list(X = distances), settings))

  if (!is.matrix(embedding) || !identical(dim(embedding), c(length(ids), 2L)) ||
      !identical(rownames(embedding), ids) || any(!is.finite(embedding)) ||
      qr(scale(embedding, center = TRUE, scale = FALSE))$rank != 2L) {
    stop("UMAP must return two usable dimensions in observation ID order.", call. = FALSE)
  }

  list(
    coordinates = data.frame(observation_id = gower$observation_id,
                             umap_1 = embedding[, 1], umap_2 = embedding[, 2],
                             row.names = NULL),
    settings = settings,
    metadata = list(
      R = as.character(getRversion()), platform = R.version$platform,
      uwot = as.character(utils::packageVersion("uwot")),
      cluster = as.character(utils::packageVersion("cluster")),
      rng_kind = rng_kind,
      distance = list(metric = "gower", stand = FALSE, weights = c(1, 1, 1),
                      ordinal_scoring = "Range-normalized ordered level codes",
                      ordinal_levels = levels(features$ordinal_1))
    )
  )
}

# Load R/metrics.R for the shared Pilot 001 ID validator.
plot_pilot_famd_true_clusters <- function(fit, labels) {
  plot_pilot_famd_partition(fit, labels, "true_cluster", "true cluster", "True cluster")
}

plot_pilot_famd_predicted_clusters <- function(fit, assignments) {
  methods <- c(huang = "Huang k-prototypes",
               gower_kproto = "Gower k-prototypes",
               gower_pam = "Gower PAM")
  plots <- lapply(names(methods), function(method) {
    title <- methods[[method]]
    plot_pilot_famd_partition(fit, assignments, paste0(method, "_cluster"),
                              title, paste(title, "cluster"))
  })
  stats::setNames(plots, names(methods))
}

plot_pilot_famd_partition <- function(fit, partition, cluster_column, title, legend) {
  plot_data <- join_pilot_embedding_clusters(fit$coordinates, partition, cluster_column,
                                             "FAMD", title)
  inertia <- fit$eigenvalues[1:2, 2]

  ggplot2::ggplot(plot_data, ggplot2::aes(dim_1, dim_2, colour = .data[[cluster_column]])) +
    ggplot2::geom_point(size = 2, alpha = 0.8) +
    ggplot2::coord_equal(xlim = range(plot_data$dim_1), ylim = range(plot_data$dim_2)) +
    ggplot2::labs(title = paste("Pilot 001 FAMD by", title),
                  x = sprintf("Dimension 1 (%.1f%% inertia)", inertia[1]),
                  y = sprintf("Dimension 2 (%.1f%% inertia)", inertia[2]),
                  colour = legend) +
    ggplot2::theme_minimal()
}

join_pilot_embedding_clusters <- function(coordinates, partition, cluster_column, embedding, title) {
  validate_evaluation_ids(coordinates, paste(embedding, "coordinates"))
  validate_evaluation_ids(partition, title)
  clusters <- partition[[cluster_column]][match(coordinates$observation_id, partition$observation_id)]
  if (length(clusters) != nrow(coordinates) ||
      anyNA(clusters) || any(trimws(as.character(clusters)) == "")) {
    stop("Every ", embedding, " observation must have a cluster in ", cluster_column, ".",
         call. = FALSE)
  }
  coordinates[[cluster_column]] <- factor(clusters)
  coordinates
}

plot_pilot_umap_clusters <- function(fit, labels, assignments) {
  titles <- c(true = "True generating clusters", huang = "Huang k-prototypes",
              gower_kproto = "Gower k-prototypes", gower_pam = "Gower PAM")
  x_limits <- range(fit$coordinates$umap_1)
  y_limits <- range(fit$coordinates$umap_2)
  plots <- lapply(names(titles), function(panel) {
    title <- titles[[panel]]
    partition <- if (panel == "true") labels else assignments
    cluster_column <- paste0(panel, "_cluster")
    plot_data <- join_pilot_embedding_clusters(fit$coordinates, partition, cluster_column,
                                               "UMAP", title)
    ggplot2::ggplot(plot_data, ggplot2::aes(umap_1, umap_2, colour = .data[[cluster_column]])) +
      ggplot2::geom_point(size = 2, alpha = 0.8) +
      ggplot2::coord_equal(xlim = x_limits, ylim = y_limits) +
      ggplot2::labs(title = paste("Pilot 001 UMAP -", title),
                    x = "UMAP 1", y = "UMAP 2", colour = title) +
      ggplot2::theme_minimal()
  })
  stats::setNames(plots, names(titles))
}
