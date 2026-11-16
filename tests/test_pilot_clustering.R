# Regression checks for label leakage, reproducibility, and failure reporting.
# Run from the repository root: Rscript tests/test_pilot_clustering.R
source("R/clustering.R")
pilot <- load_pilot_clustering_data()
stopifnot(identical(names(pilot), c("features", "observation_id", "scenario_id")),
          is.numeric(pilot$features$numeric_1),
          is.factor(pilot$features$categorical_1),
          !is.ordered(pilot$features$categorical_1),
          is.ordered(pilot$features$ordinal_1))

# Keep all three source files byte-identical across the complete script run.
input_paths <- file.path("data/simulated", paste0("pilot_001_", c("features.csv", "labels.csv", "metadata.yml")))
input_hashes <- tools::md5sum(input_paths)
source("scripts/03_run_pilot_clustering.R")
first_runs <- runs
repeated_runs <- run_pilot_clustering(pilot$features)
for (method in names(first_runs)) {
  stopifnot(first_runs[[method]]$status == "success",
            repeated_runs[[method]]$status == "success",
            identical(first_runs[[method]]$assignment, repeated_runs[[method]]$assignment),
            length(first_runs[[method]]$assignment) == 100L,
            setequal(unique(first_runs[[method]]$assignment), 1:3),
            is.finite(first_runs[[method]]$runtime_seconds))
}
stopifnot(identical(input_hashes, tools::md5sum(input_paths)))

# A forbidden extra column must be rejected before calling any algorithm.
invalid_features <- pilot$features
invalid_features$true_cluster <- rep(1L, 100)
failures <- run_pilot_clustering(invalid_features)
for (failure in failures) {
  stopifnot(failure$status == "failure", all(is.na(failure$assignment)),
            length(failure$errors) == 1L, grepl("no labels or IDs", failure$errors))
}
invalid_start <- run_pilot_clustering_method(pilot$features, "huang", nstart = 0)
stopifnot(invalid_start$status == "failure", length(invalid_start$errors) == 1L)

# The loader depends only on feature rows and their schema. It must work even
# when the separate labels file is absent, proving that labels are unnecessary.
temporary_inputs <- tempfile("pilot_clustering_inputs_")
dir.create(temporary_inputs)
stopifnot(all(file.copy(input_paths[c(1, 3)], temporary_inputs)))
without_labels <- load_pilot_clustering_data(temporary_inputs)
stopifnot(identical(without_labels, pilot))
# Verify the resolved target is this test's temporary directory before cleanup.
resolved_temporary_inputs <- normalizePath(temporary_inputs, winslash = "/", mustWork = TRUE)
stopifnot(identical(dirname(resolved_temporary_inputs),
                    normalizePath(tempdir(), winslash = "/", mustWork = TRUE)),
          startsWith(basename(resolved_temporary_inputs), "pilot_clustering_inputs_"))
unlink(temporary_inputs, recursive = TRUE)

saved <- utils::read.csv("results/runs/pilot_001_cluster_assignments.csv")
saved_metadata <- yaml::read_yaml("results/runs/pilot_001_clustering_metadata.yml")
stopifnot(identical(names(saved), c("observation_id", "huang_cluster",
                                  "gower_kproto_cluster", "gower_pam_cluster")),
          identical(saved$observation_id, seq_len(100)),
          identical(saved$huang_cluster, first_runs$huang$assignment),
          identical(saved$gower_kproto_cluster, first_runs$gower_kproto$assignment),
          identical(saved$gower_pam_cluster, first_runs$gower_pam$assignment),
          identical(saved_metadata$true_labels_used, FALSE),
          identical(names(saved_metadata$methods), names(first_runs)))
for (method in names(first_runs)) {
  stopifnot(saved_metadata$methods[[method]]$status == "success",
            length(saved_metadata$methods[[method]]$errors) == 0L)
}
cat("\nPilot clustering regression checks PASSED\n")
