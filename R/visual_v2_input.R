# External rc1 handoff is read-only. Its reader sources plan.R relative to the handoff root.
visual_hash <- function(path) digest::digest(file = path, algo = "sha256")
visual_root <- function(root, expr) {
  old <- setwd(root)
  on.exit(setwd(old))
  force(expr)
}

visual_contract <- function(root) {
  root <- normalizePath(root, mustWork = TRUE)
  api <- new.env(parent = globalenv())
  pins <- c("reader.R" = "2ecd7ef17044e5b856d51e5e91c93d553aeaa96fd5331741a3992e87b8f093ef",
            "plan.R" = "348f17d2082efad4711529207588e95ca7dab29d1ef1d8eee078f8070be39aa0")
  plan <- visual_root(root, {
    stopifnot(identical(vapply(file.path("v2", names(pins)), visual_hash, "", USE.NAMES = FALSE),
                        unname(pins)))
    api$source <- function(file) sys.source(file, envir = api)
    sys.source("v2/reader.R", envir = api)
    api$check_plan()
  })
  stopifnot(identical(unname(vapply(plan, nrow, 0L)), c(240L,2400L,7200L,4800L,16800L,10L)))
  list(root = root, api = api, plan = plan, pins = pins,
       config = vapply(names(plan), function(x)
         visual_hash(file.path(root, "v2/config", paste0(x, ".csv"))), ""))
}

visual_fixtures <- c(bench_s021_r01 = "201d381515c35557c79444064fa1c6137cd4d359dfe1477ab345304d11dc0f30",
                     bench_s022_r01 = "ea12ded2f39c72be9ffbb6fa119418d3f3f06ab895129eeccb3084d895e3362a")

# Explicitly authorized demanding cases, outside Aya's registered ten.
visual_supplement <- c("v2_s219_r01","v2_s220_r01")

visual_marker <- function(ctx, id) file.path(ctx$root, "v2/output/releases", paste0(id, ".csv"))

visual_metadata <- function(m) {
  g <- m$generation
  stopifnot(all(c("clustMixType","cluster","mclust") %in% names(m$software)),
            all(c("MixSim","simdataset") %in% names(g$parameters)),
            length(g$method) == 1L, length(g$allocation) > 0L,
            length(m$transformation$method) == 1L, length(m$export$alignment) == 1L)
  rows <- function(x, n) {
    stopifnot(length(x) == n)
    for (r in x) stopifnot(length(r) == m$p, is.numeric(r), all(is.finite(r)))
  }
  rows(g$means, m$K)
  stopifnot(length(g$covariances) == m$K)
  for (cov in g$covariances) rows(cov, m$p)
}

visual_input <- function(ctx, id, mode) {
  api <- ctx$api
  fixture <- identical(mode, "fixture")
  stopifnot(length(id) == 1L, mode %in% c("fixture","pilot","supplement","production"))
  if (fixture) {
    stopifnot(id %in% names(visual_fixtures))
    dir <- file.path(ctx$root, "v2/handoff/fixtures-v1/data/simulated")
    manifest <- file.path(dir, paste0(id, "_manifest.csv"))
    expected <- visual_fixtures[[id]]
    marker_hash <- NA_character_
    read <- function(truth) api$read_fixture(id, truth)
  } else {
    row <- api$checked_row(id, ctx$plan)
    if (mode == "pilot") stopifnot(row$pilot)
    if (mode == "supplement") stopifnot(id %in% visual_supplement, !row$pilot)
    marker <- visual_marker(ctx, id)
    if (!file.exists(marker)) stop("Missing release marker")
    marker_hash <- visual_hash(marker)
    release <- api$read_table(marker)
    stopifnot(nrow(release) == 1L, identical(release$dataset_id,id),
              identical(release$protocol_version,api$version))
    expected <- release$manifest_sha256
    manifest <- file.path(ctx$root,"v2/output/data",id,"manifest.csv")
    read <- function(truth) api$read_release(id, ctx$plan, truth)
  }
  if (!identical(visual_hash(manifest), expected)) stop("Manifest digest mismatch")
  x <- visual_root(ctx$root, read(FALSE))
  # Independent publisher/evaluator check. Never expose labels to the fit.
  evaluated <- visual_root(ctx$root, read(TRUE))
  stopifnot(identical(x, evaluated[names(x)]), identical(x$manifest_sha256, expected),
            identical(evaluated$labels$observation_id, x$observation_id),
            identical(x$observation_id, seq_len(nrow(x$features))))
  m <- x$metadata
  if (fixture) {
    # Use corresponding design cells for testing RNG mechanics only.
    d <- ctx$plan$datasets
    key <- d$dataset_id[d$K == m$K & d$n == m$n & d$p == m$p &
      d$composition == m$composition & d$PiLow == m$generation$PiLow &
      d$BarOmega == m$generation$requested_BarOmega & d$repetition == 1L]
    stopifnot(length(key) == 1L)
  } else {
    visual_metadata(m)
    stopifnot(identical(visual_hash(marker),marker_hash))
    key <- id
  }
  jobs <- subset(ctx$plan$embeddings, dataset_id == key)
  stopifnot(identical(jobs$method, c("famd","umap")))
  states <- setNames(lapply(jobs$rng_stage, function(stage)
    api$state_for(ctx$plan,key,stage)), jobs$method)
  list(fit = x[c("dataset_id","features","observation_id","feature_sha256","K")],
       scenario = list(variable_composition=m$composition,cluster_overlap=m$generation$requested_BarOmega,
                       cluster_balance=m$generation$PiLow),
       identity = list(dataset_id=id, scenario_id=m$scenario_id, mode=mode,
         protocol_version=if (fixture) "V1-interface-fixture" else api$version,
         manifest_sha256=expected, feature_sha256=x$feature_sha256, label_sha256=x$label_sha256,
         metadata_sha256=api$read_table(manifest)$sha256[3], marker_sha256=marker_hash,
         stream_dataset=key, states=states))
}
