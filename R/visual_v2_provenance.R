visual_config <- function(ctx) {
  paths <- c("R/benchmark_manifest.R","R/benchmark_visualization.R","scripts/run_cross_scenario_visual_fidelity.R",
             "R/visual_fidelity_publication.R","scripts/run_visual_v2_batch.R",
             paste0("R/visual_v2_",c("input","evaluation","batch","provenance"),".R"))
  packages <- c("FactoMineR","uwot","cluster","yaml","digest","jsonlite","Matrix","RSpectra")
  list(settings=visual_settings(),contract=ctx$api$version,reader=as.list(ctx$pins),plan=as.list(ctx$config),
       source=as.list(vapply(paths,visual_hash,"")), R=R.version.string,platform=R.version$platform,
       packages=as.list(vapply(packages,function(p) as.character(packageVersion(p)),"")),
       threads=as.list(Sys.getenv(c("OMP_NUM_THREADS","OPENBLAS_NUM_THREADS","MKL_NUM_THREADS"))))
}

visual_files <- c("famd.csv","umap.csv","fidelity.csv","provenance.json")
visual_seal <- function(dir,key) {
  sum <- vapply(file.path(dir,visual_files),visual_hash,"",USE.NAMES=FALSE)
  digest::digest(paste(c(key,sum),collapse="\n"),algo="sha256",serialize=FALSE)
}

visual_checkpoint <- function(dir,key,input) {
  stopifnot(setequal(list.files(dir,all.files=TRUE,no..=TRUE),c(visual_files,"SUCCESS")),
            identical(readLines(file.path(dir,"SUCCESS"),warn=FALSE),visual_seal(dir,key)))
  provenance <- jsonlite::read_json(file.path(dir,"provenance.json"))
  stopifnot(identical(provenance$key,key), identical(provenance$status,"success"))
  for (field in c("dataset_id","scenario_id","mode","protocol_version","feature_sha256",
                  "manifest_sha256","label_sha256","metadata_sha256","stream_dataset"))
    stopifnot(identical(provenance$input[[field]],input$identity[[field]]))
  for (method in c("famd","umap")) {
    stopifnot(identical(unlist(provenance$input$states[[method]]),input$identity$states[[method]]))
    path <- file.path(dir,paste0(method,".csv"))
    xy <- read.csv(path,check.names=FALSE)
    stopifnot(identical(names(xy),c("dataset_id","method","observation_id","dim_1","dim_2")),
              identical(xy$observation_id,input$fit$observation_id),
              all(xy$dataset_id == input$fit$dataset_id),all(xy$method == method),
              all(is.finite(xy$dim_1)),all(is.finite(xy$dim_2)),
              identical(visual_hash(path),provenance$coordinate_sha256[[method]]))
  }
  scores <- read.csv(file.path(dir,"fidelity.csv"))
  stopifnot(identical(scores$method,c("famd","umap")),all(scores$dataset_id==input$fit$dataset_id),
            all(scores$mode==input$identity$mode),all(scores$n==length(input$fit$observation_id)),
            all(scores$mean_preservation>=0 & scores$mean_preservation<=1),
            all(abs(scores$spearman)<=1))
  for (field in c("feature_sha256","label_sha256","manifest_sha256"))
    stopifnot(identical(scores[[field]],rep(input$identity[[field]],2L)))
  invisible(TRUE)
}

visual_publish <- function(dir,key,input,config,result,warnings,elapsed,peak) {
  stage <- tempfile(".stage-",tmpdir=dirname(dir))
  stopifnot(!file.exists(dir),dir.create(stage))
  hashes <- list()
  for (method in names(result$coords)) {
    path <- file.path(stage,paste0(method,".csv"))
    xy <- data.frame(dataset_id=input$fit$dataset_id,method=method,result$coords[[method]])
    write.csv(xy,path,row.names=FALSE)
    hashes[[method]] <- visual_hash(path)
  }
  scores <- result$scores
  scores$mode <- input$identity$mode
  scores$scenario_id <- input$identity$scenario_id
  for (field in c("feature_sha256","label_sha256","manifest_sha256"))
    scores[[field]] <- input$identity[[field]]
  write.csv(scores,file.path(stage,"fidelity.csv"),row.names=FALSE)
  record <- list(status="success",key=key,input=input$identity,config=config,
                 fit_seconds=result$elapsed,evaluation_seconds=elapsed,peak_R_heap_MiB=peak,
                 warnings=as.list(warnings),coordinate_sha256=hashes,end_states=result$end_states)
  jsonlite::write_json(record,file.path(stage,"provenance.json"),auto_unbox=TRUE,
                       pretty=TRUE,digits=NA,null="null")
  writeLines(visual_seal(stage,key),file.path(stage,"SUCCESS"))
  visual_checkpoint(stage,key,input)
  if (file.exists(dir) || !file.rename(stage,dir)) stop("Publication refused; inspect staging directory")
}
