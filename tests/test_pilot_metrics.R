# Regression checks for ID alignment, permutation invariance and failed runs.
# Run from the repository root: Rscript tests/test_pilot_metrics.R
source("R/metrics.R")
expect_error <- function(expression, pattern) {
  error <- tryCatch({ force(expression); NULL }, error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

stopifnot(calculate_ari(c(1, 1, 2, 2), c("B", "B", "A", "A")) == 1,
          isTRUE(all.equal(calculate_ari(c(1, 1, 2, 2), c(1, 2, 1, 2)), -0.5)))
expect_error(calculate_ari(c(1, 2), c(1, NA)), "complete label vectors")
expect_error(calculate_ari(c(1, 2), c(1, 2, 3)), "equal length")

labels <- load_pilot_true_labels()
assignments <- load_pilot_assignments()
clustering_metadata <- yaml::read_yaml("results/runs/pilot_001_clustering_metadata.yml")
baseline <- evaluate_pilot_clustering(labels, assignments, clustering_metadata)
reversed <- evaluate_pilot_clustering(labels, assignments[100:1, ], clustering_metadata)
stopifnot(identical(baseline, reversed))
renamed <- assignments
for (column in names(renamed)[-1]) renamed[[column]] <- paste0("cluster_", 10 - renamed[[column]])
stopifnot(identical(baseline, evaluate_pilot_clustering(labels, renamed, clustering_metadata)))
invalid <- assignments
invalid$observation_id[1] <- invalid$observation_id[2]
expect_error(align_pilot_observations(labels, invalid), "unique observation IDs")
invalid <- assignments
invalid$observation_id[1] <- 101
expect_error(align_pilot_observations(labels, invalid), "unique observation IDs")
expect_error(align_pilot_observations(labels, assignments[-1, ]), "unique observation IDs")

failed_metadata <- clustering_metadata
failed_metadata$methods$huang$status <- "failure"
failed_metadata$methods$huang$errors <- "Recorded clustering failure"
missing_predictions <- assignments
missing_predictions$huang_cluster <- NA_integer_
failed <- evaluate_pilot_clustering(labels, missing_predictions, failed_metadata)
stopifnot(failed$status[failed$method == "huang"] == "clustering_failure",
          is.na(failed$ari[failed$method == "huang"]),
          grepl("Recorded clustering failure", failed$errors[failed$method == "huang"]),
          sum(failed$status == "success") == 2L)
incomplete <- assignments
incomplete$huang_cluster[1] <- NA_integer_
incomplete_result <- evaluate_pilot_clustering(labels, incomplete, clustering_metadata)
stopifnot(incomplete_result$status[incomplete_result$method == "huang"] == "evaluation_failure",
          is.na(incomplete_result$ari[incomplete_result$method == "huang"]),
          sum(incomplete_result$status == "success") == 2L)

input_paths <- c("data/simulated/pilot_001_labels.csv",
                 "results/runs/pilot_001_cluster_assignments.csv",
                 "results/runs/pilot_001_clustering_metadata.yml")
before <- tools::md5sum(input_paths)
source("scripts/04_evaluate_pilot_clustering.R")
stopifnot(identical(before, tools::md5sum(input_paths)))
saved <- utils::read.csv("results/metrics/pilot_001_clustering_metrics.csv")
saved_metadata <- yaml::read_yaml("results/metrics/pilot_001_evaluation_metadata.yml")
stopifnot(nrow(saved) == 3L, isTRUE(all.equal(saved$ari, baseline$ari, tolerance = 1e-14)),
          identical(saved$method, baseline$method), saved_metadata$observations == 100L,
          identical(saved_metadata$successful_methods, baseline$method),
          identical(saved_metadata$metric$function_used, "mclust::adjustedRandIndex"))
for (method in saved$method) {
  stopifnot(isTRUE(all.equal(saved$runtime_seconds[saved$method == method],
                            clustering_metadata$methods[[method]]$runtime_seconds,
                            tolerance = 1e-14)))
}
cat("\nPilot metrics regression checks PASSED\n")
