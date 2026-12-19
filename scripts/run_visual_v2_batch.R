# Rscript --vanilla scripts/run_visual_v2_batch.R HANDOFF OUTPUT MODE [ID ...]
source("scripts/run_cross_scenario_visual_fidelity.R")
for (module in c("input","evaluation","provenance","batch"))
  source(paste0("R/visual_v2_",module,".R"))

if (sys.nframe()==0L) {
  args <- commandArgs(trailingOnly=TRUE)
  if (length(args)<3L) stop("Supply handoff root, separate visual output root, mode and optional IDs")
  ids <- if (length(args)>3L) args[-(1:3)] else NULL
  ctx <- visual_contract(args[1])
  status <- visual_batch(ctx,args[2],args[3],ids,
                         approved=identical(Sys.getenv("VISUAL_PRODUCTION_APPROVED"),"yes"))
  print(table(status$status))
  if (any(status$status=="failed")) stop("Visual failures recorded in batch CSV")
}
