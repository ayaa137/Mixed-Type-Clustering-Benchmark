source("scripts/run_visual_v2_batch.R")
args <- commandArgs(TRUE)
out <- args[1]
a <- file.path(out,"..","VisualAnalysis-M73A","certified")
ctx <- visual_contract("../CanonicalProduction")
cfg <- visual_config(ctx)
sel <- read.csv(file.path(a,"selection.csv"))
J <- read.csv(file.path(a,"schedule.csv"))
truth <- read.csv(file.path(out,"reference.csv"))
stopifnot(nrow(truth)==48,nrow(J)==288)
gate <- function()stopifnot(!file.exists(file.path(out,"STOP")))
nearest <- function(d){
 m <- as.matrix(d)
 diag(m) <- Inf
 apply(m,2,function(z)order(z,seq_along(z),method="radix")[1:15])
}
normalize <- function(z){
 z <- sweep(z,2,colMeans(z))
 z/sqrt(sum(z*z))
}
# Direct maximum correlation over rotations and reflections
error2 <- function(z,w){
 u <- normalize(z);v <- normalize(w)
 h <- crossprod(u,v)
 r <- sqrt((h[1,1]+h[2,2])^2+(h[1,2]-h[2,1])^2)
 f <- sqrt((h[1,1]-h[2,2])^2+(h[1,2]+h[2,1])^2)
 2-2*max(r,f)
}
loadxy <- function(path,m){
 t <- read.csv(path)
 stopifnot(all(t$dataset_id==id),all(t$method==m),identical(t$observation_id,seq_len(n)))
 as.matrix(t[c("dim_1","dim_2")])
}
scores <- function(z){
 d <- dist(z)
 b <- nearest(d)
 overlap <- vapply(seq_len(n),function(i)sum(b[,i]%in%nn[,i]),0L)
 rho <- cor(as.numeric(g),as.numeric(d),method="spearman")
 den <- num <- integer(n)
 for(i in seq_len(n)){
  q <- nn[,i][y[nn[,i]]==y[i]]
  den[i] <- length(q)
  num[i] <- sum(q%in%b[,i])
 }
 retention <- num/den
 mm <- tapply(retention,y,mean,na.rm=TRUE)
 m <- mean(mm[names(sizes)[sizes==min(sizes)]],na.rm=TRUE)
 c(sum(overlap)/(15*n),rho,m,sum(den>0))
}
diff0 <- function(x,z){
 stopifnot(identical(is.na(unname(x)),is.na(unname(z))))
 max(abs(x-z),na.rm=TRUE)
}
results <- list()
for(id in sel$dataset_id){
 gate()
 input <- visual_input(ctx,id,"production")
 path <- file.path("../VisualProduction/production",id)
 visual_checkpoint(path,digest::digest(list(cfg,input$identity),algo="sha256"),input)
 n <- length(input$fit$observation_id)
 g <- benchmark_visual_gower(input$fit$features,input$fit$observation_id)$distances
 nn <- nearest(g)
 y <- visual_root(ctx$root,ctx$api$read_release(id,ctx$plan,TRUE))$labels$true_cluster
 sizes <- table(y)
 for(m in c("famd","umap")){
  base <- loadxy(file.path(path,paste0(m,".csv")),m)
  orig <- subset(truth,dataset_id==id & method==m)
  stopifnot(nrow(orig)==1,visual_hash(file.path(path,paste0(m,".csv")))==orig$hash)
  e0 <- diff0(scores(base),c(orig$local,orig$global_rank,orig$minority,round(n*orig$coverage)))
  stopifnot(e0<1e-10)
  jobs <- subset(J,dataset_id==id & method==m)
  for(i in seq_len(nrow(jobs))){
   gate()
   j <- jobs[i,]
   tag <- paste(m,j$seed,j$condition,sep="_")
   key <- paste(id,tag,sep="_")
   if(sel$certify[sel$dataset_id==id]){
    co <- file.path(a,id,paste0(tag,".csv"))
    res <- file.path(a,id,paste0(tag,".result.csv"))
   }else{
    folder <- file.path(out,"fits",key)
    co <- file.path(folder,"coordinates.csv")
    res <- file.path(folder,"result.csv")
    stopifnot(identical(readLines(file.path(folder,"seal")),c(visual_hash(co),visual_hash(res))))
   }
   t <- read.csv(res)
   stopifnot(nrow(t)==1,key==paste(t$dataset_id,t$method,t$seed,t$condition,sep="_"),
    identical(t$start,paste(as.integer(unlist(j[paste0("s",0:6)])),collapse=" ")),visual_hash(co)==t$coordinate_sha256)
   z <- loadxy(co,m)
   if(j$condition=="default")default <- z
   e <- diff0(scores(z),c(t$local,t$global_rank,t$minority,t$eligible))
   e2 <- max(abs(error2(z,base)-t$baseline_residual^2),abs(error2(z,default)-t$matched_residual^2))
   stopifnot(e<1e-10,e2<1e-10)
   results[[key]] <- data.frame(key,baseline_error=e0,score_error=e,squared_residual_error=e2)
  }
 }
 cat(id,length(results),sum(gc()[,2]),"\n")
}
stopifnot(length(results)==288,!file.exists(file.path(out,"independent.csv")))
write.csv(do.call(rbind,results),file.path(out,"independent.csv"),row.names=FALSE)
