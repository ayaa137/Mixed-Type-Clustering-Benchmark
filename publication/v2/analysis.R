source("../R/full_benchmark_summary.R")
report_v2 <- function(z,plan,out,reused=0L) {
  stopifnot(nrow(z)==7200L,!anyDuplicated(z[c("dataset_id","method")]),
            setequal(paste(z$dataset_id,z$method,sep="__"),plan$clustering$run_id),
            all(z$status=="success"),all(is.finite(z$ari)),all(is.finite(z$runtime_seconds)))
  runs <- merge(plan$datasets,z,by="dataset_id",sort=TRUE)
  hashes <- unique(runs[c("dataset_id","feature_sha256","label_sha256","manifest_sha256")])
  stopifnot(nrow(hashes)==2400L,!anyDuplicated(hashes$feature_sha256))
  state <- data.frame(dataset_id=hashes$dataset_id,generation_status="complete",clustering="complete",
                      evaluation_status="complete",invalid_artifacts=0,missing_artifacts=0,
                      hash_failures=0,alignment_failures=0)
  for (m in methods_v2) state[[paste0(m,"_status")]] <- "success"
  summary_data <- summarize_full_benchmark(list(metrics=runs,state=state,reused=reused))
  stopifnot(dir.create(out))
  for (nm in names(summary_data)) write_csv(summary_data[[nm]],file.path(out,paste0(nm,".csv")))
  write_csv(hashes,file.path(out,"integration_keys.csv"))
  write_csv(state,file.path(out,"checkpoint.csv"))
  # Paired deficit relative to the strongest alternative on the same observations.
  runs$gap_to_best <- ave(runs$ari,runs$dataset_id,FUN=max)-runs$ari
  runs$poor <- runs$ari<.10
  write_csv(runs[runs$poor,],file.path(out,"low_ari_cases.csv"))
  group_stats <- function(keys) {
    groups <- split(runs,do.call(interaction,c(runs[keys],list(drop=TRUE))))
    do.call(rbind,lapply(groups,function(v)
      cbind(v[1,keys,drop=FALSE],datasets=nrow(v),mean_ari=mean(v$ari),sd_ari=sd(v$ari),
            p10_ari=unname(quantile(v$ari,.1)),median_ari=median(v$ari),iqr=IQR(v$ari),
            poor_rate=mean(v$poor),nonpositive_rate=mean(v$ari<=0),
            mean_paired_deficit=mean(v$gap_to_best),mean_seconds=mean(v$runtime_seconds),
            p95_seconds=unname(quantile(v$runtime_seconds,.95)),warnings=sum(nzchar(v$warnings)))))
  }
  overall <- group_stats("method")
  write_csv(overall,file.path(out,"robustness.csv"))
  axes <- c("K","n","p","composition","BarOmega","PiLow")
  for (pair in combn(axes,2,simplify=FALSE))
    write_csv(group_stats(c("method",pair)),file.path(out,paste0("interaction_",paste(pair,collapse="_"),".csv")))
  runs$ratio_band <- cut(runs$count_ratio,c(1,2,4,8,Inf),include.lowest=TRUE)
  write_csv(group_stats(c("method","K","ratio_band")),file.path(out,"realized_imbalance.csv"))
  cells <- group_stats(c("method","scenario_id",axes))
  write_csv(cells[order(-cells$mean_paired_deficit),],file.path(out,"weaknesses.csv"))
  source("v2/figures.R",local=TRUE)
  weakest <- vapply(methods_v2,function(m) {
    a <- cells[cells$method==m,]
    v <- a[which.max(a$mean_paired_deficit),]
    o <- overall[overall$method==m,]
    sprintf("- %s averaged %.3f ARI (SD %.3f), with %.1f%% below 0.10 and mean time %.2f s. Largest mean gap to the best fit was %.3f in %s (K=%d, n=%d, p=%d, %s, overlap %.3f, PiLow %.2f).",
      m,o$mean_ari,o$sd_ari,100*o$poor_rate,o$mean_seconds,v$mean_paired_deficit,
      v$scenario_id,v$K,v$n,v$p,v$composition,v$BarOmega,v$PiLow)
  },"")
  writeLines(c("# Numerical benchmark V2",paste("Protocol",version),
    "## Method","Each of 240 factorial cells has ten independent datasets. All three methods use the same observations and known K. ARI uses truth only after fitting. Differences are paired by dataset.",
    "## Results",weakest,
    sprintf("%d method runs had warnings. %d k-prototypes fits did not report convergence.",
      sum(nzchar(z$warnings)),sum(!z$converged,na.rm=TRUE)),
    "See pairwise_ari_difference_summary.csv for within-dataset contrasts, interaction tables for two-factor patterns and weaknesses.csv for scenario-level gaps.",
    "## Limitations","ARI below 0.10 is a descriptive screening threshold. A gap to the best observed fit is descriptive and subject to selection. Ten repetitions limit precision. Overlap describes the continuous mixture. Realized imbalance is observational. Concurrent wall times depend on hardware and contention.",
    "## Reproduction","Use the archived protocol, plan, R environment and launch command in the worktree. Check integration_keys.csv before pairing any visual results.",
    paste("Stream plan SHA-256",hash("v2/config/streams.csv"))),file.path(out,"REPORT.md"))
  writeLines(capture.output(sessionInfo()),file.path(out,"session.txt"))
  paths <- list.files(out,recursive=TRUE)
  write_csv(data.frame(path=paths,sha256=unname(vapply(file.path(out,paths),hash,""))),
            file.path(out,"report_hashes.csv"))
}
