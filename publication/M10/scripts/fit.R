# Supplementary M10 only. Never invoke the production runner or set its approval options.
args <- commandArgs(TRUE)
d <- normalizePath(dirname(sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE))))
stopifnot(length(args)==2L,is.null(getOption("v2.approval")),is.null(getOption("v2.pilot_passed")))
Sys.setenv(OMP_NUM_THREADS="1",OPENBLAS_NUM_THREADS="1",MKL_NUM_THREADS="1",BLIS_NUM_THREADS="1",VECLIB_MAXIMUM_THREADS="1")
setwd(args[1])
digest_file <- function(p) digest::digest(file=p,algo="sha256")
stopifnot(identical(digest_file(file.path(d,"FREEZE.sha256")),args[2]))
for (line in readLines(file.path(d,"FREEZE.sha256"))) {
  stopifnot(identical(digest_file(file.path(d,substring(line,67))),substr(line,1,64)))
}
src <- read.csv(file.path(d,"source_hashes.csv"))
for(i in seq_len(nrow(src))) stopifnot(digest_file(src$path[i])==src$sha256[i])
source("v2/reader.R")
source("R/benchmark_clustering.R")
source("v2/fit.R")
stopifnot(as.character(getRversion())=="4.6.2",as.character(packageVersion("clustMixType"))=="0.5.2",
          as.character(packageVersion("yaml"))=="2.3.12",as.character(packageVersion("digest"))=="0.6.39")
plan <- check_plan()
sel <- read.csv(file.path(d,"selection.csv"))
keys <- read.csv(file.path(d,"release_keys.csv"))
jobs <- read.csv(file.path(d,"streams.csv"))
stopifnot(hash(file.path(d,"selection.csv"))=="c01182580ae6f187905c041c592a6a2e323ddad1361292d331e64b9c032f00b1",
  nrow(sel)==24L,all(sel$PiLow==1),identical(sel$dataset_id,keys$dataset_id),
  nrow(jobs)==240L,identical(jobs$dataset_id,rep(sel$dataset_id,each=10)),
  identical(jobs$method,rep(rep(c("huang","gower_kproto"),each=5),24)),
  identical(jobs$initialization,rep(1:5,48)),!anyDuplicated(jobs[state_cols]))
work <- file.path(d,"checkpoints")
dir.create(work,showWarnings=FALSE)
stopifnot(dir.exists(work),!startsWith(normalizePath(work),normalizePath(getwd())))
lock <- file.path(d,"worker.lock")
if (!dir.create(lock,showWarnings=FALSE)) stop("Active or interrupted worker. Verify owner before recovery.")
writeLines(as.character(Sys.getpid()),file.path(lock,"pid"))
main <- function() {
  on.exit({unlink(file.path(lock,"pid"));if(dir.exists(lock)) file.rename(lock,tempfile("closed-",tmpdir=work))})
  expected <- parallel::nextRNGStream(state_for(plan,"v2_s240_r10","mixture"))
  for (i in seq_len(24L)) {
    id <- sel$dataset_id[i]
    r <- checked_row(id,plan)
    stopifnot(r$PiLow==1,all(vapply(names(r)[names(r)%in%names(sel)],function(k) r[[k]]==sel[[k]][i],logical(1))))
    x <- read_release(id,plan,truth=FALSE)
    stopifnot(is.null(x$labels),x$metadata$generation$PiLow==1,x$feature_sha256==keys$feature_sha256[i],
      x$manifest_sha256==keys$manifest_sha256[i],x$K==r$K,identical(x$observation_id,seq_len(r$n)),
      !any(names(x$features)%in%c("observation_id","true_cluster")),ncol(x$features)==r$p)
    for (j in ((i-1)*10+1):(i*10)) {
      job <- jobs[j,];state <- as.integer(job[1,state_cols])
      stopifnot(identical(state,expected),job$job==j,job$stream==2400+j)
      expected <- parallel::nextRNGStream(expected)
      target <- file.path(work,sprintf("%03d",j))
      if(!dir.exists(target)) {
        fit <- fit_v2(x$features,job$method,r$K,state)
        ok <- fit$status=="success" && isTRUE(fit$converged)
        rec <- data.frame(job=j,dataset_id=id,method=job$method,initialization=job$initialization,stream=job$stream,
          n=r$n,K=r$K,PiLow=r$PiLow,nstart=fit$parameters$nstart,iter_max=fit$parameters$iter.max,
          iterations=if(is.null(fit$iterations)) NA_integer_ else fit$iterations,converged=isTRUE(fit$converged),
          status=fit$status,warnings=paste(fit$warnings,collapse=" | "),errors=paste(fit$errors,collapse=" | "),
          elapsed_seconds=fit$runtime_seconds,feature_sha256=x$feature_sha256,freeze_sha256=args[2])
        tmp <- tempfile("pending-",tmpdir=work);stopifnot(dir.create(tmp))
        write_csv(rec,file.path(tmp,"fit.csv"))
        write_csv(data.frame(observation_id=x$observation_id,cluster=fit$assignment),file.path(tmp,"partition.csv"))
        writeLines(vapply(file.path(tmp,c("fit.csv","partition.csv")),hash,""),file.path(tmp,"sums"))
        stopifnot(file.rename(tmp,target))
      }
      files <- file.path(target,c("fit.csv","partition.csv"))
      stopifnot(identical(readLines(file.path(target,"sums")),unname(vapply(files,hash,""))))
      rec <- read.csv(files[1]);part <- read.csv(files[2])
      stopifnot(nrow(rec)==1L,rec$job==j,rec$dataset_id==id,rec$method==job$method,rec$stream==job$stream,
        rec$freeze_sha256==args[2],rec$feature_sha256==x$feature_sha256,rec$nstart==20,rec$iter_max==100,
        rec$status=="success",rec$converged,rec$iterations<=100,identical(part$observation_id,x$observation_id),
        benchmark_valid_partition(part$cluster,r$n,r$K))
      if(j%%5==0) {cat(format(Sys.time()),j,id,job$method,"\n");flush(stdout())}
    }
    gc(verbose=FALSE)
  }
}
main()