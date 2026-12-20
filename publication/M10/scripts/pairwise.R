# Partition stability only. Never read generating labels.
d <- normalizePath(dirname(sub("^--file=","",grep("^--file=",commandArgs(FALSE),value=TRUE))))
stopifnot(as.character(packageVersion("mclust"))=="6.1.3")
p <- read.csv(file.path(d,"partitions.csv"),colClasses="character")
stopifnot(nrow(p)==264L)
ari <- function(x,y) mclust::adjustedRandIndex(x,y)
decode <- function(s) as.integer(strsplit(s,"",fixed=TRUE)[[1]])
canon <- function(x) match(x,unique(x))
stopifnot(ari(c(1,1,2,2),c(2,2,1,1))==1,abs(ari(c(1,1,2,2),c(1,2,1,2))+.5)<1e-12)
out <- list(); ref <- list()
for (id in unique(p$dataset_id)) {
  block <- p[p$dataset_id==id,]
  pam <- decode(block$partition[block$method=="gower_pam"])
  for(m in c("huang","gower_kproto")) {
    x <- block[block$method==m,]
    stopifnot(identical(as.integer(x$initialization),1:5))
    a <- lapply(x$partition,decode)
    for(i in 1:5) {
      ref[[length(ref)+1L]] <- data.frame(dataset_id=id,method=m,initialization=i,ari_vs_pam=ari(a[[i]],pam))
      if(i<5) for(j in (i+1):5) {
        v <- ari(a[[i]],a[[j]])
        eq <- identical(canon(a[[i]]),canon(a[[j]]))
        stopifnot(is.finite(v),v>=-1,v<=1,eq==(abs(v-1)<1e-12))
        out[[length(out)+1L]] <- data.frame(dataset_id=id,method=m,first=i,second=j,ari=v,identical=eq)
      }
    }
  }
}
stopifnot(length(out)==480L,length(ref)==240L)
save_table <- function(x,f) {
  path <- file.path(d,f)
  stopifnot(!file.exists(path))
  write.csv(do.call(rbind,x),path,row.names=FALSE)
}
save_table(out,"pairwise.csv")
save_table(ref,"pam_agreement.csv")
cat("Verified two ARI fixtures. Scored 480 stability pairs and 240 PAM comparisons.\n")