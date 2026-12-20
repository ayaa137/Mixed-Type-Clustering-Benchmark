source("v2/reader.R")
source("../R/benchmark_generation.R")
source("../R/benchmark_clustering.R")
source("v2/fit.R")

parameters <- function(r) list(
  MixSim=list(BarOmega=r$BarOmega,K=r$K,p=r$p,PiLow=r$PiLow,sph=FALSE,hom=FALSE,
              ecc=.90,int=c(0,1),resN=100L,eps=1e-6,lim=1e6),
  simdataset=list(n=r$n,n.noise=0,n.out=0))
packages <- function() c(list(R=as.character(getRversion())),
  setNames(lapply(c("MixSim","yaml","digest","clustMixType","cluster","mclust"),
                  function(x) as.character(packageVersion(x))),
           c("MixSim","yaml","digest","clustMixType","cluster","mclust")))
gate <- function(scope) {
  stopifnot(scope %in% c("pilot","full"))
  if (!identical(getOption("v2.approval"),paste0(version,"/native-0.05")))
    stop("Execution closed. Explicit protocol approval required.")
  if (scope=="full" && !isTRUE(getOption("v2.pilot_passed")))
    stop("Production pilot has not passed.")
}
context <- function(scope="pilot",sandbox=NULL) {
  plan <- check_plan()
  if (is.null(sandbox)) {
    gate(scope)
    root <- "v2/output"
    stopifnot(identical(unname(unlist(packages())),c("4.6.2","1.1.8","2.3.12","0.6.39","0.5.2","2.1.8.3","6.1.3")))
  } else {
    # Fixture-only path. Never expose a production state or destination here.
    root <- normalizePath(sandbox,winslash="/",mustWork=TRUE)
    stopifnot(identical(dirname(root),normalizePath(tempdir(),winslash="/")),
              startsWith(basename(root),"fixture-"))
    scope <- "test"
    plan$streams[,state_cols] <- lapply(plan$streams[,state_cols],as.integer)
    test_state <- with_state(state_for(plan,"v2_s001_r01","mixture"),{
      set.seed(917311L)
      .Random.seed
    })
    m <- matrix(0L,nrow(plan$streams),7L)
    for (i in seq_len(nrow(m))) {
      m[i,] <- test_state
      test_state <- parallel::nextRNGStream(test_state)
    }
    plan$streams[,state_cols] <- m
    plan$datasets$n <- 80L
    plan$datasets$n[plan$datasets$pilot] <- plan$pilot$n
  }
  for (d in c("data","releases","results","locks","summaries")) {
    dir.create(file.path(root,d),recursive=TRUE,showWarnings=FALSE)
    stopifnot(dir.exists(file.path(root,d)))
  }
  list(plan=plan,scope=scope,root=root)
}
guard <- function(ctx,id) {
  r <- checked_row(id,ctx$plan)
  if (ctx$scope=="test") {
    stopifnot(startsWith(basename(ctx$root),"fixture-"),(r$n==80L || r$pilot),
              !identical(ctx$root,"v2/output"))
  } else {
    gate(ctx$scope)
    stopifnot(identical(ctx$root,"v2/output"),ctx$scope=="full" || r$pilot)
  }
  r
}
generate_bundle <- function(ctx,id,dir) {
  r <- guard(ctx,id)
  rng <- rng_record(ctx$plan,id)
  pars <- parameters(r)
  m <- with_state(rng$states$mixture,do.call(MixSim::MixSim,pars$MixSim))
  stopifnot(isTRUE(m$fail==0),isTRUE(abs(m$BarOmega-r$BarOmega)<=1e-6))
  x <- with_state(rng$states$sampling,do.call(MixSim::simdataset,c(pars$simdataset,m[c("Pi","Mu","S")])))
  ix <- with_state(rng$states$shuffle,sample.int(r$n))
  spec <- list(variables=r$p,observations=r$n,variable_composition=r$composition,
               categorical_levels=4L,ordinal_levels=8L)
  z <- transform_benchmark_features(x$X[ix,,drop=FALSE],spec)
  y <- data.frame(observation_id=seq_len(r$n),true_cluster=as.integer(x$id[ix]))
  counts <- setNames(as.list(tabulate(y$true_cluster,r$K)),paste0("cluster_",seq_len(r$K)))
  g <- list(method="MixSim::MixSim + MixSim::simdataset",requested_BarOmega=r$BarOmega,
            achieved_BarOmega=m$BarOmega,overlap_tolerance=1e-6,PiLow=r$PiLow,
            mixing_proportions=m$Pi,cluster_counts=counts,parameters=pars,
            probability_ratio=max(m$Pi)/min(m$Pi),count_ratio=max(unlist(counts))/min(unlist(counts)),
            means=lapply(seq_len(r$K),function(i) unname(m$Mu[i,])),
            covariances=lapply(seq_len(r$K),function(i)
              lapply(seq_len(r$p),function(j) unname(m$S[j,,i]))),
            allocation="Native simdataset; joint shuffle")
  meta <- c(as.list(r[c("dataset_id","scenario_id","repetition","K","n","p","composition")]),
            list(protocol_version=version,software=packages(),rng=rng,generation=g,
                 transformation=list(method="Pooled type 7, right closed, infinite endpoints",
                                     labels_used=FALSE,features=z$schema),
                 export=list(alignment="observation_id equals 1-based data row")))
  paths <- file.path(dir,files_v2)
  stopifnot(!any(file.exists(c(paths,file.path(dir,"manifest.csv")))))
  write_csv(z$features,paths[1])
  write_csv(y,paths[2])
  yaml::write_yaml(meta,paths[3],precision=17,line.sep="\n")
  write_csv(data.frame(dataset_id=id,file_role=roles,relative_path=file.path("data",id,files_v2),
                       sha256=unname(vapply(paths,hash,""))),file.path(dir,"manifest.csv"))
}
validate_model <- function(x,r) {
  g <- x$metadata$generation
  stopifnot(isTRUE(all.equal(g$parameters,parameters(r),tolerance=1e-14)),
            identical(x$metadata$software,packages()))
  mu <- do.call(rbind,g$means)
  S <- simplify2array(lapply(g$covariances,function(a) do.call(rbind,a)))
  stopifnot(identical(dim(mu),c(r$K,r$p)),identical(dim(S),c(r$p,r$p,r$K)),
            all(is.finite(mu)),all(is.finite(S)))
  for (j in seq_len(r$K)) {
    stopifnot(isSymmetric(S[,,j],tol=1e-10))
    chol(S[,,j])
  }
  omega <- MixSim::overlap(g$mixing_proportions,mu,S)$BarOmega
  stopifnot(abs(omega-g$achieved_BarOmega)<1e-9,abs(omega-r$BarOmega)<=1e-6)
}
publish <- function(path,writer) {
  stopifnot(!file.exists(path))
  tmp <- tempfile(".stage-",tmpdir=dirname(path))
  writer(tmp)
  stopifnot(!file.exists(path),file.rename(tmp,path))
}
release <- function(ctx,id) {
  r <- guard(ctx,id)
  dest <- file.path(ctx$root,"data",id)
  marker <- file.path(ctx$root,"releases",paste0(id,".csv"))
  if (!file.exists(dest)) {
    stopifnot(!file.exists(marker))
    publish(dest,function(tmp) {
      stopifnot(dir.create(tmp))
      generate_bundle(ctx,id,tmp)
      validate_model(read_bundle(id,tmp,ctx$plan,TRUE),r)
    })
  }
  if (!file.exists(marker)) {
    validate_model(read_bundle(id,dest,ctx$plan,TRUE),r)
    publish(marker,function(f) write_csv(release_row(id,dest),f))
  }
  x <- read_release(id,ctx$plan,TRUE,ctx$root)
  validate_model(x,r)
  invisible(x)
}
