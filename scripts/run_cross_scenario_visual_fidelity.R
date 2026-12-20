# From the repository root: Rscript scripts/run_cross_scenario_visual_fidelity.R <run_id> [--eight]
source("R/benchmark_manifest.R")
source("R/benchmark_visualization.R")
source("R/visual_fidelity_publication.R")

visual_fidelity_sources <- function(repo = ".", temp = Sys.getenv("TEMP"), include_stress = FALSE) {
  co <- file.path(temp, "balanced-C-O-8c0189ef99ce4969a8c6fb3d8d23ea1d")
  first <- data.frame(
    dataset_id = c("bench_s014_r01", "bench_s018_r01", "bench_s022_r01", "bench_s021_r01"),
    root = c(file.path(co, "bench_s014_r01-run-1"), file.path(co, "bench_s018_r01-run-1"),
             file.path(temp, "benchmark-s022-balanced-43b6e989c0694ec794dac41b187c0f69", "run-1"),
             repo),
    # Pinned after comparing each source with its independently retained repeat
    # and validating the feature SHA-256 declared by both manifests.
    manifest_sha256 = c("2cb160e550b0f82bf61a11f13ec4043ac36fb53a2faabacc043a2c46850cd9f3",
                        "cf670cdbae091b743680b89a3a61184f23dfd782bb202ed63275fa078469108a",
                        "bb0d6a8bef7a1af700f9f001310bbbeeff1cfb8199297a8b1d81d575e8a8a19f",
                        "9d2b3d199e6f3cf48d3fdf036236c45fa2973a2e44f7e328b765b0474508c0ea"),
    feature_sha256 = c("61490493fe6407f2e33d3f1e7145063b2120321b6cbd8a37fc0e99d4abfe098a",
                       "48cd3f881b015b32148a9ba8643e76637c2da8f82898c1af4d0141c24d694c22",
                       "489a277be6c46ef0280415f4f47a03e53768631508f65f5bd4b37f918d29d18f",
                       "620acb181cb3526f1910e02d953df1a499d0ef8e536d3740eed2ed40e23a1762")
  )
  if (!include_stress) return(first)
  ids <- c("bench_s062_r01", "bench_s075_r01", "bench_s076_r01", "bench_s079_r01")
  stress <- file.path(temp, "benchmark-stress-41ff3c9f536042fba6aeb97da49edbb6")
  # Each input matched its manifest and the independently retained run-2 copy.
  rbind(first, data.frame(
    dataset_id = ids, root = file.path(stress, paste0(ids, "-run-1")),
    manifest_sha256 = c("9fd42e0472edfcaf773b9159d138648975c730bf8d9bdb5ab042478a9541afcc",
                        "60bd0337b62b01bd0c8cf06d76ad5de20c8beea4e1927140e4bec80464cc282a",
                        "2e97743b651aa2c6742bdf4d3e8277c9495781c5037e800082825778f4aa8c31",
                        "2f289f9aef6e99d4f53d40ec70ef5dbb422f8775513d7cef453bb307441de643"),
    feature_sha256 = c("a149d46439dc7627ac3dd85a493680cb537b38a55e5296191a9c0d246492d115",
                       "8f5609e0122353a84f4d82a3a3f184db096e92e36031c2a7a77dbd798708cf2c",
                       "cd4faaf83f04e41bf34216bfb08ea7a9cf58180e28efd4383e2a8c9e2bd56b04",
                       "b25272bf0bb8569dac52b4e6b9fb430b284ca579bd267cc90148d4380cc25977")
  ))
}

visual_fidelity_hash <- function(path) unname(tools::sha256sum(path))

load_visual_fidelity_case <- function(id, sources = visual_fidelity_sources()) {
  pinned <- visual_fidelity_sources(include_stress = TRUE)
  if (!is.character(id) || length(id) != 1L || is.na(id) ||
      !id %in% pinned$dataset_id) {
    stop("Dataset ID is outside the visual-fidelity allowlist.", call. = FALSE)
  }
  source <- sources[sources$dataset_id == id, , drop = FALSE]
  if (nrow(source) != 1L || !dir.exists(source$root)) {
    stop(id, ": missing or ambiguous source root.", call. = FALSE)
  }
  root <- normalizePath(source$root, winslash = "/", mustWork = TRUE)
  directory <- paste0("data/simulated/", id)
  paths <- paste0(directory, c("/manifest.yml", "/features.csv"))
  expected <- c(source$manifest_sha256, source$feature_sha256)
  pinned <- pinned[pinned$dataset_id == id, , drop = FALSE]
  if (!identical(expected, c(pinned$manifest_sha256, pinned$feature_sha256))) {
    stop(id, ": expected hashes differ from the allowlist.", call. = FALSE)
  }
  for (i in seq_along(paths)) {
    path <- benchmark_input_path(root, paths[i])
    if (!identical(visual_fidelity_hash(path), expected[i])) {
      stop(id, ": SHA-256 mismatch for ", paths[i], ".", call. = FALSE)
    }
  }
  dataset <- read_benchmark_features(paths[1], root)
  stopifnot(identical(dataset$dataset_id, id), identical(dataset$feature_sha256, expected[2]),
            identical(dataset$observation_id, seq_len(nrow(dataset$features))))
  list(dataset = dataset, source = list(root = root, manifest = paths[1], features = paths[2],
                                       manifest_sha256 = expected[1], feature_sha256 = expected[2],
                                       registry_sha256 = visual_fidelity_hash(file.path(root, "config/scenario_registry.csv"))))
}

