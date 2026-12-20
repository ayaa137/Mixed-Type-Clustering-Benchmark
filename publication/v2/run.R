# Entry point. No work is dispatched without the explicit approval argument.
args <- commandArgs(TRUE)
if (!(length(args) %in% 1:2) || !identical(args[1],"--approved-native-0.05"))
  stop("Execution closed. Native MixSim PiLow 0.05 requires explicit team approval.")
file_arg <- grep("^--file=",commandArgs(FALSE),value=TRUE)
setwd(dirname(dirname(normalizePath(sub("^--file=","",file_arg),mustWork=TRUE))))
# Use an explicitly supplied restored library or the active R environment.
lib <- Sys.getenv("NUMERICAL_R_LIBRARY", unset="")
if (nzchar(lib)) {
  lib <- normalizePath(lib, mustWork=TRUE)
  .libPaths(c(lib, .libPaths()))
}
Sys.setenv(OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1", MKL_NUM_THREADS="1")
source("v2/runner.R")
source("v2/analysis.R")
workers <- if(length(args)==2L) as.integer(args[2]) else 3L
stopifnot(workers %in% 1:4,requireNamespace("ggplot2",quietly=TRUE),requireNamespace("scales",quietly=TRUE))
options(v2.approval=paste0(version,"/native-0.05"))
ctx <- context("pilot")
ids <- ctx$plan$datasets$dataset_id
pilot <- ctx$plan$pilot$dataset_id
reused <- sum(file.exists(file.path(ctx$root,"releases",paste0(ids,".csv"))))
message("Validating ten canonical pilot releases and 30 fits")
invisible(batch(ctx,pilot,"generate",workers))
first <- batch(ctx,pilot,"fit",workers)
stopifnot(nrow(first)==30L,all(first$status=="success"),all(is.finite(first$ari)))
if (any(nzchar(first$warnings))) {
  print(first[nzchar(first$warnings),c("dataset_id","method","warnings")])
  stop("Pilot warnings require review before expansion.")
}
options(v2.pilot_passed=TRUE)
ctx$scope <- "full"
rest <- setdiff(ids,pilot)
message("Publishing the remaining validated bundles individually under v2/output/releases")
invisible(batch(ctx,rest,"generate",workers))
# Balance expensive and inexpensive cells across batches, without changing any RNG states.
order_ids <- matrix(ids,nrow=10L)
queue <- setdiff(as.vector(t(order_ids)),pilot)
groups <- split(queue,ceiling(seq_along(queue)/120L))
parts <- list(first)
for (i in seq_along(groups)) {
  message(format(Sys.time()),"  Numerical batch ",i," / ",length(groups))
  parts[[i+1L]] <- batch(ctx,groups[[i]],"fit",workers)
}
z <- do.call(rbind,parts)
stopifnot(nrow(z)==7200L)
out <- tempfile("report-",tmpdir=file.path(ctx$root,"summaries"))
publish(out,function(tmp) report_v2(z,ctx$plan,tmp,reused))
cat("Verified full report:",normalizePath(out),"\n")
