# Serial diagnostic worker. No fitting functions are called.
source("R/benchmark_visualization.R")
ranking <- function(d) {
  x <- as.matrix(d)
  n <- nrow(x)
  stopifnot(all(is.finite(x)), all(x>=0), max(x)>0)
  diag(x) <- Inf
  ord <- vapply(seq_len(n),function(i) order(x[,i],method="radix"),integer(n))
  rank <- vapply(seq_len(n),function(i) order(ord[,i],method="radix"),integer(n))
  list(ord=ord,rank=rank,x=x)
}
lookup <- function(mat,idx) matrix(mat[cbind(c(idx),rep(seq_len(ncol(idx)),each=nrow(idx)))],nrow(idx))
score <- function(a,b,k) {
  n <- ncol(a$ord)
  stopifnot(k>=1,k==as.integer(k),2*k<n,ncol(b$ord)==n)
  A <- a$ord[seq_len(k),,drop=FALSE]
  B <- b$ord[seq_len(k),,drop=FALSE]
  r <- lookup(a$rank,B)
  s <- lookup(b$rank,A)
  P <- colMeans(s<=k)
  chance <- k/(n-1)
  I <- colSums(pmax(r-k,0))
  L <- colSums(pmax(s-k,0))
  scale <- 2/(k*(2*n-3*k-1))
  tie <- function(z) {
    v <- lookup(z$x,z$ord[k:(k+1),,drop=FALSE])
    v[1,]==v[2,]
  }
  stopifnot(all(P==colMeans(r<=k)),all(scale*I<=1+1e-12),all(scale*L<=1+1e-12))
  data.frame(observation_id=seq_len(n),preservation=P,error=1-P,adjusted=(P-chance)/(1-chance),
             intrusion=I,omission=L,trust=1-scale*I,continuity=1-scale*L,
             reference_tie=tie(a),map_tie=tie(b))
}
alternative <- function(x,unordered) {
  stopifnot(all(grepl("^(numeric|categorical|ordinal)_[0-9]+$",names(x))))
  parts <- lapply(x,function(v) {
    if(length(unique(v))<2) return(NULL)
    if(is.numeric(v)) return((dist(v)/diff(range(v)))^2)
    d <- dist(as.integer(v))
    if(is.ordered(v) && !unordered) (d/(nlevels(v)-1))^2 else { d[] <- as.numeric(d>0); d }
  })
  active <- Filter(Negate(is.null),parts)
  stopifnot(length(active)>0)
  sqrt(Reduce("+",active)/length(active))
}
safe <- function(v) if(any(is.finite(v))) mean(v[is.finite(v)]) else NA_real_
retention <- function(a,b,k,y) {
  A <- a$ord[seq_len(k),,drop=FALSE]
  same <- matrix(y[A],k)==matrix(rep(y,each=k),k)
  den <- colSums(same)
  num <- colSums(same & lookup(b$rank,A)<=k)
  data.frame(observation_id=seq_along(y),cluster=y,eligible=den,retained=num,
             retention=ifelse(den>0,num/den,NA_real_))
}
separation <- function(d,y) {
  same <- as.numeric(dist(y))==0
  W <- safe(d[same]); B <- safe(d[!same])
  data.frame(within=W,between=B,ratio=if(isTRUE(B>0)) W/B else NA_real_)
}
tests <- function() {
  x <- c(0,1,-1,4,9,16,25)
  a <- ranking(dist(x))
  b <- ranking(dist(x[c(1,3,2,4:7)]))
  stopifnot(a$ord[1,1]==2,all(score(a,a,2)$adjusted==1),all(score(a,a,2)$trust==1))
  z <- score(a,b,2)
  for(i in seq_along(x)) {
    A <- a$ord[1:2,i]; B <- b$ord[1:2,i]
    stopifnot(z$intrusion[i]==sum(a$rank[setdiff(B,A),i]-2),
              z$omission[i]==sum(b$rank[setdiff(A,B),i]-2),
              z$preservation[i]==length(intersect(A,B))/2)
  }
  stopifnot(any(z$intrusion>0),is.na(retention(a,b,2,c(1,rep(2,6)))$retention[1]),
            inherits(try(score(a,b,4),silent=TRUE),"try-error"))
  # Unequal rank errors on deliberately displaced points, checked both ways.
  moved <- ranking(dist(c(0,10,5,4,9,16,25)))
  z <- score(a,moved,2)
  reverse <- score(moved,a,2)
  stopifnot(any(z$intrusion!=z$omission),all(z$trust==reverse$continuity),
            all(z$continuity==reverse$trust),z$reference_tie[1]==FALSE,
            score(a,a,1)$reference_tie[1])
  perm <- c(5,1,2,7,3,6,4)
  restored <- x[perm][match(seq_along(x),perm)]
  stopifnot(all(score(a,ranking(dist(restored)),2)$preservation==1))
  sep <- separation(dist(c(0,1,4,5)),c(1,1,2,2))
  stopifnot(sep$within==1,sep$between==4,sep$ratio==.25)
  stopifnot(is.na(separation(dist(rep(1,4)),c(1,1,2,2))$ratio))
  for(n in c(100L,1000L)) {
    v <- data.frame(numeric_1=seq_len(n),categorical_1=factor(rep(1:4,length.out=n),levels=1:4),
                    ordinal_1=ordered(rep(1:8,length.out=n),levels=1:8))
    # Exercise only small synthetic distances here.
    v <- v[1:8,]
    ref <- benchmark_visual_gower(v,1:8)$distances
    stopifnot(abs(as.numeric(ref)[1]-(2/7+1)/3)<1e-12,
              abs(as.numeric(alternative(v,TRUE))[1]-sqrt((1/49+2)/3))<1e-12)
  }
  u <- combn(6,2,function(v) sum(v<=2)/2)
  stopifnot(abs(mean((u-2/6)/(1-2/6)))<1e-14)
  f <- data.frame(numeric_1=c(0,1),ordinal_1=ordered(c(1,2),levels=1:8))
  stopifnot(abs(as.numeric(alternative(f,FALSE))-sqrt(25/49))<1e-12,
            as.numeric(alternative(f,TRUE))==1)
}
tests()
args <- commandArgs(TRUE)
if(!length(args)) {cat("tests passed\n");quit()}
root <- args[1]; id <- args[2]
stopifnot(grepl("^v2_s[0-9]{3}_r[0-9]{2}$",id))
path <- file.path(root,id)
stopifnot(dir.create(path))
save_csv <- function(name,x) {
  dest <- file.path(path,paste0(name,".csv"))
  stopifnot(!file.exists(dest))
  write.csv(x,dest,row.names=FALSE)
}
read <- function(f) read.csv(file.path(root,"inputs",id,paste0(f,".csv")))
x <- read("features")
for(j in names(x)[-1]) {
  o <- startsWith(j,"ordinal_")
  x[[j]] <- factor(x[[j]],levels=if(o) paste0("ord_",1:8) else paste0("cat_",1:4),ordered=o)
}
n <- nrow(x); ids <- seq_len(n)
stopifnot(n %in% c(100,1000),names(x)[1]=="numeric_1",!anyNA(x))
refs <- list(gower=benchmark_visual_gower(x,ids)$distances,
             rms=alternative(x,FALSE),unordered=alternative(x,TRUE))
