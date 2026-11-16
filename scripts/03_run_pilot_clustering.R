# Run from the repository root: Rscript scripts/03_run_pilot_clustering.R
if (!requireNamespace("yaml", quietly = TRUE)) {
  stop("Required R package 'yaml' is not installed.", call. = FALSE)
}
source("R/clustering.R")

pilot <- load_pilot_clustering_data()
# Assumption: use a fixed clustering seed, reset separately for each random
# method. PAM original BUILD + SWAP is deterministic and has no random seed.
runs <- run_pilot_clustering(pilot$features, seed = 20261119L, nstart = 20L)
assignments <- data.frame(
  observation_id = pilot$observation_id,
  huang_cluster = runs$huang$assignment,
  gower_kproto_cluster = runs$gower_kproto$assignment,
  gower_pam_cluster = runs$gower_pam$assignment
)
metadata <- list(
  scenario_id = pilot$scenario_id,
  observations = nrow(pilot$features), clusters_requested = 3L,
  feature_columns = names(pilot$features),
  feature_classes = lapply(pilot$features, class),
  input_files = c("data/simulated/pilot_001_features.csv", "data/simulated/pilot_001_metadata.yml"),
  true_labels_used = FALSE,
  observation_id_contract = "1-based feature CSV data row number",
  software = list(R = as.character(getRversion()), yaml = as.character(utils::packageVersion("yaml"))),
  runtime_definition = "Elapsed seconds for validation, package loading, seed setup and method fit; PAM includes daisy computation; excludes file I/O",
  failure_export = "A failed method has NA assignments; error details are recorded and other methods continue",
  ordinal_note = "Huang ignores ordinal order; Gower kproto uses empirical ranks; daisy uses ordered level scores",
  methods = lapply(runs, function(run) run[names(run) != "assignment"])
)
output_dir <- file.path("results", "runs")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
utils::write.csv(assignments, file.path(output_dir, "pilot_001_cluster_assignments.csv"),
                 row.names = FALSE, na = "NA")
yaml::write_yaml(metadata, file.path(output_dir, "pilot_001_clustering_metadata.yml"), precision = 17)

cat("Pilot 001 clustering run complete\n")
for (run in runs) {
  cat(sprintf("%s  %s  %.3f seconds  %d warnings  %d errors\n",
              run$method, run$status, run$runtime_seconds, length(run$warnings), length(run$errors)))
  for (text in run$warnings) cat("  Warning:", text, "\n")
  for (text in run$errors) cat("  Error:", text, "\n")
}
cat("Saved assignments and run metadata under results/runs/\n")
if (any(vapply(runs, function(run) run$status != "success", logical(1)))) {
  stop("One or more methods failed. Results and failure details have been saved.", call. = FALSE)
}
