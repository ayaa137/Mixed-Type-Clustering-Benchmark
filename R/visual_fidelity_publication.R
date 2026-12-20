# The public validator accepts final paths only. The internal validator also
# checks a stage when its caller supplies the intended final run ID.
validate_visual_fidelity_run <- function(path) {
  path <- sub("[/\\\\]+$", "", path)
  validate_visual_fidelity_artifacts(path, basename(path))
}

validate_visual_fidelity_artifacts <- function(path, run_id) {
  reject <- function(reason) stop("Invalid visual run: ", reason, call. = FALSE)
  if (!dir.exists(path) || !grepl("^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$", run_id)) reject("invalid run path")
  path <- normalizePath(path, winslash = "/", mustWork = TRUE)
  marker <- file.path(path, "run_metadata.yml")
  if (!file.exists(marker)) reject("missing completion manifest")
  metadata <- yaml::read_yaml(marker, eval.expr = FALSE)
  if (!identical(metadata$status, "complete") || !identical(metadata$run_id, run_id)) {
    reject("completion status or run ID mismatch")
  }
  legacy <- identical(metadata$schema_version, "1.0")
  if (legacy) {
    anchors <- c("four-case-r01" = "3e104a8ad9152101559e32b976f0658e81ebb17e6ffb7fde1d8b4dcb67a54161",
                 "eight-case-r01" = "343688e3feb41681ab944153da758effd9604c829b47a027096f980654054b21")
    if (!run_id %in% names(anchors) ||
        !identical(unname(tools::sha256sum(marker)), anchors[[run_id]])) reject("unrecognized legacy manifest")
    extended <- run_id == "eight-case-r01"
  } else {
    if (!identical(metadata$schema_version, "2.0") ||
        !identical(metadata$contract, "cross_scenario_visual_fidelity") ||
        !is.logical(metadata$extended) || length(metadata$extended) != 1L ||
        is.na(metadata$extended)) reject("unsupported completion schema")
    extended <- metadata$extended
  }
  ids <- visual_fidelity_sources(include_stress = extended)$dataset_id
  required <- c(paste0(ids, ".rds"), "comparison.csv")
  files <- c(required, "run_metadata.yml")
  if (!identical(names(metadata$cases), ids) || !identical(names(metadata$outputs), required) ||
      !setequal(list.files(path, all.files = TRUE, no.. = TRUE), files) ||
      (!legacy && !identical(metadata$required_artifacts, files))) {
    reject("required artifact inventory or dataset IDs differ")
  }
  paths <- file.path(path, files)
  if (any(dir.exists(paths)) ||
      !identical(normalizePath(paths, winslash = "/", mustWork = TRUE), paths)) {
    reject("artifact paths must resolve to files inside the run directory")
  }
  actual <- unname(tools::sha256sum(file.path(path, required)))
  if (!identical(unname(unlist(metadata$outputs)), actual) || anyNA(actual)) reject("artifact SHA-256 mismatch")
  comparison <- utils::read.csv(file.path(path, "comparison.csv"), check.names = FALSE)
  columns <- c("dataset_id", "method", "n", "p", "K", "composition", "BarOmega", "PiLow",
               "k", "pair_count", "mean_preservation", "median_preservation", "minimum_preservation",
               "p10_preservation", "spearman", "max_abs_shift_pp", "signed_shift_pp",
               "pair_id_1", "pair_id_2", "inertia_dim_1_percent", "inertia_dim_2_percent")
  if (!identical(names(comparison), columns) ||
      !identical(comparison$dataset_id, rep(ids, each = 2L)) ||
      !identical(comparison$method, rep(c("famd", "umap"), length(ids)))) reject("comparison schema or rows differ")
  equal <- function(x, y) isTRUE(all.equal(x, y, check.attributes = FALSE, tolerance = 1e-12))
  for (id in ids) {
    artifact <- readRDS(file.path(path, paste0(id, ".rds")))
    rows <- comparison[comparison$dataset_id == id, , drop = FALSE]
    case <- metadata$cases[[id]]
    scenario <- case$scenario
    fields <- c(n = "n_observations", p = "n_features", K = "n_clusters",
                composition = "variable_composition", BarOmega = "cluster_overlap", PiLow = "cluster_balance")
    if (!identical(case$status, "success") || !identical(names(artifact), c("coordinates", "summary")) ||
        !identical(names(artifact$coordinates), c("famd", "umap")) ||
        !is.data.frame(artifact$summary) || !identical(names(artifact$summary), columns) ||
        !equal(artifact$summary, rows) ||
        !all(vapply(names(fields), function(field) {
          equal(rows[[field]], rep(scenario[[fields[[field]]]], 2L))
        }, logical(1)))) reject(paste(id, "case metadata, RDS and CSV disagree"))
    if (!legacy && (!identical(names(case$summary), columns) ||
        !all(vapply(columns, function(field) equal(case$summary[[field]], rows[[field]]), logical(1))))) {
      reject(paste(id, "completion summary disagrees with CSV"))
    }
    n <- rows$n[1L]
    if (!is.numeric(n) || !n %in% c(100L, 1000L) ||
        !all(vapply(artifact$coordinates, function(x) {
          is.data.frame(x) && identical(names(x), c("observation_id", "dim_1", "dim_2")) &&
            identical(x$observation_id, seq_len(n)) &&
            all(vapply(x[-1], function(y) is.numeric(y) && is.null(dim(y)) && all(is.finite(y)), logical(1)))
        }, logical(1)))) reject(paste(id, "invalid coordinate dimensions or observation IDs"))
    if (!isTRUE(all(rows$k == 15L & rows$pair_count == choose(n, 2L))) ||
        !isTRUE(all(rows$pair_id_1 %in% seq_len(n) & rows$pair_id_2 %in% seq_len(n) &
                      rows$pair_id_1 < rows$pair_id_2))) reject(paste(id, "invalid diagnostic pair or neighborhood size"))
    scores <- unlist(rows[c("mean_preservation", "median_preservation", "minimum_preservation", "p10_preservation")])
    if (!is.numeric(scores) || !isTRUE(all(is.finite(scores) & scores >= 0 & scores <= 1)) ||
        !isTRUE(all(is.finite(rows$spearman) & abs(rows$spearman) <= 1)) ||
        !equal(rows$max_abs_shift_pp, abs(rows$signed_shift_pp)) ||
        !isTRUE(all(rows$max_abs_shift_pp <= 100)) ||
        !all(vapply(rows[c("inertia_dim_1_percent", "inertia_dim_2_percent")], function(x) {
          is.numeric(x) && is.finite(x[1L]) && x[1L] > 0 && x[1L] <= 100 && is.na(x[2L])
        }, logical(1)))) reject(paste(id, "invalid diagnostic values"))
  }
  invisible(list(status = if (legacy) "LEGACY_VERIFIED" else "NEW_SCHEMA_VALID",
                 metadata = metadata, comparison = comparison))
}

