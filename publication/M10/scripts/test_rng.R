# Validate the stored CMRG states without calling any fitting functions.
args <- commandArgs(TRUE)
d <- normalizePath(dirname(sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE))))
setwd(args[1])
source("v2/plan.R")
jobs <- read.csv(file.path(d,"streams.csv"))
stopifnot(nrow(jobs)==240L,identical(jobs$stream,2401:2640))
RNGkind("L'Ecuyer-CMRG","Inversion","Rejection")
set.seed(17122026L)
initial <- .Random.seed
state <- initial
for(i in 1:2400) state <- parallel::nextRNGStream(state)
for(j in seq_len(240L)) {
  stopifnot(identical(state,as.integer(jobs[j,state_cols])))
  state <- parallel::nextRNGStream(state)
}
probe <- function(j) with_state(as.integer(jobs[j,state_cols]),runif(8))
a <- vapply(1:240,probe,numeric(8))
b <- vapply(240:1,probe,numeric(8))
stopifnot(identical(a,b[,240:1]),identical(initial,.Random.seed),!anyDuplicated(as.data.frame(t(a))))
cat("PASS 240 RNG states, master advancement, order-independent replay and state restoration\n")