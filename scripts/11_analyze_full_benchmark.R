# Run from the repository root. Reads saved metrics and writes final tables/figures.
suppressPackageStartupMessages(library(ggplot2))

methods <- c("huang", "gower_kproto", "gower_pam")
method_labels <- c(huang = "Huang k-prototypes", gower_kproto = "Gower k-prototypes",
                   gower_pam = "Gower + PAM")
method_colors <- setNames(c("#B34A00", "#0069A8", "#008267"), methods)
factor_levels <- list(K = c("3", "8"), n = c("100", "1000"), p = c("3", "9"),
                      composition = c("C", "O", "E"), BarOmega = c("0.01", "0.1"),
                      PiLow = c("0.05", "1"))
axes <- names(factor_levels)
id_columns <- c("scenario_id", "dataset_id", "repetition", "generation_seed", axes)
results_dir <- "results/final_numerical"
figures_dir <- "figures/final_numerical"

read_saved <- function(name, colClasses = NA) {
  read.csv(file.path("results/metrics", paste0("full_benchmark_", name, ".csv")),
           colClasses = colClasses)
}
runs <- read_saved("run_summary")
saved_methods <- read_saved("method_summary")
saved_factors <- read_saved("factor_summary", c(level = "character"))
saved_scenarios <- read_saved("scenario_summary")
repetitions <- unique(runs[id_columns])
definitions <- unique(runs[c("scenario_id", axes)])
stopifnot(
  nrow(runs) == 2880L, nrow(repetitions) == 960L, nrow(definitions) == 96L,
  !anyNA(runs[c(id_columns, "method", "ari", "runtime_seconds", "status")]),
  !anyDuplicated(repetitions$dataset_id), !anyDuplicated(repetitions$generation_seed),
  !anyDuplicated(definitions$scenario_id), !anyDuplicated(definitions[axes]),
  !anyDuplicated(runs[c("dataset_id", "method")]),
  setequal(runs$method, methods), all(table(runs$method) == 960L),
  all(table(runs$dataset_id) == 3L), all(table(repetitions$scenario_id) == 10L),
  all(vapply(split(repetitions$repetition, repetitions$scenario_id),
             function(x) identical(sort(x), 1:10), logical(1))),
  all(runs$status == "success"), all(is.finite(runs$ari) & abs(runs$ari) <= 1),
  all(is.finite(runs$runtime_seconds) & runs$runtime_seconds >= 0),
  all(vapply(axes, function(axis) setequal(as.character(runs[[axis]]), factor_levels[[axis]]),
             logical(1)))
)

ari_stats <- function(values) {
  quartiles <- quantile(values, c(.25, .75), type = 7, names = FALSE)
  data.frame(mean_ari = mean(values), sd_ari = sd(values), median_ari = median(values),
             q1_ari = quartiles[1L], q3_ari = quartiles[2L],
             min_ari = min(values), max_ari = max(values))
}

runtime_stats <- function(seconds) {
  data.frame(mean_runtime = mean(seconds), median_runtime = median(seconds),
             sd_runtime = sd(seconds))
}

check_saved_summary <- function(recomputed, saved, keys, columns) {
  key <- function(x) do.call(paste, c(x[keys], sep = "|"))
  index <- match(key(recomputed), key(saved))
  stopifnot(nrow(recomputed) == nrow(saved), !anyDuplicated(key(saved)), !anyNA(index))
  expected <- saved[index, columns, drop = FALSE]
  actual <- recomputed[columns]
  rownames(expected) <- rownames(actual) <- NULL
  if (!isTRUE(all.equal(actual, expected, tolerance = 1e-13))) {
    stop("Recomputed statistics differ from the saved summary keyed by ",
         paste(keys, collapse = ", "), ".", call. = FALSE)
  }
}

method_comparison <- do.call(rbind, lapply(methods, function(method) {
  rows <- runs[runs$method == method, ]
  cbind(data.frame(method = method, n_success = nrow(rows)),
        ari_stats(rows$ari), runtime_stats(rows$runtime_seconds))
}))
method_check_cols <- c("n_success", "mean_ari", "sd_ari", "median_ari", "min_ari", "max_ari",
                       "mean_runtime", "median_runtime", "sd_runtime")
stopifnot(all(saved_methods$n_failure == 0L))
check_saved_summary(method_comparison, saved_methods, "method", method_check_cols)

