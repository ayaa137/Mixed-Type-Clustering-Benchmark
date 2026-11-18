# Run from the repository root: Rscript tests/test_pilot_famd.R
source("R/clustering.R")
source("R/metrics.R")
source("R/visualization.R")

pilot <- load_pilot_clustering_data()
original <- pilot$features
# A nonsequential ID order checks that IDs travel with the input rows.
ids <- rev(pilot$observation_id)
result <- fit_pilot_famd(pilot$features, ids)
stopifnot(
  identical(pilot$features, original),
  is.ordered(pilot$features$ordinal_1),
  identical(names(result$coordinates), c("observation_id", "dim_1", "dim_2")),
  identical(result$coordinates$observation_id, ids),
  all(is.finite(as.matrix(result$coordinates[, c("dim_1", "dim_2")]))),
  nrow(result$eigenvalues) >= 2L,
  all(result$eigenvalues[1:2, 1] > 0)
)

expected_features <- original
expected_features$ordinal_1 <- factor(as.character(original$ordinal_1),
                                      levels = levels(original$ordinal_1))
expected <- FactoMineR::FAMD(expected_features, ncp = 2, graph = FALSE)
stopifnot(
  isTRUE(all.equal(unname(as.matrix(result$coordinates[, -1])),
                   unname(expected$ind$coord), tolerance = 1e-12)),
  isTRUE(all.equal(result$eigenvalues, expected$eig, tolerance = 1e-12))
)

for (bad_ids in list(ids[-1], c(ids[-1], ids[2]), replace(ids, 1, NA_integer_))) {
  error <- tryCatch(fit_pilot_famd(pilot$features, bad_ids), error = identity)
  stopifnot(inherits(error, "error"), grepl("unique observation ID", conditionMessage(error)))
}

labels <- load_pilot_true_labels()
plot <- plot_pilot_famd_true_clusters(result, labels)
shuffled <- plot_pilot_famd_true_clusters(result, labels[rev(seq_len(nrow(labels))), ])
stopifnot(
  identical(plot$data, shuffled$data),
  identical(plot$data$observation_id, ids),
  identical(as.character(plot$data$true_cluster), as.character(labels$true_cluster[ids]))
)
for (bad_labels in list(labels[-1, ], replace(labels, "observation_id", rep(1L, 100)),
                        replace(labels, "true_cluster", rep(NA_integer_, 100)))) {
  error <- tryCatch(plot_pilot_famd_true_clusters(result, bad_labels), error = identity)
  stopifnot(inherits(error, "error"))
}

assignments <- load_pilot_assignments()
predicted <- plot_pilot_famd_predicted_clusters(result, assignments)
shuffled_assignments <- assignments[c(seq(2L, 100L, 2L), seq(1L, 99L, 2L)), ]
shuffled_plots <- plot_pilot_famd_predicted_clusters(result, shuffled_assignments)
stopifnot(identical(names(predicted), c("huang", "gower_kproto", "gower_pam")))
for (method in names(predicted)) {
  panel <- predicted[[method]]
  column <- paste0(method, "_cluster")
  expected_clusters <- assignments[[column]][match(ids, assignments$observation_id)]
  stopifnot(
    identical(panel$data, shuffled_plots[[method]]$data),
    identical(panel$data[names(result$coordinates)], plot$data[names(result$coordinates)]),
    identical(as.character(panel$data[[column]]), as.character(expected_clusters)),
    identical(panel$coordinates$limits, plot$coordinates$limits),
    identical(panel$coordinates$ratio, plot$coordinates$ratio),
    identical(panel$labels[c("x", "y")], plot$labels[c("x", "y")])
  )
}
for (bad_assignments in list(assignments[-1, ],
                             replace(assignments, "observation_id", rep(1L, 100)),
                             replace(assignments, "gower_pam_cluster", rep(NA_integer_, 100)))) {
  error <- tryCatch(plot_pilot_famd_predicted_clusters(result, bad_assignments), error = identity)
  stopifnot(inherits(error, "error"))
}
cat("Pilot FAMD checks PASSED\n")
