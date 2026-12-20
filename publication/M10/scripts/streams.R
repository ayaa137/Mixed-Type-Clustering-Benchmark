args <- commandArgs(TRUE)
d <- normalizePath(dirname(sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE))))
setwd(args[1])
source("v2/plan.R")
plan <- check_plan()
sel <- read.csv(file.path(d,"selection.csv"))
stopifnot(nrow(sel)==24L,all(sel$PiLow==1),!anyDuplicated(sel$scenario_id))
s <- parallel::nextRNGStream(state_for(plan,"v2_s240_r10","mixture"))
RNGkind("L'Ecuyer-CMRG","Inversion","Rejection")
set.seed(17122026L)
test <- .Random.seed
for (i in seq_len(2400)) test <- parallel::nextRNGStream(test)
stopifnot(identical(s,test))
out <- list()
for(id in sel$dataset_id) for(m in c("huang","gower_kproto")) for(r in 1:5) {
    j <- length(out)+1L
    out[[j]] <- data.frame(job=j,dataset_id=id,method=m,initialization=r,stream=2400L+j,as.list(setNames(s,state_cols)))
    s <- parallel::nextRNGStream(s)
}
u <- do.call(rbind,out)
stopifnot(nrow(u)==240L,!anyDuplicated(rbind(plan$streams[state_cols],u[state_cols])))
dest <- file.path(d,"streams.csv")
if(file.exists(dest)) stopifnot(identical(read.csv(dest),u)) else write_csv(u,dest)
cat("240 new streams verified\n")