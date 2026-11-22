# Run from the repository root: Rscript scripts/visualization/05_visualize_umap.R
source("R/clustering.R")
source("R/metrics.R")
source("R/visualization.R")

pilot <- load_pilot_clustering_data()
fit <- fit_pilot_umap(pilot$features, pilot$observation_id)
labels <- load_pilot_true_labels()
assignments <- load_pilot_assignments()
plots <- plot_pilot_umap_clusters(fit, labels, assignments)

figure_dir <- file.path("results", "figures", "pilot_001", "visualization")
dir.create(figure_dir, recursive = TRUE, showWarnings = FALSE)
for (panel in names(plots)) {
  ggplot2::ggsave(file.path(figure_dir, paste0("umap_", panel, "_clusters.png")),
                  plot = plots[[panel]], width = 7, height = 6, units = "in",
                  dpi = 150, bg = "white")
}