factor_stats <- do.call(rbind, lapply(axes, function(axis) {
  do.call(rbind, lapply(factor_levels[[axis]], function(level) {
    do.call(rbind, lapply(methods, function(method) {
      rows <- runs[runs$method == method & as.character(runs[[axis]]) == level, ]
      cbind(data.frame(method = method, factor = axis, level = level, n = nrow(rows)),
            ari_stats(rows$ari), runtime_stats(rows$runtime_seconds))
    }))
  }))
}))
stopifnot(all(saved_factors$n_failure == 0L))
names(saved_factors)[names(saved_factors) == "n_runs"] <- "n"
check_saved_summary(factor_stats, saved_factors, c("method", "factor", "level"),
                    c("n", "mean_ari", "sd_ari", "median_ari", "mean_runtime"))
method_by_factor <- factor_stats[c("method", "factor", "level", "n", "mean_ari", "sd_ari",
                                   "median_ari", "mean_runtime", "median_runtime")]

scenario_check <- do.call(rbind, lapply(split(runs, runs$scenario_id), function(scenario) {
  do.call(rbind, lapply(methods, function(method) {
    rows <- scenario[scenario$method == method, ]
    cbind(rows[1L, c("scenario_id", "method", axes)], n_success = nrow(rows),
          ari_stats(rows$ari), runtime_stats(rows$runtime_seconds))
  }))
}))
stopifnot(all(saved_scenarios$n_failure == 0L), all(saved_scenarios$n_repetitions_expected == 10L))
check_saved_summary(scenario_check, saved_scenarios, c("scenario_id", "method"),
                    c(axes, setdiff(method_check_cols, "median_runtime")))

score_matrix <- function(data, ids, id_column, score_column) {
  vapply(methods, function(method) {
    rows <- data[data$method == method, ]
    rows[[score_column]][match(ids, rows[[id_column]])]
  }, numeric(length(ids)))
}

winner_table <- function(design, scores, score_columns) {
  first <- apply(scores, 1L, max)
  winners <- scores == first
  winner_methods <- apply(winners, 1L, function(row) paste(methods[row], collapse = "|"))
  count <- rowSums(winners)
  second <- apply(scores, 1L, function(row) sort(row, decreasing = TRUE)[2L])
  scores <- as.data.frame(scores)
  names(scores) <- score_columns
  cbind(design, scores, winning_ari = first, runner_up_ari = second,
        top_two_gap_ari = first - second, winner_methods = winner_methods, n_winners = count,
        result = ifelse(count == 1L, "outright", "tie"))
}

dataset_scores <- score_matrix(runs, repetitions$dataset_id, "dataset_id", "ari")
scenario_scores <- score_matrix(saved_scenarios, definitions$scenario_id, "scenario_id", "mean_ari")
dataset_winners <- winner_table(repetitions, dataset_scores, paste0(methods, "_ari"))
scenario_winners <- winner_table(definitions, scenario_scores, paste0(methods, "_mean_ari"))

count_wins <- function(winners, unit) {
  memberships <- strsplit(winners$winner_methods, "|", fixed = TRUE)
  do.call(rbind, lapply(methods, function(method) {
    first <- vapply(memberships, function(group) method %in% group, logical(1))
    outright <- sum(first & winners$n_winners == 1L)
    ties <- sum(first & winners$n_winners > 1L)
    data.frame(unit = unit, method = method, n_units = nrow(winners), n_outright_wins = outright,
               n_ties_for_first = ties, pct_outright_wins = 100 * outright / nrow(winners),
               pct_first_including_ties = 100 * (outright + ties) / nrow(winners))
  }))
}
win_counts <- rbind(count_wins(dataset_winners, "dataset"), count_wins(scenario_winners, "scenario"))
stopifnot(sum(win_counts$n_outright_wins[win_counts$unit == "dataset"]) ==
            sum(dataset_winners$n_winners == 1L),
          sum(win_counts$n_outright_wins[win_counts$unit == "scenario"]) ==
            sum(scenario_winners$n_winners == 1L))

differences <- data.frame(
  gower_kproto_minus_huang = dataset_scores[, "gower_kproto"] - dataset_scores[, "huang"],
  gower_pam_minus_huang = dataset_scores[, "gower_pam"] - dataset_scores[, "huang"],
  gower_kproto_minus_gower_pam = dataset_scores[, "gower_kproto"] - dataset_scores[, "gower_pam"]
)
pairwise_summary <- do.call(rbind, lapply(names(differences), function(comparison) {
  values <- differences[[comparison]]
  stats <- ari_stats(values)
  names(stats) <- sub("_ari$", "_difference", names(stats))
  cbind(data.frame(comparison = comparison, n = length(values)), stats,
        pct_positive = 100 * mean(values > 0), pct_negative = 100 * mean(values < 0),
        pct_exactly_tied = 100 * mean(values == 0))
}))

