# Run from the repository root after building the full run plan.
source("R/benchmark_generation.R")
source("R/benchmark_clustering.R")

plan <- read.csv("config/benchmark_run_plan.csv")
cases <- data.frame(
  scenario_id = c("bench_s002", "bench_s087", "bench_s056", "bench_s041", "bench_s083", "bench_s024"),
  K = c(3L, 8L, 8L, 3L, 8L, 3L), n = c(100L, 1000L, 100L, 1000L, 1000L, 100L),
  p = c(3L, 9L, 3L, 9L, 3L, 9L), composition = c("C", "C", "O", "O", "E", "E"),
  BarOmega = c(0.01, 0.1, 0.1, 0.01, 0.1, 0.1), PiLow = c(1, 0.05, 1, 0.05, 0.05, 1),
  nominal = c(2L, 8L, 0L, 0L, 1L, 4L), ordinal = c(0L, 0L, 2L, 8L, 1L, 4L)
)
root <- tempfile("benchmark_generation_smoke_")
stopifnot(!anyDuplicated(plan$dataset_id), !anyDuplicated(plan$generation_seed))

check_case <- function(case) {
  run <- plan[plan$scenario_id == case$scenario_id & plan$repetition == 1L, ]
  next_run <- plan[plan$scenario_id == case$scenario_id & plan$repetition == 2L, ]
  design <- c("scenario_id", "K", "n", "p", "composition", "BarOmega", "PiLow")
  stopifnot(nrow(run) == 1L, nrow(next_run) == 1L,
            identical(as.list(run[design]), as.list(case[design])))
  scenario <- read_benchmark_plan_scenario(case$scenario_id)
  dataset <- generate_benchmark(scenario, run$repetition)
  set.seed(9L)
  stopifnot(identical(dataset, generate_benchmark(scenario, run$repetition)))
  features <- dataset$features
  labels <- dataset$labels
  metadata <- dataset$metadata
  generation <- metadata$generation
  mix <- generation$parameters$MixSim
  pi <- generation$mixing_proportions
  nominal <- if (case$nominal) paste0("categorical_", seq_len(case$nominal)) else character()
  ordinal <- if (case$ordinal) paste0("ordinal_", seq_len(case$ordinal)) else character()
  ids <- seq_len(case$n)
  stopifnot(
    identical(metadata$dataset_id, run$dataset_id), identical(metadata$seed, run$generation_seed),
    identical(metadata$composition, case$composition),
    identical(dim(features), c(case$n, case$p)), !anyNA(features), !anyNA(labels),
    identical(names(features), c("numeric_1", nominal, ordinal)),
    identical(names(features)[vapply(features, is.numeric, logical(1))], "numeric_1"),
    identical(labels$observation_id, ids),
    identical(sort(unique(labels$true_cluster)), seq_len(case$K)),
    identical(as.integer(unlist(generation$cluster_counts)), tabulate(labels$true_cluster, case$K)),
    identical(metadata$transformation$labels_used, FALSE),
    identical(mix$K, case$K), identical(mix$p, case$p),
    identical(generation$parameters$simdataset$n, case$n),
    identical(mix$BarOmega, case$BarOmega), identical(generation$requested_BarOmega, case$BarOmega),
    abs(generation$achieved_BarOmega - case$BarOmega) <= 1e-6,
    identical(generation$overlap_tolerance, 1e-6),
    identical(mix$PiLow, case$PiLow), identical(generation$PiLow, case$PiLow),
    length(pi) == case$K, all(is.finite(pi) & pi > 0), abs(sum(pi) - 1) < 1e-12
  )
  if (case$PiLow == 1) {
    stopifnot(all(abs(pi - 1 / case$K) < 1e-12))
  } else {
    stopifnot(min(pi) >= case$PiLow - 1e-12, diff(range(pi)) > 1e-12)
  }

  # Replay the native draws and independently check the row alignment and bins.
  do.call(RNGkind, unname(metadata$rng))
  set.seed(run$generation_seed)
  model <- do.call(MixSim::MixSim, mix)
  stopifnot(identical(pi, model$Pi), identical(generation$achieved_BarOmega, model$BarOmega))
  simulated <- do.call(MixSim::simdataset,
                       c(generation$parameters$simdataset, model[c("Pi", "Mu", "S")]))
  order <- sample.int(case$n)
  stopifnot(identical(labels$true_cluster, as.integer(simulated$id[order])),
            identical(features$numeric_1, simulated$X[order, 1L]))
  for (column in c(nominal, ordinal)) {
    schema <- metadata$transformation$features[[column]]
    is_ordinal <- column %in% ordinal
    count <- if (is_ordinal) 8L else 4L
    levels <- paste0(if (is_ordinal) "ord_" else "cat_", seq_len(count))
    source_column <- match(column, names(features))
    values <- simulated$X[order, source_column]
    boundaries <- c(-Inf, quantile(values, seq_len(count - 1L) / count, type = 7, names = FALSE), Inf)
    expected <- cut(values, boundaries, labels = levels, right = TRUE, ordered_result = is_ordinal)
    stopifnot(identical(features[[column]], expected),
              identical(schema$source_column, source_column),
              identical(schema$boundaries, boundaries), identical(schema$ordered, is_ordinal),
              diff(range(table(features[[column]]))) <= 1L)
  }

  manifest <- write_benchmark_artifacts(dataset, root, overwrite = FALSE)
  loaded <- load_benchmark_clustering_data(run$dataset_id, root)
  inputs <- verify_benchmark_inputs(run$dataset_id, c("features", "metadata", "labels"), root)
  stopifnot(isTRUE(all.equal(loaded$features, features, tolerance = 1e-14)),
            identical(loaded$observation_id, ids),
            identical(read.csv(file.path(root, inputs$labels$path)), labels))
  alternative <- generate_benchmark(scenario, next_run$repetition)
  next_manifest <- write_benchmark_artifacts(alternative, root, overwrite = FALSE)
  stopifnot(identical(alternative$metadata$seed, next_run$generation_seed),
            manifest$sha256[manifest$file_role == "features"] !=
              next_manifest$sha256[next_manifest$file_role == "features"])
  cat(sprintf("%s %s p=%d K=%d n=%d PiLow=%.2f target=%.2f achieved=%.12f Pi=[%s]: PASSED\n",
              run$dataset_id, case$composition, case$p, case$K, case$n, case$PiLow, case$BarOmega,
              generation$achieved_BarOmega, paste(format(pi, digits = 7, trim = TRUE), collapse = ", ")))
}

for (i in seq_len(nrow(cases))) check_case(cases[i, ])
cat("Full-factorial generation smoke tests: PASSED\n")
