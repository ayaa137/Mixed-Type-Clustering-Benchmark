# Run from the repository root: Rscript tests/test_pilot_gower.R
source("R/clustering.R")
source("R/visualization.R")

pilot <- load_pilot_clustering_data()
original <- pilot$features
row_order <- rev(seq_len(nrow(original)))
result <- compute_pilot_gower_distances(original[row_order, ], pilot$observation_id[row_order])

# The same feature order and daisy arguments used by the Gower PAM fit.
pam_input <- cluster::daisy(original, metric = "gower", stand = FALSE, weights = rep(1, 3))
stopifnot(
  inherits(result$distances, "dist"),
  identical(result$observation_id, pilot$observation_id[row_order]),
  identical(as.matrix(result$distances), as.matrix(pam_input)[row_order, row_order]),
  identical(pilot$features, original),
  is.numeric(original$numeric_1),
  is.factor(original$categorical_1), !is.ordered(original$categorical_1),
  is.ordered(original$ordinal_1),
  identical(levels(original$ordinal_1), paste0("ord_", 1:8))
)

# Keep the full pilot schema and isolate the ordinal contribution in three rows.
example <- original
example$numeric_1[1:3] <- original$numeric_1[1]
example$categorical_1[1:3] <- original$categorical_1[1]
example$ordinal_1[1:3] <- c("ord_1", "ord_2", "ord_8")
distances <- as.matrix(compute_pilot_gower_distances(example, pilot$observation_id)$distances)
# Numeric and nominal contributions are zero. The ordinal gap is divided by 7
# and then by 3 because the three features have equal weights.
stopifnot(isTRUE(all.equal(unname(distances[1, 2:3]), c(1 / 21, 1 / 3))))

ids <- pilot$observation_id
for (bad_ids in list(ids[-1], replace(ids, 1, 2L), replace(ids, 1, NA_integer_),
                     replace(ids, 1, 101L))) {
  error <- tryCatch(compute_pilot_gower_distances(original, bad_ids), error = identity)
  stopifnot(inherits(error, "error"), grepl("unique observation IDs", conditionMessage(error)))
}
cat("Pilot Gower distance checks PASSED\n")
