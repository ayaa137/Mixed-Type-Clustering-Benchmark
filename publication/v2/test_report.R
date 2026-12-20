# Artificial metric vectors test report layout and joins only. No dataset generation.
source("v2/runner.R")
source("v2/analysis.R")
p <- check_plan()
z <- p$clustering[c("dataset_id","method")]
j <- match(z$dataset_id,p$datasets$dataset_id)
z$ari <- .4+.45*sin(seq_len(nrow(z)))
z$runtime_seconds <- 1+j%%17
z$count_ratio <- 1+j%%11
z$warnings <- ""
z$converged <- TRUE
z$status <- "success"
z$feature_sha256 <- z$label_sha256 <- z$manifest_sha256 <- sprintf("%064d",j)
out <- tempfile("report-fixture-")
report_v2(z,p,out)
stopifnot(length(list.files(file.path(out,"figures"),pattern="png$"))==10L,
          nrow(read.csv(file.path(out,"integration_keys.csv")))==2400L)
cat("PASS temporary reporting fixture\n")
