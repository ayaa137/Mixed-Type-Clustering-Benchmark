args <- commandArgs(TRUE)
out <- args[1]
root <- file.path("../CanonicalProduction","v2","config")
D <- read.csv(file.path(root,"datasets.csv"))
S <- read.csv(file.path(root,"streams.csv"))
pick <- do.call(rbind,lapply(0:23,function(i){
 a <- i%/%12; b <- i%/%6%%2; c0 <- i%/%2%%3; d <- i%%2
 x <- subset(D,n==c(100,1000)[a+1]&p==c(3,9)[b+1]&composition==c("C","O","E")[c0+1]&K==c(3,8)[d+1]&
 BarOmega==c(.01,.03,.05,.075,.1)[1+(a+b+2*c0+2*d)%%5]&PiLow==c(.05,1)[1+(a+b+c0)%%2]&repetition==1+(7*i)%%10)
 stopifnot(nrow(x)==1)
 data.frame(index=i,x,certify=i%in%c(0,7,17,19))
}))
stopifnot(all(table(pick$PiLow)==12),all(table(pick$PiLow,pick$BarOmega)%in%c(2,3)),
 all(with(subset(pick,certify),table(n,p))==1),all(with(pick,table(n,p,composition,K))==1))
cols <- paste0("s",0:6)
state <- as.integer(unlist(subset(S,dataset_id=="v2_s240_r10"&stage=="mixture")[cols]))
jobs <- list()
for(id in pick$dataset_id) for(method in c("famd","umap")) for(seed in 1:2){
 state <- parallel::nextRNGStream(state)
 jobs[[length(jobs)+1]] <- data.frame(dataset_id=id,method,seed,as.data.frame(as.list(setNames(state,cols))))
}
J <- do.call(rbind,jobs)
stopifnot(nrow(J)==96,!anyDuplicated(rbind(S[cols],J[cols])))
for(f in c("selection","states","schedule"))stopifnot(!file.exists(file.path(out,paste0(f,".csv"))))
write.csv(pick,file.path(out,"selection.csv"),row.names=FALSE)
write.csv(J,file.path(out,"states.csv"),row.names=FALSE)
L <- do.call(rbind,lapply(seq_len(nrow(J)),function(i){
 z <- J[i,]
 data.frame(z[rep(1,if(z$method=="famd") 1 else 5),],condition=if(z$method=="famd") "default" else c("default","nn5","nn30","md01","md30"),row.names=NULL)
}))
stopifnot(nrow(L)==288)
write.csv(L,file.path(out,"schedule.csv"),row.names=FALSE)
print(subset(pick,certify))