load_visual_fidelity_baseline <- function(dataset) {
  path <- "apps/visual_clustering_truth_lab/data/bench_s021_r01.rds"
  hash <- visual_fidelity_hash(path)
  if (!identical(hash, "8796c968cd9c2c0c08978c5f0b984f0d9cad12902b9cbff5b762dd08a09a708b")) {
    stop("Saved s021 embedding artifact is missing or has a mismatched SHA-256.", call. = FALSE)
  }
  saved <- readRDS(path)
  manifest <- "results/figures/bench_s021_r01/visualization/visualization_manifest.yml"
  stopifnot(identical(visual_fidelity_hash(manifest), saved$provenance$visualization_manifest$sha256),
            identical(saved$dataset_id, dataset$dataset_id),
            identical(saved$provenance$feature_sha256, dataset$feature_sha256),
            identical(saved$observation_id, dataset$observation_id))
  # Carry only coordinate and geometric evidence downstream.
  saved[c("dataset_id", "observation_id", "provenance", "coordinates",
          "famd_inertia_percent", "settings", "scores", "neighbors")]
}

summarize_visual_fidelity <- function(dataset, saved) {
  pairs <- benchmark_pairwise_distance_ranks(dataset, saved)
  n <- nrow(dataset$features)
  stopifnot(nrow(pairs) == choose(n, 2), all(pairs$id_1 < pairs$id_2),
            !anyDuplicated(pairs[c("id_1", "id_2")]))
  scenario <- dataset$metadata$scenario
  rows <- lapply(c("famd", "umap"), function(method) {
    xy <- saved$coordinates[[method]]
    stopifnot(identical(xy$observation_id, dataset$observation_id))
    knn <- benchmark_knn_preservation(dataset$features, dataset$observation_id, xy, k = 15L)
    if (!is.null(saved$scores)) {
      stopifnot(identical(knn$summary, saved$scores$summary[method, ]),
                identical(knn$per_observation, saved$scores$per_observation[[method]]),
                identical(knn$neighbors$gower, saved$neighbors$gower),
                identical(knn$neighbors$embedding, saved$neighbors[[method]]))
    }
    shift <- pairs[[paste0(method, "_percentile")]] - pairs$gower_percentile
    extreme <- which.max(abs(shift)) # Pairs are sorted by ascending ID.
    rho <- stats::cor(pairs$gower_rank, pairs[[paste0(method, "_rank")]])
    stopifnot(is.finite(rho), all(is.finite(shift)))
    inertia <- if (method == "famd") saved$famd_inertia_percent else c(NA_real_, NA_real_)
    data.frame(dataset_id = dataset$dataset_id, method = method, n = n,
               p = ncol(dataset$features), K = dataset$K,
               composition = scenario$variable_composition, BarOmega = scenario$cluster_overlap,
               PiLow = scenario$cluster_balance, k = 15L, pair_count = nrow(pairs),
               mean_preservation = knn$summary[["mean"]], median_preservation = knn$summary[["median"]],
               minimum_preservation = knn$summary[["minimum"]], p10_preservation = knn$summary[["p10"]],
               spearman = rho, max_abs_shift_pp = abs(shift[extreme]), signed_shift_pp = shift[extreme],
               pair_id_1 = pairs$id_1[extreme], pair_id_2 = pairs$id_2[extreme],
               inertia_dim_1_percent = inertia[1], inertia_dim_2_percent = inertia[2])
  })
  list(summary = do.call(rbind, rows), pair_table_bytes = as.numeric(utils::object.size(pairs)))
}

