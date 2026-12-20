source("v2/engine.R")
check_result <- function(dir,x,method,state) {
  path <- file.path(dir,"assignments.csv")
  log <- file.path(dir,"fit.yml")
  record <- read_table(file.path(dir,"checkpoint.csv"))
  stopifnot(identical(record,data.frame(assignments_sha256=hash(path),fit_sha256=hash(log))))
  a <- read_table(path)
  b <- yaml::read_yaml(log,eval.expr=FALSE)
  stopifnot(identical(names(a),c("dataset_id","observation_id","cluster")),
            identical(a$observation_id,as.character(x$observation_id)),
            all(a$dataset_id==x$dataset_id),setequal(a$cluster,as.character(seq_len(x$K))),
            identical(b$dataset_id,x$dataset_id),identical(b$manifest_sha256,x$manifest_sha256),
            identical(b$protocol_version,version),identical(b$fit$method,method),
            identical(b$fit$state,state),identical(b$fit$status,"success"),
            identical(b$feature_sha256,x$feature_sha256),identical(b$label_sha256,x$label_sha256),
            is.finite(b$fit$runtime_seconds),b$fit$runtime_seconds>=0)
  ari <- mclust::adjustedRandIndex(x$labels$true_cluster,as.integer(a$cluster))
  stopifnot(isTRUE(abs(ari-b$ari)<1e-12))
  g <- x$metadata$generation
  data.frame(dataset_id=x$dataset_id,method=method,ari=ari,status="success",
             achieved_BarOmega=g$achieved_BarOmega,probability_ratio=g$probability_ratio,
             count_ratio=g$count_ratio,min_share=min(unlist(g$cluster_counts))/nrow(x$features),
             converged=if(method=="gower_pam") NA else b$fit$converged,
             feature_sha256=x$feature_sha256,label_sha256=x$label_sha256,runtime_seconds=b$fit$runtime_seconds,
             warnings=paste(b$fit$warnings,collapse=" | "),manifest_sha256=x$manifest_sha256,
             assignments_sha256=record$assignments_sha256)
}
numerical <- function(ctx,id,verify_only=FALSE) {
  r <- guard(ctx,id)
  x <- read_release(id,ctx$plan,TRUE,ctx$root)
  validate_model(x,r)
  do.call(rbind,lapply(methods_v2,function(method) {
    dest <- file.path(ctx$root,"results",paste0(id,"__",method))
    state <- if (method!="gower_pam") state_for(ctx$plan,id,method) else NULL
    if (!file.exists(dest) && !verify_only) publish(dest,function(tmp) {
      stopifnot(dir.create(tmp))
      fit <- fit_v2(x$features,method,x$K,state)
      if (fit$status!="success") stop(method,": ",paste(fit$errors,collapse=" | "))
      a <- data.frame(dataset_id=id,observation_id=x$observation_id,cluster=fit$assignment)
      fit$assignment <- NULL
      ari <- mclust::adjustedRandIndex(x$labels$true_cluster,a$cluster)
      path <- file.path(tmp,"assignments.csv")
      log <- file.path(tmp,"fit.yml")
      write_csv(a,path)
      yaml::write_yaml(list(protocol_version=version,dataset_id=id,manifest_sha256=x$manifest_sha256,
                            feature_sha256=x$feature_sha256,label_sha256=x$label_sha256,
                            ari=ari,fit=fit),log,precision=17)
      write_csv(data.frame(assignments_sha256=hash(path),fit_sha256=hash(log)),
                file.path(tmp,"checkpoint.csv"))
      check_result(tmp,x,method,state)
    })
    check_result(dest,x,method,state)
  }))
}
task <- function(ctx,id,action) {
  guard(ctx,id)
  # Separate locks allow a numerical consumer to follow a released generation batch.
  lock <- file.path(ctx$root,"locks",paste0(id,if(action=="generate") "-data" else "-fit"))
  owner <- file.path(lock,"owner")
  if (file.exists(owner) && .Platform$OS.type=="windows" && nzchar(Sys.which("powershell.exe"))) {
    pid <- as.integer(readLines(owner,n=1L,warn=FALSE))
    if (length(pid)==1L && is.finite(pid) && pid>0L) {
      query <- sprintf("if (Get-Process -Id %d -ErrorAction SilentlyContinue) { exit 1 } else { exit 0 }",pid)
      status <- system2("powershell.exe",c("-NoProfile","-Command",shQuote(query)))
      if (identical(status,0L)) file.rename(lock,tempfile(".stale-",tmpdir=dirname(lock)))
    }
  }
  if (!dir.create(lock,showWarnings=FALSE)) stop("Active or unresolved lock: ",lock)
  writeLines(as.character(Sys.getpid()),owner)
  on.exit(if(dir.exists(lock)) unlink(lock,recursive=TRUE),add=TRUE)
  if (action=="generate") {
    release(ctx,id)
    return(id)
  }
  stopifnot(action %in% c("fit","verify"))
  numerical(ctx,id,action=="verify")
}
safe_task <- function(ctx,id,action) tryCatch(task(ctx,id,action),error=function(e)
    list(failed=id,reason=conditionMessage(e)))
worker_task <- function(id) safe_task(ctx,id,action)
batch <- function(ctx,ids,action,workers=1L) {
  stopifnot(length(ids)>0,!anyDuplicated(ids),all(ids %in% ctx$plan$datasets$dataset_id),
            workers %in% 1:4,action %in% c("generate","fit","verify"))
  if (workers==1L) {
    result <- lapply(ids,function(id) safe_task(ctx,id,action))
  } else {
    cl <- parallel::makePSOCKcluster(workers,rscript_args="--vanilla")
    on.exit(parallel::stopCluster(cl))
    parallel::clusterCall(cl,function(approval,passed,root,libs) {
        setwd(root)
        .libPaths(libs)
      options(v2.approval=approval,v2.pilot_passed=passed)
      source("v2/runner.R")
      NULL
    },getOption("v2.approval"),getOption("v2.pilot_passed"),getwd(),.libPaths())
    parallel::clusterExport(cl,c("ctx","action"),envir=environment())
    result <- parallel::parLapplyLB(cl,ids,worker_task,chunk.size=1L)
  }
  bad <- vapply(result,function(z) is.list(z) && !is.null(z$failed),logical(1))
  if (any(bad)) {
    failures <- do.call(rbind,lapply(result[bad],function(x)
      data.frame(dataset_id=x$failed,action=action,error=x$reason,time=as.character(Sys.time()))))
    write_csv(failures,tempfile("failures-",tmpdir=file.path(ctx$root,"summaries"),fileext=".csv"))
    print(failures)
    stop(sum(bad)," task(s) failed; successful checkpoints remain valid.")
  }
  if (action=="generate") return(unlist(result))
  do.call(rbind,result)
}