visual_publication_move <- function(stage, output) {
  # Windows Directory.Move rejects an existing destination at the filesystem
  # operation. Never fall back to POSIX rename or a cross-volume copy.
  shell <- Sys.which("powershell.exe")
  if (.Platform$OS.type != "windows" || !nzchar(shell)) {
    stop("Safe no-replace directory publication requires Windows PowerShell.")
  }
  names <- c("VISUAL_PUBLICATION_STAGE", "VISUAL_PUBLICATION_FINAL")
  previous <- Sys.getenv(names, unset = NA_character_)
  on.exit({
    Sys.unsetenv(names)
    keep <- !is.na(previous)
    if (any(keep)) do.call(Sys.setenv, as.list(setNames(previous[keep], names[keep])))
  })
  Sys.setenv(VISUAL_PUBLICATION_STAGE = stage, VISUAL_PUBLICATION_FINAL = output)
  command <- "$ErrorActionPreference='Stop'; [IO.Directory]::Move($env:VISUAL_PUBLICATION_STAGE,$env:VISUAL_PUBLICATION_FINAL)"
  result <- suppressWarnings(system2(shell, c("-NoProfile", "-NonInteractive", "-Command", shQuote(command)),
                                     stdout = TRUE, stderr = TRUE))
  if (!is.null(attr(result, "status")) || dir.exists(stage) || !dir.exists(output)) {
    stop("No-replace directory move failed: ", paste(result, collapse = " "), call. = FALSE)
  }
}

# Named I/O steps allow failure injection in tests without changing this code.
visual_publication_rds <- function(x, path) saveRDS(x, path, version = 3)
visual_publication_csv <- function(x, path) utils::write.csv(x, path, row.names = FALSE, na = "")
visual_publication_metadata <- function(x, path) yaml::write_yaml(x, path, precision = 17)

publish_visual_fidelity_run <- function(output, run_id, ids, results, combined, metadata) {
  parent <- dirname(output)
  if (!dir.exists(parent)) dir.create(parent, recursive = TRUE, showWarnings = FALSE)
  parent <- normalizePath(parent, winslash = "/", mustWork = TRUE)
  output <- file.path(parent, run_id)
  if (file.exists(output)) stop("Visual-fidelity result directory already exists.")
  stage <- tempfile(paste0(".", run_id, ".pending-"), tmpdir = parent)
  if (!dir.create(stage, showWarnings = FALSE)) stop("Could not create a new staging directory.")
  tryCatch({
    files <- c(paste0(ids, ".rds"), "comparison.csv")
    for (id in ids) {
      visual_publication_rds(results[[id]][c("coordinates", "summary")], file.path(stage, paste0(id, ".rds")))
    }
    visual_publication_csv(combined, file.path(stage, "comparison.csv"))
    metadata$outputs <- as.list(setNames(unname(tools::sha256sum(file.path(stage, files))), files))
    metadata$required_artifacts <- c(files, "run_metadata.yml")
    visual_publication_metadata(metadata, file.path(stage, "run_metadata.yml"))
    validate_visual_fidelity_artifacts(stage, run_id)
    visual_publication_move(stage, output)
  }, error = function(e) {
    stop(conditionMessage(e), "\nStaging directory retained: ", stage, call. = FALSE)
  })
  invisible(output)
}
