# Part A only. Isolate the frozen worker so its heap can be released and measured.
args <- commandArgs(TRUE)
stopifnot(length(args)==2,args[2] %in% c("v2_s219_r01","v2_s001_r05","v2_s187_r07"))
worker <- new.env()
sys.source("scripts/visual_m6_diagnostics.R",envir=worker)
certify <- function() {
  x <- c(0,1,-1,4,9,16,25)
  y <- c(1,1,1,2,2,3,3)
  a <- ranking(dist(x))
  b <- ranking(dist(c(0,-1,1,4,8,15,26)))
  reject <- function(expr) inherits(try(expr,silent=TRUE),"try-error")
  stopifnot(reject(ranking(dist(rep(1,7)))),reject(ranking(dist(c(1,NA,3)))),
    reject(alternative(data.frame(numeric_1=rep(1,3)),FALSE)),
    reject(score(a,b,0)),reject(score(a,b,1.5)),reject(score(a,b,4)))
  d <- dist(c(0,0,1,2,3,4,5))
  stopifnot(all(score(ranking(d),ranking(d),1)$trust==1),
    is.na(separation(d,rep(1,7))$ratio),is.na(separation(d,1:7)$ratio))
  stopifnot(is.na(suppressWarnings(cor(rank(rep(0,6)),1:6))))
  # Non-monotone bijective label renaming preserves cluster membership.
  yp <- c(30,10,20)[y]
  stopifnot(identical(separation(dist(x),y),separation(dist(x),yp)),
            identical(retention(a,b,2,y)[,-2],retention(a,b,2,yp)[,-2]))
  # At the origin, -1 and +1 tie. Reverse only the reference tie preference.
  altered <- a
  for(i in 1:7) {
    altered$ord[,i] <- order(a$x[,i],-(1:7))
    altered$rank[,i] <- order(altered$ord[,i])
  }
  stopifnot(a$ord[1,1]==2,altered$ord[1,1]==3,score(a,b,1)$preservation[1]==1,
            score(altered,b,1)$preservation[1]==0)
  perm <- as.integer(c(4,3,5,7,6,1,2))
  # Explicit ID tie ordering after shuffling both axes, then restore canonical IDs.
  shuffle <- function(obj) {
    D <- obj$x[perm,perm]
    S <- vapply(1:7,function(i) perm[order(D[,i],perm)],integer(7))
    obj$ord <- S[,order(perm)]
    obj$rank <- apply(obj$ord,2,order)
    obj$x <- D[order(perm),order(perm)]
    obj
  }
  stopifnot(identical(score(shuffle(a),shuffle(b),1),score(a,b,1)),
            identical(retention(shuffle(a),shuffle(b),2,y[perm][order(perm)]),retention(a,b,2,y)))
  cat("PASS degenerate distances, label permutation, ties, order, invalid k\n")
}
environment(certify) <- worker
certify()
rm(worker,certify)
if(args[2]=="v2_s219_r01") local({
  source(file.path("..","CanonicalProduction","v2","plan.R"),local=TRUE)
  p <- build_plan()
  reg <- read.csv(file.path("..","CanonicalProduction","v2","config","streams.csv"))
  stopifnot(nrow(reg)==16800L,all(table(reg$dataset_id)==7L),!anyDuplicated(reg[state_cols]),
            all(table(p$datasets$scenario_id)==10L))
  for(k in names(reg)) stopifnot(all(reg[[k]]==p$streams[[k]]))
  cat("PASS RNG plan and registered substreams\n")
})
cat("RELEASED_MiB",sum(gc(full=TRUE)[,2]),"\n")