visual_fidelity_output_path <- function(run_id) {
  if (!is.character(run_id) || length(run_id) != 1L || is.na(run_id) ||
      !grepl("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$", run_id) ||
      grepl("^(CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9])$", toupper(run_id))) {
    stop("Invalid visual-fidelity run ID.", call. = FALSE)
  }
  path <- file.path("results", "visual_evaluation", "cross_scenario", run_id)
  root <- normalizePath(".", winslash = "/", mustWork = TRUE)
  for (parent in c("results", "results/visual_evaluation", dirname(path))) {
    if (file.exists(parent) && (!dir.exists(parent) ||
        !identical(normalizePath(parent, winslash = "/", mustWork = TRUE), file.path(root, parent)))) {
      stop("Unsafe visual-fidelity output directory: ", parent, call. = FALSE)
    }
  }
  if (file.exists(path)) stop("Visual-fidelity result directory already exists.", call. = FALSE)
  path
}

read_four_case_visual_fidelity <- function(cases, baseline) {
  directory <- "results/visual_evaluation/cross_scenario/four-case-r01"
  manifest <- file.path(directory, "run_metadata.yml")
  hash <- visual_fidelity_hash(manifest)
  if (!identical(hash, "3e104a8ad9152101559e32b976f0658e81ebb17e6ffb7fde1d8b4dcb67a54161")) {
    stop("Preserved four-case run metadata is missing or has a mismatched SHA-256.", call. = FALSE)
  }
  m <- yaml::read_yaml(manifest, eval.expr = FALSE)
  ids <- visual_fidelity_sources()$dataset_id
  files <- c(paste0(ids, ".rds"), "comparison.csv")
  stopifnot(identical(m$status, "complete"), identical(m$run_id, "four-case-r01"),
            identical(names(m$cases), ids), identical(names(m$outputs), files),
            identical(unname(unlist(m$outputs)), visual_fidelity_hash(file.path(directory, files))),
            identical(m$baseline_rds_sha256, visual_fidelity_hash("apps/visual_clustering_truth_lab/data/bench_s021_r01.rds")))
  combined <- utils::read.csv(file.path(directory, "comparison.csv"))
  results <- lapply(ids, function(id) {
    input <- cases[[id]]
    x <- readRDS(file.path(directory, paste0(id, ".rds")))
    metadata <- m$cases[[id]]
    stopifnot(identical(metadata$status, "success"),
              identical(metadata$source$manifest_sha256, input$source$manifest_sha256),
              identical(metadata$source$feature_sha256, input$source$feature_sha256),
              identical(metadata$source$registry_sha256, input$source$registry_sha256),
              identical(metadata$scenario, input$dataset$metadata$scenario),
              identical(unlist(metadata$settings$packages), baseline$settings$embeddings$packages),
              identical(metadata$settings$R, baseline$settings$embeddings$R))
    for (field in c("famd", "umap", "gower", "rng_kind")) {
      stopifnot(isTRUE(all.equal(metadata$settings[[field]], baseline$settings$embeddings[[field]],
                                tolerance = 0)))
    }
    if (id == "bench_s021_r01") stopifnot(identical(x$coordinates, baseline$coordinates))
    saved <- list(dataset_id = id, observation_id = input$dataset$observation_id,
                  provenance = list(feature_sha256 = input$source$feature_sha256),
                  coordinates = x$coordinates,
                  famd_inertia_percent = unlist(x$summary[1, c("inertia_dim_1_percent",
                                                               "inertia_dim_2_percent")], use.names = FALSE))
    verified <- summarize_visual_fidelity(input$dataset, saved)$summary
    stopifnot(identical(verified, x$summary),
              isTRUE(all.equal(verified, combined[combined$dataset_id == id, ],
                               check.attributes = FALSE, tolerance = 1e-14)))
    metadata$original_elapsed_seconds <- metadata$elapsed_seconds
    metadata$elapsed_seconds <- NULL
    metadata$embedding_source <- "verified coordinates from four-case-r01"
    metadata$source <- input$source
    x$metadata <- metadata
    x
  })
  stats::setNames(results, ids)
}

