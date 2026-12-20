# Read-only validation with no fitting, batch launch or publication.
# Rscript --vanilla tests/visual_evaluation/integration/test_visual_v2_no_fit.R HANDOFF PRODUCTION
args <- commandArgs(TRUE)
stopifnot(length(args) == 2L)
source("scripts/run_visual_v2_batch.R")
ctx <- visual_contract(args[1])
config <- visual_config(ctx)
for (id in c("v2_s002_r01", "v2_s239_r01")) {
  stopifnot(id %in% ctx$plan$pilot$dataset_id)
  x <- visual_input(ctx, id, "production")
  stopifnot(!any(c("labels", "metadata") %in% names(x$fit)))
  key <- digest::digest(list(config, x$identity), algo = "sha256")
  path <- file.path(args[2], id)
  stopifnot(visual_checkpoint(path, key, x))
  reject <- try(visual_checkpoint(path, paste0(key, "x"), x), silent = TRUE)
  stopifnot(inherits(reject, "try-error"))
  cat("PASS", id, "original and mismatched keys\n")
}
