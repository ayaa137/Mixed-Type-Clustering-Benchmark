# Fitting integration suite for the two pinned RC1 fixtures only.
if (!identical(Sys.getenv("VISUAL_FIXTURE_FITS"), "approved"))
  stop("Explicit VISUAL_FIXTURE_FITS approval required")
# Rscript --vanilla tests/visual_evaluation/integration/test_visual_v2.R HANDOFF
source("scripts/run_visual_v2_batch.R")
ctx <- visual_contract(commandArgs(TRUE)[1])
ids <- names(visual_fixtures)
out <- tempfile("interface-only-")
reject <- function(expr) stopifnot(inherits(try(force(expr),silent=TRUE),"try-error"))
reject(visual_batch(ctx,out,"production"))
reject(visual_batch(ctx,out,"production",ids,approved=TRUE))
reject(visual_batch(ctx,out,"pilot",ids))
empty <- ctx
empty$root <- tempfile()
missing <- visual_batch(empty,out,"pilot")
stopifnot(nrow(missing)==10L,all(missing$status=="missing_release"))
reject(visual_input(empty,missing$dataset_id[1],"pilot"))
# A marker with a false manifest hash must fail before artifact parsing.
test_id <- missing$dataset_id[1]
marker <- visual_marker(empty,test_id)
folder <- file.path(empty$root,"v2/output/data",test_id)
stopifnot(dir.create(dirname(marker),recursive=TRUE),dir.create(folder,recursive=TRUE))
writeLines("invalid",file.path(folder,"manifest.csv"))
write.csv(data.frame(protocol_version=ctx$api$version,dataset_id=test_id,
                     manifest_sha256=strrep("0",64)),marker,row.names=FALSE)
failure <- visual_batch(empty,out,"pilot",test_id)
stopifnot(failure$status=="failed",failure$error=="Manifest digest mismatch")
cat("PASS missing markers and scope isolation\n")

# Use fresh disposable copies to test reader failures without changing supplied bytes.
negative <- function(role,change,repin=FALSE) {
  id <- ids[1]
  path <- "v2/handoff/fixtures-v1/data/simulated"
  dir <- tempfile()
  stopifnot(dir.create(dir))
  files <- list.files(file.path(ctx$root,path),pattern=paste0("^",id),full.names=TRUE)
  stopifnot(length(files)==4L,all(file.copy(files,dir)))
  f <- file.path(dir,paste0(id,"_",role))
  writeLines(change(readLines(f)),f)
  if (repin) {
    manifest <- file.path(dir,paste0(id,"_manifest.csv"))
    m <- ctx$api$read_table(manifest)
    m$sha256[basename(m$relative_path)==basename(f)] <- visual_hash(f)
    ctx$api$write_csv(m,manifest)
  }
  reject(ctx$api$read_bundle(id,dir,truth=TRUE))
}
for (f in c("features.csv","labels.csv","metadata.yml","manifest.csv"))
  negative(f,function(x)c(x,"bad"))
negative("labels.csv",function(x) {x[2] <- x[3]; x},TRUE)
negative("features.csv",function(x) sub("numeric_1","true_cluster",x),TRUE)
negative("features.csv",function(x) gsub("ord_8","ord_7",x),TRUE)
negative("features.csv",function(x) x[-2],TRUE)
cat("PASS four corrupted files, ID, schema, levels and dimensions\n")

inputs <- lapply(ids,function(id) visual_input(ctx,id,"fixture"))
for (a in inputs) {
  stopifnot(identical(a$fit$observation_id,1:100),sum(sapply(a$fit$features,is.ordered))==4L,
            !any(c("labels","metadata") %in% names(a$fit)))
}
# Exercise the exact stream transition and detect hidden scalar reseeding.
a <- inputs[[1]]
g <- benchmark_visual_gower(a$fit$features,a$fit$observation_id)
settings <- visual_settings()
set.seed(774)
before <- .Random.seed
u <- function(state) visual_fit(ctx$api,"umap",a$fit,g,state,settings)
first <- u(a$identity$states$umap)
second <- u(a$identity$states$umap)
other <- u(inputs[[2]]$identity$states$umap)
stopifnot(identical(first$xy,second$xy),identical(first$end_state,second$end_state),
          !identical(first$xy,other$xy),first$end_state[1]==10407L,
          identical(before,.Random.seed))
cat("PASS same stream, alternate stream, caller RNG restoration\n")

one <- visual_batch(ctx,out,"fixture",ids[1])
two <- visual_batch(ctx,out,"fixture")
print(one);print(two)
stopifnot(one$status=="success",identical(two$status,c("resumed","success")))
out2 <- tempfile()
rev_run <- visual_batch(ctx,out2,"fixture",rev(ids))
stopifnot(all(rev_run$status=="success"))
for (id in ids) {
  d <- file.path(out,"fixture",id)
  for (f in visual_files[1:3])
    stopifnot(visual_hash(file.path(d,f))==visual_hash(file.path(out2,"fixture",id,f)))
  meta <- jsonlite::read_json(file.path(d,"provenance.json"))
  print(meta[c("fit_seconds","peak_R_heap_MiB")])
  # Independently call the original uncached fidelity path on the same fit.
  input <- inputs[[match(id,ids)]]
  fit <- visual_evaluate(ctx,input,settings)
  x <- input$fit
  x$metadata <- list(scenario=input$scenario)
  saved <- list(dataset_id=id,observation_id=x$observation_id,coordinates=fit$coords,
                provenance=list(feature_sha256=x$feature_sha256),
                famd_inertia_percent=fit$inertia)
  stopifnot(identical(summarize_visual_fidelity(x,saved)$summary,fit$scores))
}
cat("PASS partial resume, reverse order, exact CSV hashes and uncached parity\n")

d <- file.path(out,"fixture",ids[1])
old <- visual_hash(file.path(d,"SUCCESS"))
changed <- ctx
changed$config[1] <- "changed"
stopifnot(visual_batch(changed,out,"fixture",ids[1])$status=="failed")
reject(visual_publish(d,"wrong",NULL,NULL,NULL,NULL,NULL,NULL))
stopifnot(identical(old,visual_hash(file.path(d,"SUCCESS"))))
cat("broken",file=file.path(d,"famd.csv"),append=TRUE)
stopifnot(visual_batch(ctx,out,"fixture",ids[1])$status=="failed")
partial <- tempfile()
stopifnot(dir.create(file.path(partial,"fixture",ids[1]),recursive=TRUE))
stopifnot(visual_batch(ctx,partial,"fixture",ids[1])$status=="failed")
cat("PASS changed configuration, overwrite, corruption and incomplete output rejection\n")