run_cross_scenario_visual_fidelity <- function(run_id,
                                              sources = visual_fidelity_sources(include_stress = reuse_four),
                                              reuse_four = FALSE) {
  output <- visual_fidelity_output_path(run_id)
  ids <- visual_fidelity_sources(include_stress = reuse_four)$dataset_id
  if (!identical(sources$dataset_id, ids)) {
    stop(if (reuse_four) "Expected the ordered eight-case allowlist." else "Expected the ordered four-case allowlist.",
         call. = FALSE)
  }
  packages <- c(FactoMineR = "2.18", cluster = "2.1.8.3", uwot = "0.2.5", ggplot2 = "4.0.4", yaml = "2.3.12")
  actual <- vapply(names(packages), function(p) as.character(utils::packageVersion(p)), "")
  stopifnot(getRversion() == "4.6.2", identical(actual, packages))
  cases <- stats::setNames(lapply(ids, load_visual_fidelity_case, sources = sources), ids)
  baseline_id <- "bench_s021_r01"
  baseline <- load_visual_fidelity_baseline(cases[[baseline_id]]$dataset)
  summarize_case <- function(input, saved, elapsed_start, origin, warnings) {
    result <- summarize_visual_fidelity(input$dataset, saved)
    list(summary = result$summary, coordinates = saved$coordinates,
         metadata = list(status = "success", embedding_source = origin, warnings = warnings,
                         elapsed_seconds = unname(proc.time()[["elapsed"]] - elapsed_start),
                         pair_table_bytes = result$pair_table_bytes, source = input$source,
                         generation_seed = 20260000L + input$dataset$scenario_number * 100L +
                           input$dataset$repetition,
                         scenario = input$dataset$metadata$scenario,
                         settings = saved$settings$embeddings))
  }
  baseline_result <- summarize_case(cases[[baseline_id]], baseline, proc.time()[["elapsed"]],
                                    "saved coordinates", character())
  stopifnot(isTRUE(all.equal(baseline_result$summary$spearman,
                            c(0.6792062287445072, 0.7058748126429507), tolerance = 1e-14)))
  results <- stats::setNames(vector("list", length(ids)), ids)
  if (reuse_four) {
    preserved <- read_four_case_visual_fidelity(cases, baseline)
    results[names(preserved)] <- preserved
    stopifnot(identical(results[[baseline_id]]$summary, baseline_result$summary))
  } else {
    results[[baseline_id]] <- baseline_result
  }
  for (id in ids[vapply(results, is.null, logical(1))]) {
    start <- proc.time()[["elapsed"]]
    input <- cases[[id]]
    warnings <- character()
    fit <- withCallingHandlers(fit_benchmark_embeddings(input$dataset), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w))
    })
    for (setting in c("famd", "umap", "rng_kind")) {
      stopifnot(identical(fit$metadata[[setting]], baseline$settings$embeddings[[setting]]))
    }
    saved <- list(dataset_id = fit$dataset_id, observation_id = input$dataset$observation_id,
                  provenance = list(feature_sha256 = fit$feature_sha256),
                  coordinates = lapply(fit[c("famd", "umap")], function(x) x$coordinates),
                  famd_inertia_percent = unname(fit$famd$eigenvalues[1:2, 2]),
                  settings = list(embeddings = fit$metadata))
    results[[id]] <- summarize_case(input, saved, start, "fresh label-free fit", warnings)
  }

  combined <- do.call(rbind, unname(lapply(results, function(x) x$summary)))
  versions <- function(x) {
    metadata <- x$metadata
    metadata$settings$packages <- as.list(metadata$settings$packages)
    metadata$summary <- as.list(x$summary)
    metadata
  }
  metadata <- list(schema_version = "2.0", contract = "cross_scenario_visual_fidelity",
                   status = "complete", run_id = run_id, extended = reuse_four,
                   cases = lapply(results, versions),
                   environment = list(R = as.character(getRversion()), platform = R.version$platform,
                                      packages = as.list(actual)),
                   baseline_rds_sha256 = visual_fidelity_hash("apps/visual_clustering_truth_lab/data/bench_s021_r01.rds"),
                   code_sha256 = as.list(stats::setNames(
                     visual_fidelity_hash(c("scripts/run_cross_scenario_visual_fidelity.R",
                                            "R/benchmark_manifest.R", "R/benchmark_visualization.R",
                                            "R/visual_fidelity_publication.R")),
                     c("runner", "manifest_reader", "visualization", "publication"))),
                   diagnostics = list(neighborhood_ties = "Ascending observation ID",
                                      pair_rank_ties = "Average ranks",
                                      extreme_ties = "First pair in ascending ID order",
                                      percentile = "100 * (rank - 1) / (pair_count - 1)"))
  if (reuse_four) {
    metadata$reused_run <- list(id = "four-case-r01", metadata_sha256 = visual_fidelity_hash(
      "results/visual_evaluation/cross_scenario/four-case-r01/run_metadata.yml"))
  }
  publish_visual_fidelity_run(output, run_id, ids, results, combined, metadata)
  print(combined, row.names = FALSE)
  invisible(output)
}

if (sys.nframe() == 0L) {
  args <- commandArgs(trailingOnly = TRUE)
  if (!length(args) %in% 1:2 || (length(args) == 2L && args[2] != "--eight")) {
    stop("Supply one new visual-fidelity run ID and optionally --eight.")
  }
  cat("Results:", run_cross_scenario_visual_fidelity(args[1], reuse_four = length(args) == 2L), "\n")
}
