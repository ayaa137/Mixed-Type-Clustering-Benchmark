version <- "2.0.0-rc1"
master <- 17122026L
kinds <- c("L'Ecuyer-CMRG", "Inversion", "Rejection")
stages <- c("mixture", "sampling", "shuffle", "huang", "gower_kproto", "famd", "umap")
methods_v2 <- c("huang","gower_kproto","gower_pam")
state_cols <- paste0("s",0:6)
build_plan <- function() {
  s <- expand.grid(PiLow=c(.05,1), BarOmega=c(.01,.03,.05,.075,.10),
                   composition=c("C","O","E"), p=c(3L,9L), n=c(100L,1000L),
                   K=c(3L,8L), KEEP.OUT.ATTRS=FALSE, stringsAsFactors=FALSE)
  s <- data.frame(scenario_id=sprintf("v2_s%03d",seq_len(nrow(s))),
                  s[c("K","n","p","composition","BarOmega","PiLow")],
                  numeric_variables=1L, repetitions=10L)
  s$nominal_variables <- as.integer((s$p-1L)*c(C=1,O=0,E=.5)[s$composition])
  s$ordinal_variables <- s$p-1L-s$nominal_variables
  d <- s[rep(seq_len(nrow(s)),each=10L),1:7]
  d$repetition <- rep(1:10,nrow(s))
  d <- data.frame(dataset_id=sprintf("%s_r%02d",d$scenario_id,d$repetition),d,row.names=NULL)
  d$stream_index <- seq_len(nrow(d))
  # Two complementary configurations per overlap; each balance at every overlap.
  d$pilot <- with(d,repetition==1 & {
    j <- match(BarOmega,unique(BarOmega))
    low <- PiLow==.05
    (K==8)==xor(low,j %% 2L==0L) &
    (n==1000)==xor(low,j %in% c(2,3)) &
    (p==9)==xor(low,j %in% c(3,4)) &
    composition==c("C","O","E")[(j-1L+as.integer(low))%%3L+1L]
  })
  old <- RNGkind()
  saved <- get0(".Random.seed",.GlobalEnv,inherits=FALSE)
  on.exit({
    do.call(RNGkind,as.list(old))
    if (is.null(saved)) rm(".Random.seed",envir=.GlobalEnv) else assign(".Random.seed",saved,.GlobalEnv)
  })
  do.call(RNGkind,as.list(kinds))
  set.seed(master)
  stream <- .Random.seed
  states <- matrix(0L,nrow(d)*length(stages),7L,dimnames=list(NULL,state_cols))
  for (i in seq_len(nrow(d))) {
    sub <- stream
    for (j in seq_along(stages)) {
      states[(i-1L)*length(stages)+j,] <- sub
      sub <- parallel::nextRNGSubStream(sub)
    }
    stream <- parallel::nextRNGStream(stream)
  }
  stopifnot(!anyNA(states),!anyDuplicated(as.data.frame(states)))
  rng <- data.frame(dataset_id=rep(d$dataset_id,each=7L),stage=stages,
                    substream=0:6,states)
  jobs <- function(m) {
    x <- data.frame(dataset_id=rep(d$dataset_id,each=length(m)),method=m)
    x$run_id <- paste(x$dataset_id,x$method,sep="__")
    x$rng_stage <- ifelse(x$method=="gower_pam","deterministic",x$method)
    x
  }
  list(scenarios=s,datasets=d,clustering=jobs(methods_v2),embeddings=jobs(c("famd","umap")),
       streams=rng,pilot=d[d$pilot,])
}
hash <- function(path) digest::digest(file=path,algo="sha256")
write_csv <- function(x,path) {
  con <- file(path,"wb")
  on.exit(close(con))
  write.table(x,con,sep=",",row.names=FALSE,col.names=TRUE,qmethod="double",eol="\n")
}
check_plan <- function(create=FALSE) {
  plan <- build_plan()
  for (name in names(plan)) {
    f <- file.path("v2/config",paste0(name,".csv"))
    tmp <- tempfile()
    write_csv(plan[[name]],tmp)
    if (create && !file.exists(f)) stopifnot(file.copy(tmp,f,overwrite=FALSE))
    if (!file.exists(f) || hash(f)!=hash(tmp)) stop("Plan drift: ",f)
    unlink(tmp)
  }
  plan
}
state_for <- function(plan,id,stage) {
  i <- match(id,plan$datasets$dataset_id)
  j <- match(stage,stages)
  stopifnot(length(i)==1L,length(j)==1L,!is.na(i),!is.na(j))
  as.integer(plan$streams[(i-1L)*7L+j,state_cols])
}
with_state <- function(state,expr) {
  stopifnot(is.integer(state),length(state)==7L,!anyNA(state),state[1]==10407L)
  old <- RNGkind()
  saved <- get0(".Random.seed",.GlobalEnv,inherits=FALSE)
  on.exit({
    do.call(RNGkind,as.list(old))
    if (is.null(saved)) rm(".Random.seed",envir=.GlobalEnv) else assign(".Random.seed",saved,.GlobalEnv)
  })
  do.call(RNGkind,as.list(kinds))
  assign(".Random.seed",state,.GlobalEnv)
  force(expr)
}
if (sys.nframe()==0L) {
  dir.create("v2/config",showWarnings=FALSE)
  print(vapply(check_plan(TRUE),nrow,integer(1)))
}