pam <- method_comparison[method_comparison$method == "gower_pam", ]
tradeoff <- method_comparison[c("method", "n_success", "mean_ari", "median_ari",
                                "mean_runtime", "median_runtime")]
stopifnot(pam$mean_runtime > 0, pam$median_runtime > 0)
tradeoff$mean_ari_gap_vs_gower_pam <- tradeoff$mean_ari - pam$mean_ari
tradeoff$pam_speedup_mean_runtime <- tradeoff$mean_runtime / pam$mean_runtime
tradeoff$pam_speedup_median_runtime <- tradeoff$median_runtime / pam$median_runtime

difficulty <- cbind(definitions, n_method_runs = 30L, mean_ari = rowMeans(scenario_scores))
difficulty <- difficulty[order(-difficulty$mean_ari, difficulty$scenario_id), ]
difficulty$rank_easiest <- seq_len(nrow(difficulty))
difficulty$difficulty_band <- "middle"
difficulty$difficulty_band[1:10] <- "easiest_10"
hardest <- head(order(difficulty$mean_ari, difficulty$scenario_id), 10L)
difficulty$difficulty_band[hardest] <- "hardest_10"

dir.create(results_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)
tables <- list(
  method_comparison = method_comparison, method_by_factor_summary = method_by_factor,
  dataset_method_winners = dataset_winners, method_win_counts = win_counts,
  scenario_method_winners = scenario_winners,
  pairwise_ari_differences = cbind(repetitions, differences),
  pairwise_ari_difference_summary = pairwise_summary,
  accuracy_runtime_tradeoff = tradeoff, scenario_difficulty = difficulty
)
for (table in names(tables)) {
  write.csv(tables[[table]], file.path(results_dir, paste0(table, ".csv")), row.names = FALSE)
}

report_theme <- theme_minimal(base_size = 11, base_family = "sans") +
  theme(
    text = element_text(color = "#252F38"),
    plot.title = element_text(size = 17, face = "bold", margin = margin(b = 6)),
    plot.subtitle = element_text(size = 10.5, color = "#4D5B66", margin = margin(b = 14)),
    plot.title.position = "plot", plot.caption.position = "plot",
    plot.caption = element_text(size = 9, color = "#4D5B66", hjust = 0, margin = margin(t = 12)),
    plot.margin = margin(16, 21, 14, 16), panel.grid.minor = element_blank(),
    panel.grid.major.x = element_blank(), panel.grid.major.y = element_line(color = "#DCE3E9"),
    axis.title = element_text(face = "bold", size = 10), strip.text = element_text(face = "bold"),
    legend.position = "bottom", legend.title = element_blank(), legend.margin = margin(t = 6)
  )
save_figure <- function(name, plot, width = 8.2, height = 4.8) {
  ggsave(file.path(figures_dir, paste0(name, ".png")), plot + report_theme,
         width = width, height = height, units = "in", dpi = 300, bg = "white")
}
ari_axis <- function() {
  lower <- min(0, floor(20 * min(runs$ari)) / 20)
  scale_y_continuous(limits = c(lower, 1), breaks = seq(0, 1, .2),
                     labels = scales::label_number(accuracy = .1))
}
zero_line <- geom_hline(yintercept = 0, color = "#526675", linewidth = .38)
method_axis <- scale_x_discrete(labels = unname(method_labels), limits = methods)
method_fill <- scale_fill_manual(values = method_colors, guide = "none")
method_color <- scale_color_manual(values = method_colors, breaks = methods,
                                   labels = unname(method_labels))
runs$method <- factor(runs$method, levels = methods)

save_figure("01_ari_by_method",
  ggplot(runs, aes(method, ari, fill = method)) + zero_line +
    geom_boxplot(width = .5, alpha = .76, outlier.alpha = .32, outlier.size = 1.15) +
    ari_axis() + method_fill + method_axis +
    labs(title = "Clustering agreement by method", subtitle = "960 datasets per method",
         x = NULL, y = "Adjusted Rand Index (ARI)",
         caption = "Boxes span Q1 to Q3. Whiskers reach observations within 1.5 times the IQR."))

