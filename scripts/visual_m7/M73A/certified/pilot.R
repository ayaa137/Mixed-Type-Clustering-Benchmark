source("scripts/run_visual_v2_batch.R")
args <- commandArgs(TRUE)
out <- args[1]; id <- args[2]
read0 <- function(f) read.csv(file.path(out,paste0(f,".csv")))
gate <- function() stopifnot(!file.exists(file.path(out,"STOP")))
gate()
pick <- read0("selection")
stopifnot(id%in%pick$dataset_id[pick$certify])
jobs <- subset(read0("schedule"),dataset_id==id)
stopifnot(nrow(jobs)==12)
expected <- subset(read0("expected"),dataset_id==id)
dest <- file.path(out,id)
stopifnot(dir.create(dest))
ctx <- visual_contract("../CanonicalProduction")
cfg <- visual_config(ctx)
frozen <- jsonlite::read_json("docs/visual_m4_candidate.json")
actual <- jsonlite::fromJSON(jsonlite::toJSON(cfg,auto_unbox=TRUE,null="null"),simplifyVector=FALSE)
stopifnot(identical(actual,frozen[names(actual)]))
input <- visual_input(ctx,id,"production")
x <- input$fit
prodpath <- file.path("../VisualProduction/production",id)
key <- digest::digest(list(cfg,input$identity),algo="sha256")
visual_checkpoint(prodpath,key,input)
prov <- jsonlite::read_json(file.path(prodpath,"provenance.json"))
basef <- read.csv(file.path(prodpath,"fidelity.csv"))
diagcode <- readLines("scripts/visual_m6_diagnostics.R",warn=FALSE)
env <- new.env()
eval(parse(text=diagcode[2:(match("tests()",diagcode)-1)]),env)
env$tests()
g <- benchmark_visual_gower(x$features,x$observation_id)
ref <- env$ranking(g$distances)
n <- length(x$observation_id)
y <- visual_root(ctx$root,ctx$api$read_release(id,ctx$plan,TRUE))$labels
stopifnot(identical(y$observation_id,x$observation_id))
y <- as.integer(y$true_cluster)
small <- which(tabulate(y)==min(tabulate(y)))
normxy <- function(x) {z <- scale(x,center=TRUE,scale=FALSE); z/sqrt(sum(z^2))}
resid0 <- function(u,v) {
 a <- normxy(u); b <- normxy(v)
 s <- svd(crossprod(a,b))
 sqrt(sum((a%*%s$u%*%t(s$v)-b)^2))
}
same <- function(a,b) isTRUE(all.equal(as.numeric(a),as.numeric(b),tolerance=1e-10,scale=1))
A <- ref$ord[1:15,]
rr <- rank(as.numeric(g$distances))
evaluate <- function(z){
 D <- dist(z)
 b <- env$ranking(D)
 L <- mean(env$score(ref,b,15)$preservation)
 G <- cor(rr,rank(as.numeric(D)))
 t <- env$retention(ref,b,15,y)
 M <- env$safe(vapply(small,function(h)env$safe(t$retention[y==h]),numeric(1)))
 B <- b$ord[1:15,]
 verify <- vapply(seq_len(n),function(i){
  common <- intersect(A[,i],B[,i])
  c(length(common),sum(y[A[,i]]==y[i]),sum(y[common]==y[i]))
 },numeric(3))
 stopifnot(same(L,mean(verify[1,]/15)),all(verify[2,]==t$eligible),all(verify[3,]==t$retained),
 same(G,cor(as.numeric(g$distances),as.numeric(D),method="spearman")))
 prop <- verify[3,]/verify[2,]
 mm <- tapply(prop,y,function(v)mean(v[is.finite(v)]))
 stopifnot(same(M,env$safe(mm[as.character(small)])))
 data.frame(local=L,global_rank=G,minority=M,eligible=sum(t$eligible>0),
 small_n=sum(y%in%small),small_eligible=sum(y%in%small&t$eligible>0))
}
results <- list(); defaults <- list()
for(m in c("famd","umap")){
 base <- as.matrix(read.csv(file.path(prodpath,paste0(m,".csv")))[,4:5])
 theta <- .71
 Q <- matrix(c(cos(theta),sin(theta),-sin(theta),cos(theta)),2)
 for(rot in list(Q,Q%*%diag(c(-1,1)))) stopifnot(resid0(base,3*base%*%rot+2)<1e-10)
 subjobs <- subset(jobs,method==m)
 for(i in 0:nrow(subjobs)){
  gate()
  cfg1 <- cfg$settings
  seed <- 0L; cond <- "replay"; state <- input$identity$states[[m]]
  if(i>0){
   job <- subjobs[i,]
   seed <- job$seed; cond <- job$condition
   state <- as.integer(unlist(job[paste0("s",0:6)]))
   if(cond%in%c("nn5","nn30"))cfg1$umap$n_neighbors <- as.integer(sub("nn","",cond))
   if(cond%in%c("md01","md30"))cfg1$umap$min_dist <- if(cond=="md01") .01 else .30
  }
  delta <- names(which(!mapply(identical,cfg1$umap,cfg$settings$umap)))
  want <- if(startsWith(cond,"nn")) "n_neighbors" else if(startsWith(cond,"md")) "min_dist" else character()
  stopifnot(identical(as.character(delta),want),identical(cfg1$famd,cfg$settings$famd))
  tag <- paste(m,seed,cond,sep="_")
  cat(tag,"starting\n");flush(stdout())
  fit <- visual_fit(ctx$api,m,x,g,state,cfg1)
  path <- file.path(dest,paste0(tag,".csv"))
  stopifnot(!file.exists(path),identical(fit$xy$observation_id,x$observation_id))
  write.csv(data.frame(dataset_id=id,method=m,fit$xy),path,row.names=FALSE)
  hash <- visual_hash(path)
  if(i==0)stopifnot(hash==prov$coordinate_sha256[[m]],identical(fit$end_state,unlist(prov$end_states[[m]])))
  gate()
  z <- as.matrix(read.csv(path)[,4:5])
  sc <- evaluate(z)
  if(i==0){
   orig <- subset(basef,method==m)
   exp0 <- subset(expected,method==m)
   stopifnot(same(sc$local,orig$mean_preservation),same(sc$global_rank,orig$spearman),
    same(sc$minority,exp0$minority),same(sc$eligible/n,exp0$coverage))
  }
  if(cond=="default")defaults[[m]] <- list(seed=seed,state=state,z=z)
  if(i>0)stopifnot(identical(state,defaults[[m]]$state),seed==defaults[[m]]$seed)
  r <- data.frame(dataset_id=id,method=m,seed=seed,condition=cond,neighbors=cfg1$umap$n_neighbors,
   min_dist=cfg1$umap$min_dist,start=paste(state,collapse=" "),end=paste(fit$end_state,collapse=" "),
   coordinate_sha256=hash,fit_seconds=fit$elapsed,sc,baseline_residual=resid0(z,base),
   matched_residual=if(i>0)resid0(z,defaults[[m]]$z) else NA_real_,heap_mib=sum(gc()[,2]))
  results[[tag]] <- r
  write.csv(r,file.path(dest,paste0(tag,".result.csv")),row.names=FALSE)
 }
}
gate()
visual_checkpoint(prodpath,key,input)
stopifnot(identical(input$identity,visual_input(ctx,id,"production")$identity))
write.csv(do.call(rbind,results),file.path(dest,"scores.csv"),row.names=FALSE)