maps <- lapply(c("famd","umap"),function(m) {
  v <- read(m)
  stopifnot(all(v$dataset_id==id),all(v$method==m),identical(v$observation_id,ids))
  dist(v[,c("dim_1","dim_2")])
})
names(maps) <- c("famd","umap")
ks <- c(5,10,15,20,30,round(.05*(n-1)))
unsup <- sup <- groups <- list()
# Finish label-free measurements before reading labels.
for(g in names(refs)) {
  a <- ranking(refs[[g]])
  rr <- rank(as.numeric(refs[[g]]))
  for(m in names(maps)) {
    b <- ranking(maps[[m]])
    rho <- cor(rr,rank(as.numeric(maps[[m]])))
    stopifnot(is.finite(rho))
    points <- list()
    for(j in seq_along(ks)) {
      k <- ks[j]
      key <- data.frame(dataset_id=id,reference=g,method=m,condition=if(j==6)"relative" else "fixed",k=k)
      z <- score(a,b,k)
      points[[j]] <- data.frame(key[rep(1,n),],z)
      unsup[[length(unsup)+1]] <- data.frame(key,chance=k/(n-1),global=rho,
        as.data.frame(lapply(z[c("preservation","adjusted","trust","continuity","reference_tie","map_tie")],mean)))
    }
    save_csv(paste("points",g,m,sep="_"),do.call(rbind,points))
    rm(b,points)
  }
  rm(a,rr)
  gc()
}
save_csv("unsupervised",do.call(rbind,unsup))
labels <- read("labels")
stopifnot(identical(labels$observation_id,ids),!anyNA(labels$true_cluster))
y <- labels$true_cluster
for(g in names(refs)) {
  a <- ranking(refs[[g]])
  ref <- separation(refs[[g]],y)
  for(m in names(maps)) {
    b <- ranking(maps[[m]])
    emb <- separation(maps[[m]],y)
    points <- list()
    for(j in seq_along(ks)) {
      k <- ks[j]
      key <- data.frame(dataset_id=id,reference=g,method=m,condition=if(j==6)"relative" else "fixed",k=k)
      z <- retention(a,b,k,y)
      points[[j]] <- data.frame(key[rep(1,n),],z)
      tab <- do.call(rbind,lapply(split(z,z$cluster),function(q)
        data.frame(key,cluster=q$cluster[1],size=nrow(q),coverage=mean(is.finite(q$retention)),retention=safe(q$retention))))
      tab$smallest <- tab$size==min(tab$size)
      groups[[length(groups)+1]] <- tab
      sup[[length(sup)+1]] <- data.frame(key,coverage=mean(is.finite(z$retention)),
        macro=safe(tab$retention),minority=safe(tab$retention[tab$smallest]),
        ref_W=ref$within,ref_B=ref$between,ref_ratio=ref$ratio,map_W=emb$within,map_B=emb$between,
        map_ratio=emb$ratio,change=emb$ratio-ref$ratio)
    }
    save_csv(paste("labels",g,m,sep="_"),do.call(rbind,points))
    rm(b,points)
  }
  rm(a)
  print(gc())
}
save_csv("supervised",do.call(rbind,sup))
save_csv("clusters",do.call(rbind,groups))
