source("v2/runner.R")
fails <- function(expr) stopifnot(inherits(try(force(expr),silent=TRUE),"try-error"))
p <- check_plan()
s <- p$scenarios; d <- p$datasets
fac <- c("K","n","p","composition","BarOmega","PiLow")
stopifnot(nrow(s)==240L,!anyDuplicated(s[fac]),all(do.call(table,s[fac])==1),
          nrow(d)==2400L,!anyDuplicated(d$dataset_id),all(table(d$scenario_id)==10L),
          nrow(p$clustering)==7200L,nrow(p$embeddings)==4800L,
          !anyDuplicated(c(p$clustering$run_id,p$embeddings$run_id)),
          identical(d$repetition,rep(1:10,240)),nrow(p$pilot)==10L,
          all(p$clustering$rng_stage[p$clustering$method=="gower_pam"]=="deterministic"))
for (a in fac) stopifnot(setequal(p$pilot[[a]],s[[a]]))
old <- read.csv("../config/benchmark_run_plan.csv")
stopifnot(!any(d$dataset_id %in% old$dataset_id),!any(s$scenario_id %in% old$scenario_id))
stopifnot(nrow(p$streams)==16800L,!anyDuplicated(p$streams[state_cols]),
          identical(p$streams,build_plan()$streams))
seed <- state_for(p,d$dataset_id[1],"mixture")
stopifnot(identical(parallel::nextRNGStream(seed),state_for(p,d$dataset_id[2],"mixture")))
for (j in 2:7) {
  seed <- parallel::nextRNGSubStream(seed)
  stopifnot(identical(seed,state_for(p,d$dataset_id[1],stages[j])))
}
set.seed(419)
saved <- .Random.seed
u <- with_state(seed,runif(6))
stopifnot(identical(saved,.Random.seed),identical(u,with_state(seed,runif(6))))
fails(gate("pilot"));fails(gate("full"))
if (!dir.exists(Sys.getenv("V1_FIXTURE_DIR", unset="v2/handoff/fixtures-v1/data/simulated"))) stop("Set V1_FIXTURE_DIR to the protected V1 fixture directory.")
for (id in c("bench_s021_r01","bench_s022_r01")) {
  x <- read_fixture(id,TRUE)
  stopifnot(nrow(x$features)==100L,is.ordered(x$features$ordinal_1),
            !is.ordered(x$features$categorical_1),is.null(read_fixture(id)$labels))
}
cat("PASS registry, coverage, states, gate and V1 fixtures\n")
scratch <- function() {
  path <- tempfile("fixture-")
  stopifnot(dir.create(path))
  context(sandbox=path)
}
a <- scratch(); b <- scratch()
ids <- c("v2_s001_r01","v2_s026_r01")
fails(context(sandbox="data/simulated"))
fails(task(a,"bench_s021_r01","generate"))
fails(task(a,"../data","generate"))
fails(batch(a,rep(ids,2),"generate"))
stopifnot(all(a$plan$datasets$n[!a$plan$datasets$pilot]==80L),!identical(a$plan$streams,p$streams))
batch(a,ids,"generate")
batch(b,rev(ids),"generate",2L)
for(id in ids) {
  x <- read_release(id,a$plan,TRUE,a$root)
  y <- read_release(id,b$plan,TRUE,b$root)
  stopifnot(identical(x,y),length(x$observation_id)==80L)
}
cat("PASS isolated generation, reversed PSOCK order and publication\n")
z <- batch(a,ids,"fit")
w <- batch(b,rev(ids),"fit",2L)
stable <- function(x) {
  x <- x[order(x$dataset_id,x$method),setdiff(names(x),"runtime_seconds")]
  rownames(x) <- NULL
  x
}
stopifnot(identical(stable(z),stable(w)))
paths <- list.files(a$root,recursive=TRUE,full.names=TRUE)
before <- file.info(paths)$mtime
batch(a,rev(ids),"generate")
stopifnot(identical(batch(a,ids,"fit"),z),identical(batch(a,ids,"verify"),z),
          identical(before,file.info(paths)$mtime))
id <- ids[1]
# Simulate interruption after one method and before a release marker.
missing <- file.path(b$root,"results",paste0(id,"__gower_pam"))
stopifnot(file.rename(missing,paste0(missing,".held")))
marker <- file.path(b$root,"releases",paste0(id,".csv"))
stopifnot(file.rename(marker,paste0(marker,".held")))
suppressWarnings(fails(read_release(id,b$plan,TRUE,b$root)))
release(b,id)
stopifnot(identical(stable(batch(b,ids,"fit")),stable(z)))
cat("PASS 3 methods, independent ARI checks, serial/parallel results, resume\n")
dest <- file.path(a$root,"data",id)
bad <- file.path(dest,"features.csv")
cat("bad",file=bad,append=TRUE)
fails(release(a,id))
fails(numerical(a,id))
fails(publish(dest,function(x) NULL))
dir <- file.path(b$root,"data",id)
tamper <- function(role,edit) {
  f <- file.path(dir,files_v2[role]); man <- file.path(dir,"manifest.csv")
  original <- readBin(f,"raw",file.size(f)); rawman <- readBin(man,"raw",file.size(man))
  on.exit({writeBin(original,f);writeBin(rawman,man)})
  edit(f)
  m <- read_table(man);m$sha256[role] <- hash(f);write_csv(m,man)
  fails(read_bundle(id,dir,b$plan,TRUE))
}
tamper(1,function(f) {x <- read_table(f);x[1,2] <- "cat_9";write_csv(x,f)})
tamper(2,function(f) {x <- read_table(f);x[1,1] <- "2";write_csv(x,f)})
tamper(3,function(f) {x <- yaml::read_yaml(f);x$generation$PiLow <- 1;yaml::write_yaml(x,f,precision=17)})
tamper(3,function(f) {x <- yaml::read_yaml(f);x$rng$states$umap[2] <- 0L;yaml::write_yaml(x,f,precision=17)})
cat("bad",file=file.path(b$root,"results",paste0(id,"__huang"),"assignments.csv"),append=TRUE)
fails(numerical(b,id))
cat("PASS tamper rejection, alignment, metadata, V1 protection and checkpoints\n")
