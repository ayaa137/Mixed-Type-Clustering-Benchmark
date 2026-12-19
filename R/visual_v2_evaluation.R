visual_settings <- function() list(
  famd=list(ncp=2L, graph=FALSE),
  umap=list(n_components=2L,n_neighbors=15L,min_dist=0.1,spread=1,init="spectral",
            n_threads=1L,n_sgd_threads=1L,fast_sgd=FALSE,ret_model=FALSE,seed=NULL,
            n_epochs=500L,batch=FALSE,verbose=FALSE,pcg_rand=TRUE,rng_type="pcg"),
  fidelity=list(k=15L,global="Spearman",ties="ascending observation ID for kNN; average ranks"),
  ordinal=list(famd="unordered indicators",gower="ordered range-normalized codes"))

visual_fit <- function(api, method, x, geometry, state, settings) {
  ids <- x$observation_id
  if (method == "famd") {
    features <- x$features
    rownames(features) <- as.character(ids)
    ordered <- vapply(features,is.ordered,logical(1))
    features[ordered] <- lapply(features[ordered], function(z) factor(z,levels=levels(z),ordered=FALSE))
    fun <- FactoMineR::FAMD
    args <- c(list(base=features),settings$famd)
    names(args)[1] <- names(formals(fun))[1]
  } else {
    stopifnot(method == "umap", is.null(settings$umap$seed))
    fun <- uwot::umap
    args <- c(list(X=geometry$distances),settings$umap)
  }
  stopifnot(all(names(args) %in% names(formals(fun))))
  start <- proc.time()[3]
  result <- api$with_state(state, {
    stopifnot(identical(.GlobalEnv$.Random.seed,state))
    value <- do.call(fun,args)
    list(value=value, end_state=.GlobalEnv$.Random.seed)
  })
  elapsed <- unname(proc.time()[3]-start)
  if (method == "famd") {
    coords <- result$value$ind$coord
    inertia <- result$value$eig[1:2,2]
    stopifnot(all(is.finite(inertia)),all(result$value$eig[1:2,1] > sqrt(.Machine$double.eps)))
  } else {
    coords <- result$value
    inertia <- NULL
    if (identical(state,result$end_state)) stop("UMAP did not consume the supplied state")
  }
  list(xy=benchmark_visual_coordinates(coords,ids,method),inertia=inertia,
       elapsed=elapsed,end_state=result$end_state)
}

visual_scores <- function(x, scenario, coordinates, inertia, geometry) {
  # Bind only these local copies. V1 identity checks remain unchanged elsewhere.
  benchmark_visual_identity <- function(dataset_id,feature_sha256)
    identical(dataset_id,x$dataset_id) && identical(feature_sha256,x$feature_sha256)
  benchmark_visual_gower <- function(features,ids) {
    stopifnot(identical(features,x$features), identical(ids,x$observation_id))
    geometry
  }
  ranks <- benchmark_pairwise_distance_ranks
  knn <- benchmark_knn_preservation
  summary_fn <- summarize_visual_fidelity
  environment(ranks) <- environment(knn) <- environment(summary_fn) <- environment()
  benchmark_pairwise_distance_ranks <- ranks
  benchmark_knn_preservation <- knn
  saved <- list(dataset_id=x$dataset_id,observation_id=x$observation_id,
                provenance=list(feature_sha256=x$feature_sha256),
                coordinates=coordinates,famd_inertia_percent=inertia)
  x$metadata <- list(scenario=scenario)
  summary_fn(x,saved)$summary
}

visual_evaluate <- function(ctx,input,settings) {
  x <- input$fit
  start <- proc.time()[[3]]
  geometry <- benchmark_visual_gower(x$features,x$observation_id)
  gower_seconds <- proc.time()[[3]] - start
  states <- input$identity$states
  fits <- lapply(names(states),function(method)
    visual_fit(ctx$api,method,x,geometry,states[[method]],settings))
  names(fits) <- names(states)
  xy <- lapply(fits, function(z) z$xy)
  start <- proc.time()[[3]]
  scores <- visual_scores(x,input$scenario,xy,fits$famd$inertia,geometry)
  list(gower_seconds=gower_seconds, fidelity_seconds=proc.time()[[3]] - start,
       coords=xy, inertia=fits$famd$inertia, scores=scores, elapsed=lapply(fits,function(z) z$elapsed),
       end_states=lapply(fits,function(z) z$end_state))
}
