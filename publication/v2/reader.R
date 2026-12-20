source("v2/plan.R")
read_table <- function(f) read.csv(f,colClasses="character",check.names=FALSE,row.names=NULL,
                                   fill=FALSE,blank.lines.skip=FALSE)
checked_row <- function(id,plan) {
  stopifnot(is.character(id),length(id)==1L,grepl("^v2_s[0-9]{3}_r[0-9]{2}$",id))
  i <- match(id,plan$datasets$dataset_id)
  stopifnot(!is.na(i))
  plan$datasets[i,]
}
rng_record <- function(plan,id) {
  list(master=master,kind=kinds,stream_index=checked_row(id,plan)$stream_index,
       streams_sha256=hash("v2/config/streams.csv"),
       states=setNames(lapply(stages,function(a) state_for(plan,id,a)),stages))
}
roles <- c("features","labels","metadata")
files_v2 <- c("features.csv","labels.csv","metadata.yml")
release_row <- function(id,dir) {
  data.frame(protocol_version=version,dataset_id=id,manifest_sha256=hash(file.path(dir,"manifest.csv")),
             feature_sha256=hash(file.path(dir,"features.csv")),label_sha256=hash(file.path(dir,"labels.csv")))
}
read_bundle <- function(id,dir,plan=NULL,truth=FALSE,marker=NULL) {
  fixture <- is.null(plan)
  if (fixture) {
    stopifnot(id %in% c("bench_s021_r01","bench_s022_r01"))
    paths <- paste0(id,"_",c(files_v2,"manifest.csv"))
    prefix <- "data/simulated"
  } else {
    row <- checked_row(id,plan)
    paths <- c(files_v2,"manifest.csv")
    prefix <- file.path("data",id)
  }
  f <- file.path(dir,paths)
  man <- read_table(f[4])
  stopifnot(identical(names(man),c("dataset_id","file_role","relative_path","sha256")),
            identical(man$dataset_id,rep(id,3)),identical(man$file_role,roles),
            identical(man$relative_path,file.path(prefix,paths[1:3])),
            all(grepl("^[0-9a-f]{64}$",man$sha256)))
  mh <- hash(f[4])
  if (!is.null(marker)) {
    expected <- data.frame(protocol_version=version,dataset_id=id,manifest_sha256=mh,
                           feature_sha256=man$sha256[1],label_sha256=man$sha256[2])
    stopifnot(identical(read_table(marker),expected))
  }
  for (j in if (truth) 1:3 else c(1,3)) stopifnot(identical(hash(f[j]),man$sha256[j]))
  m <- yaml::read_yaml(f[3],eval.expr=FALSE)
  g <- m$generation
  if (!fixture) {
    for (a in c("dataset_id","scenario_id","repetition","K","n","p","composition"))
      stopifnot(identical(m[[a]],row[[a]]))
    stopifnot(identical(m$protocol_version,version),identical(m$rng,rng_record(plan,id)),
              isTRUE(abs(g$probability_ratio-max(g$mixing_proportions)/min(g$mixing_proportions))<1e-10),
              isTRUE(abs(g$count_ratio-max(unlist(g$cluster_counts))/min(unlist(g$cluster_counts)))<1e-10),
              identical(g$PiLow,row$PiLow),identical(g$requested_BarOmega,row$BarOmega))
  }
  n <- m$n; k <- m$K; p <- m$p
  pi <- g$mixing_proportions
  stopifnot(m$dataset_id==id,identical(m$transformation$labels_used,FALSE),
            all(c("R","MixSim","yaml","digest") %in% names(m$software)),
            isTRUE(g$overlap_tolerance==1e-6),isTRUE(abs(g$achieved_BarOmega-g$requested_BarOmega)<=1e-6),
            length(pi)==k,abs(sum(pi)-1)<1e-12,
            if (g$PiLow==1) all(abs(pi-1/k)<1e-12) else min(pi)>=.05 && max(pi)>min(pi),
            identical(names(g$cluster_counts),paste0("cluster_",seq_len(k))),
            sum(unlist(g$cluster_counts))==n,all(unlist(g$cluster_counts)>0))
  q <- switch(m$composition,C=p-1L,O=0L,E=(p-1L)%/%2L)
  cols <- c("numeric_1",if(q) paste0("categorical_",seq_len(q)),
            if(p-1L-q) paste0("ordinal_",seq_len(p-1L-q)))
  X <- read_table(f[1])
  schema <- m$transformation$features
  stopifnot(nrow(X)==n,identical(names(X),cols),identical(names(schema),cols),!anyNA(X))
  for (j in seq_along(cols)) {
    z <- schema[[j]]
    type <- sub("_.*","",cols[j])
    ord <- type=="ordinal"
    stopifnot(identical(z$type,type),identical(z$ordered,ord),identical(z$source_column,j))
    if (j==1L) {
      X[[j]] <- as.numeric(X[[j]])
      stopifnot(all(is.finite(X[[j]])),diff(range(X[[j]]))>0)
    } else {
      L <- if(ord) 8L else 4L
      lev <- paste0(if(ord) "ord_" else "cat_",seq_len(L))
      b <- z$boundaries
      stopifnot(identical(z$levels,lev),setequal(X[[j]],lev),length(b)==L+1L,
                b[1]==-Inf,b[L+1L]==Inf,all(diff(b)>0),diff(range(table(X[[j]])))<=1)
      X[[j]] <- factor(X[[j]],levels=lev,ordered=ord)
    }
  }
  out <- list(dataset_id=id,K=k,features=X,observation_id=seq_len(n),feature_sha256=man$sha256[1],
              label_sha256=man$sha256[2],manifest_sha256=mh,metadata=m)
  if (truth) {
    y <- read_table(f[2])
    stopifnot(identical(names(y),c("observation_id","true_cluster")),
              identical(y$observation_id,as.character(seq_len(n))),
              setequal(y$true_cluster,as.character(seq_len(k))))
    y[] <- lapply(y,as.integer)
    stopifnot(identical(tabulate(y$true_cluster,k),unname(unlist(g$cluster_counts))))
    out$labels <- y
  }
  out
}
read_fixture <- function(id,truth=FALSE)
  read_bundle(id,Sys.getenv("V1_FIXTURE_DIR", unset="v2/handoff/fixtures-v1/data/simulated"),truth=truth)
read_release <- function(id,plan,truth=FALSE,root="v2/output") {
  checked_row(id,plan)
  read_bundle(id,file.path(root,"data",id),plan,truth,file.path(root,"releases",paste0(id,".csv")))
}
