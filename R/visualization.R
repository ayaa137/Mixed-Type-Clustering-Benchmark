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
  plot_data <- fit$coordinates
  validate_evaluation_ids(plot_data, "FAMD coordinates")
  validate_evaluation_ids(partition, title)
  clusters <- partition[[cluster_column]][match(plot_data$observation_id, partition$observation_id)]
  if (length(clusters) != nrow(plot_data) ||
      anyNA(clusters) || any(trimws(as.character(clusters)) == "")) {
    stop("Every FAMD observation must have a cluster in ", cluster_column, ".", call. = FALSE)
  }
  plot_data[[cluster_column]] <- factor(clusters)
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
