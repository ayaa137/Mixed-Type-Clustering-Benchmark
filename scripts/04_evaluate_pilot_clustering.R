# Run from the repository root: Rscript scripts/04_evaluate_pilot_clustering.R
for (package in c("mclust", "yaml")) {
  if (!requireNamespace(package, quietly = TRUE)) {
    stop("Required R package is not installed: ", package, call. = FALSE)
  }
}
source("R/metrics.R")

input_files <- list(
  true_labels = "data/simulated/pilot_001_labels.csv",
  assignments = "results/runs/pilot_001_cluster_assignments.csv",
  clustering_metadata = "results/runs/pilot_001_clustering_metadata.yml"
)
labels <- load_pilot_true_labels(input_files$true_labels)
assignments <- load_pilot_assignments(input_files$assignments)
clustering_metadata <- yaml::read_yaml(input_files$clustering_metadata, eval.expr = FALSE)
metrics <- evaluate_pilot_clustering(labels, assignments, clustering_metadata)

evaluation_metadata <- list(
  scenario_id = "pilot_001",
  metric = list(
    name = "Adjusted Rand Index (ARI)",
    definition = paste(
      "Hubert-Arabie chance-adjusted pair-counting agreement between partitions.",
      "ARI = (S - A*B/T) / ((A+B)/2 - A*B/T), where S=sum_ij choose(n_ij,2),",
      "A=sum_i choose(a_i,2), B=sum_j choose(b_j,2), T=choose(n,2).",
      "Value 1 denotes identical partitions; expected value under fixed-margin",
      "random partitions is 0; negative values are possible."
    ),
    package = "mclust", function_used = "mclust::adjustedRandIndex",
    package_version = as.character(utils::packageVersion("mclust")),
    label_handling = "Permutation-invariant; cluster numbers passed directly without relabeling"
  ),
  software = list(R = as.character(getRversion()), yaml = as.character(utils::packageVersion("yaml"))),
  input_files = input_files,
  input_md5 = as.list(tools::md5sum(unlist(input_files, use.names = FALSE))),
  observations = nrow(labels),
  alignment = "Unique IDs 1..100 required in both files; predictions matched to true-label IDs; no rows dropped",
  runtime_source = "Saved runtime_seconds from clustering metadata, copied without remeasurement",
  successful_methods = metrics$method[metrics$status == "success"],
  status_definition = list(success = "ARI calculated on all 100 observations",
                           clustering_failure = "Clustering failed; ARI skipped",
                           evaluation_failure = "Successful clustering record could not be evaluated"),
  method_diagnostics = lapply(seq_len(nrow(metrics)), function(index) {
    as.list(metrics[index, c("method", "status", "warnings", "errors")])
  }),
  warnings = unname(metrics$warnings[nzchar(metrics$warnings)]),
  errors = unname(metrics$errors[nzchar(metrics$errors)])
)

output_dir <- file.path("results", "metrics")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
utils::write.csv(metrics, file.path(output_dir, "pilot_001_clustering_metrics.csv"),
                 row.names = FALSE, na = "NA")
yaml::write_yaml(evaluation_metadata, file.path(output_dir, "pilot_001_evaluation_metadata.yml"),
                  precision = 17)
cat("Pilot 001 ARI ranking (descending)\n")
print(metrics[, c("method", "ari", "runtime_seconds", "status")], row.names = FALSE, digits = 6)
for (index in seq_len(nrow(metrics))) {
  if (nzchar(metrics$warnings[index])) cat(metrics$method[index], "warnings:", metrics$warnings[index], "\n")
  if (nzchar(metrics$errors[index])) cat(metrics$method[index], "errors:", metrics$errors[index], "\n")
}
cat("Saved Pilot 001 clustering metrics and evaluation metadata under results/metrics/\n")
if (any(metrics$status == "evaluation_failure")) {
  stop("Evaluation failures were recorded. See the saved evaluation metadata.", call. = FALSE)
}
