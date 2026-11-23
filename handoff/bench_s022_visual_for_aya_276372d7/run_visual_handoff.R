args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2L, dir.exists(args[1]), !file.exists(args[2]))
handoff <- normalizePath(args[1], winslash = "/")
output <- args[2]
source("scripts/run_bench_s022_visual_synthesis.R")
provenance <- yaml::read_yaml(file.path(handoff, "provenance.yml"), eval.expr = FALSE)
for (path in names(provenance$visual_source_sha256)) {
  s022_verify_file(normalizePath(".", winslash = "/"), path, provenance$visual_source_sha256[[path]])
}
input <- file.path(handoff, "input")
archive <- file.path(handoff, "archive")
preflight <- preflight_s022_visual_synthesis("s022-inputs.yml", input, archive)
stopifnot(identical(s022_settings, list(seed = 20261119L, fitted_neighbors = 15L, evaluation_k = 15L)))
visual <- run_bench_s022_visual_synthesis("s022-inputs.yml", input, archive)
for (id in s022_ids) {
  for (method in s022_methods) {
    d <- visual$cases[[id]]$diagnostics[[method]]
    if (!identical(d$status, "success")) stop(id, " ", method, ": ", d$error)
  }
}
rows <- do.call(rbind, lapply(s022_ids, function(id) {
  do.call(rbind, lapply(s022_methods, function(method) {
    d <- visual$cases[[id]]$diagnostics[[method]]
    data.frame(dataset_id = id, embedding_method = method,
               local_neighborhood_preservation = d$metrics[["mean_preservation"]],
               global_distance_rank_agreement = d$metrics[["spearman"]])
  }))
}))
metrics <- names(rows)[3:4]
summary <- do.call(rbind, lapply(s022_methods, function(method) {
  do.call(rbind, lapply(metrics, function(metric) {
    x <- rows[rows$embedding_method == method, metric]
    data.frame(embedding_method = method, metric = metric, repetitions = length(x),
               mean = mean(x), sample_sd = sd(x), median = median(x),
               minimum = min(x), maximum = max(x))
  }))
}))
numerical <- file.path(handoff, "numerical_source")
inventory <- read.csv(file.path(numerical, "handoff_manifest.csv"))
ari_path <- "bench_s022_numerical_summary.csv"
ari <- read.csv(s022_verify_file(numerical, ari_path,
                                inventory$sha256[match(ari_path, inventory$relative_path)]))
stopifnot(nrow(rows) == 10L, all(is.finite(as.matrix(rows[metrics]))),
          all(summary$repetitions == 5L), all(visual$paired$pairs == 5L),
          nrow(ari) == 15L, all(ari$status == "success"),
          identical(sort(unique(ari$dataset_id)), s022_ids),
          !anyDuplicated(ari[c("dataset_id", "method")]))
for (id in s022_ids) {
  hash <- inventory$sha256[inventory$dataset_id == id & inventory$file_role == "features"]
  stopifnot(identical(preflight$cases[[id]]$dataset$feature_sha256, hash))
}
names(ari)[names(ari) == "method"] <- "clustering_method"
combined <- merge(rows, ari, by = "dataset_id")
stopifnot(nrow(combined) == 30L,
          !anyDuplicated(combined[c("dataset_id", "embedding_method", "clustering_method")]))
stopifnot(dir.create(output))
write.csv(rows, file.path(output, "visual_fidelity_by_repetition.csv"), row.names = FALSE)
write.csv(summary, file.path(output, "visual_fidelity_summary.csv"), row.names = FALSE)
write.csv(visual$paired, file.path(output, "paired_fidelity_differences.csv"), row.names = FALSE)
write.csv(combined, file.path(output, "visual_fidelity_and_ari.csv"), row.names = FALSE)
saveRDS(visual, file.path(output, "visual_run.rds"))
writeLines(capture.output(sessionInfo()), file.path(output, "session_info.txt"))
print(summary, row.names = FALSE)
print(visual$paired, row.names = FALSE)


