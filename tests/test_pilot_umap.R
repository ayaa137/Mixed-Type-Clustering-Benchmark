# Run from the repository root: Rscript tests/test_pilot_umap.R
source("R/clustering.R")
source("R/metrics.R")
source("R/visualization.R")

pilot <- load_pilot_clustering_data()
rows <- rev(seq_len(nrow(pilot$features)))
features <- pilot$features[rows, ]
ids <- pilot$observation_id[rows]
original <- serialize(features, NULL)

gower <- compute_pilot_gower_distances(features, ids)
pam_input <- cluster::daisy(features, metric = "gower", stand = FALSE, weights = rep(1, 3))
stopifnot(inherits(gower$distances, "dist"), identical(gower$distances, pam_input))

RNGkind("L'Ecuyer-CMRG", "Inversion", "Rejection")
set.seed(19)
caller_kind <- RNGkind()
caller_seed <- .Random.seed
first <- fit_pilot_umap(features, ids)
stopifnot(identical(RNGkind(), caller_kind), identical(.Random.seed, caller_seed))

rm(".Random.seed", envir = .GlobalEnv)
second <- fit_pilot_umap(features, ids)
stopifnot(!exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE),
          identical(RNGkind(), caller_kind),
          identical(first, second),
          identical(serialize(features, NULL), original))

coordinates <- first$coordinates
stopifnot(
  identical(dim(coordinates), c(100L, 3L)),
  identical(names(coordinates), c("observation_id", "umap_1", "umap_2")),
  identical(coordinates$observation_id, ids),
  all(is.finite(as.matrix(coordinates[, -1]))),
  identical(first$settings$seed, 20261119L)
)

bad_ids <- replace(ids, 1, ids[2])
error <- tryCatch(fit_pilot_umap(features, bad_ids), error = identity)
stopifnot(inherits(error, "error"), grepl("unique observation IDs", conditionMessage(error)))

labels <- load_pilot_true_labels()
assignments <- load_pilot_assignments()
plots <- plot_pilot_umap_clusters(first, labels, assignments)
shuffled <- plot_pilot_umap_clusters(second, labels[rows, ],
                                     assignments[c(seq(2, 100, 2), seq(1, 99, 2)), ])
stopifnot(identical(names(plots), c("true", "huang", "gower_kproto", "gower_pam")))

png_bytes <- function(plot) {
  path <- tempfile(fileext = ".png")
  on.exit(unlink(path))
  ggplot2::ggsave(path, plot = plot, width = 7, height = 6, units = "in",
                  dpi = 150, bg = "white")
  readBin(path, what = "raw", n = file.size(path))
}

for (panel in names(plots)) {
  plot <- plots[[panel]]
  partition <- if (panel == "true") labels else assignments
  column <- paste0(panel, "_cluster")
  expected <- partition[[column]][match(ids, partition$observation_id)]
  stopifnot(
    identical(plot$data, shuffled[[panel]]$data),
    identical(plot$data[names(coordinates)], coordinates),
    identical(as.character(plot$data[[column]]), as.character(expected)),
    identical(plot$coordinates$limits, plots$true$coordinates$limits),
    identical(plot$coordinates$ratio, 1),
    identical(plot$labels$x, "UMAP 1"), identical(plot$labels$y, "UMAP 2"),
    identical(png_bytes(plot), png_bytes(shuffled[[panel]]))
  )
}

for (bad_ids in list(ids[-1], replace(ids, 1, ids[2]), replace(ids, 1, 101L),
                     replace(ids, 1, NA_integer_))) {
  bad_rows <- seq_along(bad_ids)
  bad_labels <- labels[bad_rows, ]
  bad_assignments <- assignments[bad_rows, ]
  bad_labels$observation_id <- bad_ids
  bad_assignments$observation_id <- bad_ids
  for (overlay in list(list(bad_labels, assignments), list(labels, bad_assignments))) {
    error <- tryCatch(plot_pilot_umap_clusters(first, overlay[[1]], overlay[[2]]), error = identity)
    stopifnot(inherits(error, "error"), grepl("unique observation IDs", conditionMessage(error)))
  }
}
cat("Pilot UMAP checks PASSED\n")
