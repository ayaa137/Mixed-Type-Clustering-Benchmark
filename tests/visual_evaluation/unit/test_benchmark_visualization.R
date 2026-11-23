# Run from the repository root: Rscript tests/visual_evaluation/unit/test_benchmark_visualization.R
source("R/benchmark_visualization.R")

expect_error <- function(expr, pattern) {
  error <- tryCatch(force(expr), error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

local({
  set.seed(901L)
  cases <- data.frame(composition = c("C", "O", "E"), p = c(3L, 9L, 9L),
                      n = c(100L, 100L, 1000L), K = c(3L, 8L, 8L),
                      scenario = c(2L, 66L, 94L))
  methods <- c("huang", "gower_kproto", "gower_pam")
  for (i in seq_len(nrow(cases))) {
    case <- cases[i, ]
    ids <- rev(seq_len(case$n))
    features <- data.frame(numeric_1 = rnorm(case$n))
    nominal <- switch(case$composition, C = case$p - 1L, O = 0L, E = (case$p - 1L) / 2L)
    ordinal <- case$p - 1L - nominal
    for (j in seq_len(nominal)) {
      features[[paste0("categorical_", j)]] <- factor(sample(rep(1:4, length.out = case$n)))
    }
    for (j in seq_len(ordinal)) {
      features[[paste0("ordinal_", j)]] <- ordered(sample(rep(1:8, length.out = case$n)))
    }
    dataset <- list(features = features, observation_id = ids, K = case$K,
                    dataset_id = sprintf("bench_s%03d_r01", case$scenario),
                    feature_sha256 = strrep("a", 64))
    before <- serialize(dataset, NULL)
    caller_seed <- .Random.seed
    caller_kind <- RNGkind()
    fit <- fit_benchmark_embeddings(dataset)
    stopifnot(identical(serialize(dataset, NULL), before), identical(.Random.seed, caller_seed),
              identical(RNGkind(), caller_kind),
              identical(fit$metadata$gower$weights, rep(1, case$p)),
              identical(fit$metadata$ordinal_levels, lapply(features[vapply(features, is.ordered,
                                                                             logical(1))], levels)))
    for (name in c("famd", "umap")) {
      coords <- fit[[name]]$coordinates
      stopifnot(identical(coords$observation_id, ids), ncol(coords) == 3L,
                all(is.finite(as.matrix(coords[-1]))))
    }
    if (i == 1L) {
      stopifnot(identical(fit, fit_benchmark_embeddings(dataset)))
    }
    if (i == 2L) {
      # Independent reference fits verify the distinct treatments of the ordinal columns.
      reference <- features
      rownames(reference) <- as.character(ids)
      distances <- cluster::daisy(reference, metric = "gower", stand = FALSE,
                                  weights = rep(1, case$p))
      settings <- fit$metadata$umap
      do.call(RNGkind, as.list(fit$metadata$rng_kind))
      set.seed(settings$seed)
      expected_umap <- do.call(uwot::umap, c(list(X = distances), settings))
      stopifnot(identical(as.numeric(expected_umap),
                          as.numeric(as.matrix(fit$umap$coordinates[-1]))))
      for (name in names(reference)[-1]) {
        reference[[name]] <- factor(reference[[name]], levels = levels(reference[[name]]),
                                    ordered = FALSE)
      }
      set.seed(fit$metadata$famd$seed)
      expected_famd <- FactoMineR::FAMD(reference, ncp = 2, graph = FALSE)
      stopifnot(identical(unname(expected_famd$ind$coord),
                          unname(as.matrix(fit$famd$coordinates[-1]))))
    }
    labels <- rep(seq_len(case$K), length.out = case$n)
    truth <- data.frame(observation_id = ids, true_cluster = labels)
    assignments <- do.call(rbind, lapply(methods, function(method) {
      data.frame(dataset_id = dataset$dataset_id, method = method, observation_id = ids,
                 predicted_cluster = if (method == "gower_kproto") NA_integer_ else rev(labels))
    }))
    metrics <- data.frame(dataset_id = dataset$dataset_id, method = methods,
                          clustering_status = c("success", "failure", "success"),
                          evaluation_status = c("success", "clustering_failure", "evaluation_failure"),
                          errors = c("", "Synthetic fitting failure", "Synthetic ARI failure"))
    bundle <- list(assignments = assignments, metrics = metrics,
                   metadata = list(dataset_id = dataset$dataset_id,
                                   scenario = list(n_clusters = case$K),
                                   inputs = list(features = list(sha256 = dataset$feature_sha256))))
    plots <- plot_benchmark_partitions(fit, truth, bundle)
    shuffled <- bundle
    shuffled$assignments <- assignments[sample(nrow(assignments)), ]
    shuffled$metrics <- metrics[3:1, ]
    reordered <- plot_benchmark_partitions(fit, truth[rev(seq_len(case$n)), ], shuffled)
    stopifnot(identical(plots$unavailable$gower_kproto$errors, "Synthetic fitting failure"))
    for (name in c("famd", "umap")) {
      panels <- plots[[name]]
      stopifnot(identical(names(panels), c("true", "huang", "gower_pam")))
      for (panel in names(panels)) {
        plot <- panels[[panel]]
        stopifnot(identical(plot$data[1:3], fit[[name]]$coordinates),
                  identical(plot$data, reordered[[name]][[panel]]$data),
                  identical(plot$coordinates$limits, panels$true$coordinates$limits),
                  plot$coordinates$ratio == 1)
      }
      stopifnot(identical(as.integer(panels$true$data$cluster), labels),
                identical(as.integer(panels$huang$data$cluster), rev(labels)))
    }
  }

  invalid <- dataset
  invalid$observation_id[1] <- invalid$observation_id[2]
  expect_error(fit_benchmark_embeddings(invalid), "observation IDs")
  invalid <- dataset
  invalid$features[[1]][1] <- Inf
  expect_error(fit_benchmark_embeddings(invalid), "finite")
  invalid <- dataset
  invalid$feature_sha256 <- "bad"
  expect_error(fit_benchmark_embeddings(invalid), "feature hash")
  invalid <- bundle
  invalid$metadata$inputs$features$sha256 <- strrep("b", 64)
  expect_error(plot_benchmark_partitions(fit, truth, invalid), "feature hash")
  invalid <- bundle
  invalid$metadata$dataset_id <- "bench_s002_r01"
  expect_error(plot_benchmark_partitions(fit, truth, invalid), "dataset")
  for (bad_id in c(0L, ids[2L])) {
    invalid <- truth
    invalid$observation_id[1] <- bad_id
    expect_error(plot_benchmark_partitions(fit, invalid, bundle), "exact observation ID")
  }
  invalid <- bundle
  invalid$assignments <- assignments[-1, ]
  expect_error(plot_benchmark_partitions(fit, truth, invalid), "exact observation ID")
})

local({
  ids <- c(10L, 20L, 30L, 40L)
  # The constant factors contribute zero dissimilarity. The quantitative column
  # gives Gower nearest IDs (20, 10, 20, 30), with an exact tie for ID 20.
  features <- data.frame(numeric_1 = c(0, 1, 2, 4),
                         categorical_1 = factor(rep(1, 4), levels = 1:4),
                         ordinal_1 = ordered(rep(1, 4), levels = 1:8))
  coords <- data.frame(observation_id = ids, dim_1 = features$numeric_1, dim_2 = 0)
  perfect <- benchmark_knn_preservation(features, ids, coords, k = 1)
  stopifnot(identical(perfect$per_observation$preservation, rep(1, 4)),
            identical(unname(perfect$summary), rep(1, 4)))

  altered <- transform(coords, dim_1 = c(0, 1, 4, 2))
  score <- benchmark_knn_preservation(features, ids, altered, k = 1L)
  stopifnot(identical(score$per_observation$preservation, c(1, 1, 0, 0)),
            identical(unname(score$summary), c(0.5, 0.5, 0, 0)))
  ordered <- benchmark_knn_preservation(features, ids, altered, k = 2L)
  stopifnot(identical(ordered$neighbors$gower[["20"]], c(10L, 30L)),
            identical(ordered$neighbors$embedding[["20"]], c(10L, 40L)),
            identical(ordered, benchmark_knn_preservation(features[4:1, ], ids[4:1],
                                                           altered[c(2, 4, 1, 3), ], k = 2L)))
  for (neighbors in ordered$neighbors) {
    stopifnot(identical(names(neighbors), as.character(ids)))
    for (i in seq_along(ids)) {
      stopifnot(length(neighbors[[i]]) == 2L, !anyDuplicated(neighbors[[i]]),
                all(neighbors[[i]] %in% ids), !ids[i] %in% neighbors[[i]])
    }
  }
  from_lists <- mapply(function(a, b) length(intersect(a, b)) / 2,
                      ordered$neighbors$gower, ordered$neighbors$embedding, USE.NAMES = FALSE)
  stopifnot(identical(from_lists, ordered$per_observation$preservation),
            identical(ordered$per_observation$preservation, rep(0.5, 4)))
  # With all embedded points coincident, the nearest ID is the smallest other ID.
  tied <- transform(coords, dim_1 = 0)
  result <- benchmark_knn_preservation(features, ids, tied, k = 1L)
  stopifnot(identical(result$per_observation$preservation, c(1, 1, 0, 0)),
            identical(result, benchmark_knn_preservation(features[4:1, ], ids[4:1],
                                                          tied[c(2, 4, 1, 3), ], k = 1L)),
            identical(score, benchmark_knn_preservation(features[4:1, ], ids[4:1],
                                                         altered[c(2, 4, 1, 3), ], k = 1L)),
            all(benchmark_knn_preservation(features, ids, tied, k = 3L)$summary == 1))
  colored <- transform(altered, true_cluster = c(1, 2, 1, 2), predicted_cluster = 2,
                       cluster = "red", ari = 0.5)
  stopifnot(identical(score, benchmark_knn_preservation(features, ids, colored, k = 1L)))
  for (bad_k in list(0, 4, 1.5, NA, Inf, c(1, 2), "1")) {
    expect_error(benchmark_knn_preservation(features, ids, coords, k = bad_k), "1 <= k")
  }
  expect_error(benchmark_knn_preservation(features, c(10, 10, 30, 40), coords, k = 1),
               "observation IDs")
  expect_error(benchmark_knn_preservation(features, ids, coords[-1, ], k = 1), "observation IDs")
  expect_error(benchmark_knn_preservation(features, ids, transform(coords, dim_2 = Inf), k = 1),
               "finite numeric")
  expect_error(benchmark_knn_preservation(transform(features, true_cluster = 1), ids, coords, k = 1),
               "feature-only")
})

local({
  ids <- c(10L, 20L, 30L, 40L)
  dataset <- list(dataset_id = "bench_s001_r01", feature_sha256 = strrep("a", 64),
                  observation_id = ids, features = data.frame(numeric_1 = c(0, 1, 4, 10)))
  famd <- data.frame(observation_id = ids, dim_1 = c(0, 1, 4, 10), dim_2 = 0)
  umap <- transform(famd, dim_1 = c(0, 4, 1, 10))
  saved <- list(dataset_id = dataset$dataset_id, observation_id = ids,
                provenance = list(feature_sha256 = dataset$feature_sha256),
                coordinates = list(famd = famd, umap = umap))
  result <- benchmark_pairwise_distance_ranks(dataset, saved)
  original <- c(1, 4, 10, 3, 9, 6)
  altered <- c(4, 1, 10, 3, 6, 9)
  original_ranks <- c(1, 3, 6, 2, 5, 4)
  altered_ranks <- c(3, 1, 6, 2, 4, 5)
  stopifnot(identical(result$id_1, c(10L, 10L, 10L, 20L, 20L, 30L)),
            identical(result$id_2, c(20L, 30L, 40L, 30L, 40L, 40L)),
            isTRUE(all.equal(result$gower_distance, original / 10)),
            identical(result$famd_distance, original), identical(result$umap_distance, altered),
            identical(result$gower_rank, original_ranks), identical(result$famd_rank, original_ranks),
            identical(result$umap_rank, altered_ranks),
            identical(result$umap_percentile, c(40, 0, 100, 20, 60, 80)))
  tied <- saved
  tied$coordinates$umap$dim_1 <- c(0, 1, 2, 4)
  stopifnot(identical(benchmark_pairwise_distance_ranks(dataset, tied)$umap_rank,
                      c(1.5, 3.5, 6, 1.5, 5, 3.5)))
  shuffled <- dataset
  shuffled$features <- dataset$features[4:1, , drop = FALSE]
  shuffled$observation_id <- ids[4:1]
  reordered <- saved
  reordered$observation_id <- ids[c(2, 4, 3, 1)]
  reordered$coordinates <- list(famd = famd[c(2, 1, 4, 3), ], umap = umap[c(3, 2, 4, 1), ])
  stopifnot(identical(benchmark_pairwise_distance_ranks(shuffled, reordered), result))
  scaled <- saved
  scaled$coordinates$umap <- transform(umap, dim_1 = dim_1 * 8, dim_2 = dim_2 * 8)
  changed <- benchmark_pairwise_distance_ranks(dataset, scaled)
  stopifnot(identical(changed$umap_distance, result$umap_distance * 8),
            identical(changed[names(changed) != "umap_distance"], result[names(result) != "umap_distance"]))
  colored <- saved
  colored$color_labels <- data.frame(observation_id = ids, true = 2L, huang = 1L)
  colored$coordinates$famd <- transform(famd, true_cluster = 3L, predicted_cluster = 1L)
  stopifnot(identical(benchmark_pairwise_distance_ranks(dataset, colored), result))
  invalid <- saved
  invalid$coordinates$famd$observation_id[1] <- ids[2]
  expect_error(benchmark_pairwise_distance_ranks(dataset, invalid), "observation IDs")
  invalid <- saved
  invalid$coordinates$umap$dim_2[1] <- Inf
  expect_error(benchmark_pairwise_distance_ranks(dataset, invalid), "finite numeric")
  invalid <- saved
  invalid$provenance$feature_sha256 <- strrep("b", 64)
  expect_error(benchmark_pairwise_distance_ranks(dataset, invalid), "provenance")
})

cat("Benchmark visualization checks PASSED\n")