runtime_breaks <- c(0, .05, .2, 1, 5, 20, 50, 100)
save_figure("02_runtime_by_method",
  ggplot(runs, aes(method, runtime_seconds, fill = method)) +
    geom_boxplot(width = .5, alpha = .76, outlier.alpha = .32, outlier.size = 1.15) +
    scale_y_continuous(limits = c(0, NA), breaks = runtime_breaks) +
    coord_transform(y = scales::pseudo_log_trans(sigma = .05)) +
    method_fill + method_axis +
    labs(title = "Clustering runtime by method",
         subtitle = "Saved elapsed times for 960 datasets per method",
         x = NULL, y = "Elapsed runtime (seconds)",
         caption = "The pseudo-log scale shows zero and compresses longer runtimes."))

factor_figure <- function(axis, filename, title, x_label) {
  data <- factor_stats[factor_stats$factor == axis, ]
  data$level <- factor(data$level, levels = factor_levels[[axis]])
  data$method <- factor(data$method, levels = methods)
  if (axis == "n") levels(data$level) <- c("100", "1,000")
  save_figure(filename,
    ggplot(data, aes(level, mean_ari, color = method)) + zero_line +
      geom_linerange(aes(ymin = q1_ari, ymax = q3_ari), linewidth = 1.55, alpha = .55) +
      geom_point(size = 3.1) + method_color + guides(color = "none") + ari_axis() +
      facet_wrap(vars(method), nrow = 1, labeller = as_labeller(method_labels)) +
      labs(title = title, subtitle = sprintf("%d datasets per method at each level", data$n[1L]),
           x = x_label, y = "Adjusted Rand Index (ARI)",
           caption = "Dots show means. Bars span Q1 to Q3."))
}
factor_figure("BarOmega", "03_ari_by_overlap_method", "Agreement is higher at lower overlap",
              "Requested average overlap (BarOmega)")
factor_figure("composition", "04_ari_by_composition_method", "Method rankings vary by composition",
              "Feature composition (C = nominal, O = ordinal, E = mixed)")
factor_figure("K", "05_ari_by_K_method", "Agreement by number of clusters", "Generating clusters (K)")
factor_figure("p", "06_ari_by_p_method", "Agreement by feature count", "Number of features (p)")
factor_figure("PiLow", "07_ari_by_balance_method", "Agreement by generating balance",
              "MixSim balance setting (PiLow)")
factor_figure("n", "08_ari_by_n_method", "Agreement by sample size", "Number of observations (n)")

save_figure("09_accuracy_runtime_tradeoff",
  ggplot(tradeoff, aes(mean_runtime, mean_ari, color = method)) + zero_line +
    geom_point(size = 4) +
    geom_text(aes(label = sprintf("%.3f", mean_ari)), nudge_y = .05, size = 3.6, show.legend = FALSE) +
    method_color + ari_axis() +
    scale_x_log10(breaks = c(.5, 1, 2, 5, 10, 20, 40),
                  limits = c(min(tradeoff$mean_runtime) / 1.7, max(tradeoff$mean_runtime) * 1.8)) +
    labs(title = "Clustering accuracy and runtime",
         subtitle = "Each point averages the same 960 datasets",
         x = "Mean elapsed runtime (seconds, log scale)", y = "Mean Adjusted Rand Index (ARI)"))

difficulty$display_rank <- nrow(difficulty) + 1L - difficulty$rank_easiest
difficulty$difficulty_band <- factor(difficulty$difficulty_band,
                                     levels = c("hardest_10", "middle", "easiest_10"))
save_figure("10_scenario_mean_ari",
  ggplot(difficulty, aes(display_rank, mean_ari)) + zero_line +
    geom_line(color = "#A5B2BE", linewidth = .5) +
    geom_point(aes(color = difficulty_band), size = 1.9) + ari_axis() +
    scale_color_manual(values = c("#B34A00", "#71808F", "#0069A8"),
                       labels = c("10 hardest", "Middle 76", "10 easiest")) +
    scale_x_continuous(breaks = c(1, 25, 50, 75, 96)) +
    labs(title = "Clustering difficulty across 96 scenarios",
         subtitle = "Each point averages three methods and ten repetitions",
         x = "Scenario rank from hardest to easiest", y = "Mean Adjusted Rand Index (ARI)"))

cat("Validated", nrow(runs), "saved method runs. Wrote", length(tables), "tables and 10 figures.\n")
