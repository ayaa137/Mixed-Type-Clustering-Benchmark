visual_batch <- function(ctx,out,mode,ids=NULL,approved=FALSE) {
  stopifnot(length(mode)==1L, mode %in% c("fixture","pilot","supplement","production"))
  if (mode=="production" && !isTRUE(approved)) stop("Production requires joint approval")
  eligible <- switch(mode,fixture=names(visual_fixtures),pilot=ctx$plan$pilot$dataset_id,
                     supplement=visual_supplement,
                     production=ctx$plan$datasets$dataset_id)
  if (is.null(ids)) ids <- eligible
  stopifnot(length(ids)>0L,!anyDuplicated(ids),all(ids %in% eligible))
  config <- visual_config(ctx)
  root <- file.path(out,mode)
  if (!dir.exists(root)) stopifnot(dir.create(root,recursive=TRUE))
  log <- tempfile("batch-",tmpdir=root,fileext=".csv")
  rows <- vector("list",length(ids))
  for (i in seq_along(ids)) {
    id <- ids[i]
    start <- proc.time()[3]
    times <- c(input=NA_real_,gower=NA_real_,famd=NA_real_,umap=NA_real_,
               fidelity=NA_real_,recheck=NA_real_,publication=NA_real_,checkpoint=NA_real_)
    peak <- NA_real_
    warnings <- character()
    error <- ""
    dir <- file.path(root,id)
    status <- tryCatch(withCallingHandlers({
      if (mode!="fixture" && !file.exists(visual_marker(ctx,id))) {
        "missing_release"
      } else {
        t <- proc.time()[[3]]
        input <- visual_input(ctx,id,mode)
        times["input"] <- proc.time()[[3]] - t
        key <- digest::digest(list(config,input$identity),algo="sha256")
        if (file.exists(dir)) {
          t <- proc.time()[[3]]
          visual_checkpoint(dir,key,input)
          times["checkpoint"] <- proc.time()[[3]] - t
          "resumed"
        } else {
          gc(reset=TRUE)
          result <- visual_evaluate(ctx,input,config$settings)
          peak <- sum(gc()[,6])
          times[c("gower","famd","umap","fidelity")] <- c(result$gower_seconds,
            result$elapsed$famd,result$elapsed$umap,result$fidelity_seconds)
          t <- proc.time()[[3]]
          # Verify the original release is still intact before committing the directory.
          stopifnot(identical(visual_input(ctx,id,mode)$identity,input$identity))
          times["recheck"] <- proc.time()[[3]] - t
          t <- proc.time()[[3]]
          visual_publish(dir,key,input,config,result,warnings,unname(proc.time()[3]-start),peak)
          times["publication"] <- proc.time()[[3]] - t
          rm(result)
          "success"
        }
      }
    },warning=function(w) {
      warnings <<- c(warnings,conditionMessage(w))
      invokeRestart("muffleWarning")
    }),error=function(e) {
      error <<- conditionMessage(e)
      "failed"
    })
    rows[[i]] <- data.frame(dataset_id=id,mode=mode,status=status,
                            elapsed_seconds=unname(proc.time()[3]-start),
                            as.list(setNames(times,paste0(names(times),"_seconds"))),
                            heap_peak_MiB=peak, warnings=paste(warnings,collapse=" | "),error=error)
    write.table(rows[[i]],log,sep=",",row.names=FALSE,col.names=i==1L,
                append=i>1L,qmethod="double")
  }
  do.call(rbind,rows)
}
