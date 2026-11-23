# Run from the repository root. All artifacts stay under the R temporary directory.
source("R/benchmark_generation.R")
source("R/benchmark_clustering.R")
source("R/metrics.R")
source("R/benchmark_metrics.R")

cases <- c("bench_s002", "bench_s087", "bench_s056", "bench_s041", "bench_s083")
expected <- data.frame(K = c(3L, 8L, 8L, 3L, 8L), n = c(100L, 1000L, 100L, 1000L, 1000L),
                       p = c(3L, 9L, 3L, 9L, 3L), composition = c("C", "C", "O", "O", "E"),
                       PiLow = c(1, .05, 1, .05, .05), BarOmega = c(.01, .1, .1, .01, .1),
                       nominal = c(2L, 8L, 0L, 0L, 1L), ordinal = c(0L, 0L, 2L, 8L, 1L))

check_case <- function(scenario_id, design) {
  dataset <- generate_benchmark(read_benchmark_plan_scenario(scenario_id), 1L)
  metadata <- dataset$metadata
  id <- metadata$dataset_id
  root <- tempfile(id)
  replay_root <- tempfile(paste0(id, "_replay"))
  manifest <- write_benchmark_artifacts(dataset, root, overwrite = FALSE)
  paths <- benchmark_dataset_paths(id)
  features <- load_benchmark_clustering_data(id, root)$features
  nominal <- vapply(features, function(column) is.factor(column) && !is.ordered(column), logical(1))
  ordinal <- vapply(features, is.ordered, logical(1))
  stopifnot(
    identical(dim(features), c(design$n, design$p)), !anyNA(features),
    identical(metadata$K, design$K), identical(metadata$composition, design$composition),
    identical(metadata$generation$PiLow, design$PiLow),
    identical(metadata$generation$requested_BarOmega, design$BarOmega),
    abs(metadata$generation$achieved_BarOmega - design$BarOmega) <= 1e-6,
    identical(metadata$transformation$labels_used, FALSE),
    identical(names(features)[vapply(features, is.numeric, logical(1))], "numeric_1"),
    sum(nominal) == design$nominal, sum(ordinal) == design$ordinal,
    all(lengths(lapply(features[nominal], levels)) == 4L),
    all(lengths(lapply(features[ordinal], levels)) == 8L)
  )

  # Physically separate the label file from both fits.
  held_labels <- file.path(root, "held_labels.csv")
  label_path <- file.path(root, paths[["labels"]])
  stopifnot(file.rename(label_path, held_labels), !file.exists(label_path))
  replay_data <- file.path(replay_root, dirname(paths[["features"]]))
  dir.create(replay_data, recursive = TRUE)
  stopifnot(all(file.copy(file.path(root, paths[c("features", "metadata", "manifest")]), replay_data)),
            !file.exists(file.path(replay_root, paths[["labels"]])))
  cat("Fitting", id, "without labels\n")
  clustering <- run_benchmark_clustering(id, root)
  for (run in clustering$methods) {
    cat(sprintf("  %s %s %.3fs warnings=%s errors=%s\n", run$method, run$status,
                run$runtime_seconds, paste(run$warnings, collapse = "; "),
                paste(run$errors, collapse = "; ")))
  }
  stopifnot(identical(clustering$true_labels_used, FALSE),
            file.rename(held_labels, label_path),
            identical(benchmark_hash(label_path), manifest$sha256[manifest$file_role == "labels"]))
  metrics <- run_benchmark_evaluation(id, root)
  print(metrics[c("method", "ari", "runtime_seconds", "status")], row.names = FALSE)
  stopifnot(all(metrics$status == "success"), all(is.finite(metrics$ari)),
            all(metrics$ari >= -1 & metrics$ari <= 1),
            all(is.finite(metrics$runtime_seconds) & metrics$runtime_seconds >= 0),
            all(c("warnings", "errors") %in% names(metrics)))

  replay <- run_benchmark_clustering(id, replay_root)
  assignments <- read.csv(file.path(root, clustering$output$path))
  replay_assignments <- read.csv(file.path(replay_root, replay$output$path))
  labels <- read.csv(label_path)
  stopifnot(identical(assignments$observation_id, seq_len(design$n)),
            identical(assignments$observation_id, labels$observation_id),
            identical(assignments$dataset_id, rep(id, design$n)))
  for (method in benchmark_methods) {
    column <- paste0(method, "_cluster")
    first <- assignments[[column]]
    second <- replay_assignments[[column]]
    stopifnot(identical(replay$methods[[method]]$status, "success"),
              benchmark_valid_partition(first, design$n, design$K),
              benchmark_valid_partition(second, design$n, design$K),
              identical(match(first, unique(first)), match(second, unique(second))),
              identical(metrics$ari[metrics$method == method],
                        calculate_ari(labels$true_cluster, first)))
  }
  cat(id, "end-to-end smoke: PASSED\n")
}

failures <- character()
for (i in seq_along(cases)) {
  tryCatch(check_case(cases[i], expected[i, ]), error = function(error) {
    failures <<- c(failures, paste(cases[i], conditionMessage(error), sep = ": "))
    cat(tail(failures, 1L), "\n", file = stderr())
  })
}
if (length(failures)) stop(paste(failures, collapse = "\n"), call. = FALSE)
cat("All end-to-end smoke tests passed.\n")
