# Run from the repository root: Rscript scripts/02_pilot_sanity_check.R
# Exploratory diagnostics using known generating labels, not clustering results.
for (package in c("ggplot2", "yaml")) {
  if (!requireNamespace(package, quietly = TRUE)) {
    stop("Required R package is not installed: ", package, call. = FALSE)
  }
  if (package == "ggplot2") {
    suppressPackageStartupMessages(library(ggplot2))
  } else {
    suppressPackageStartupMessages(library(package, character.only = TRUE))
  }
}

check <- function(condition, message) {
  if (!isTRUE(condition)) stop("Pilot sanity check: ", message, call. = FALSE)
}

input_dir <- file.path("data", "simulated")
paths <- file.path(input_dir, paste0("pilot_001_", c("features.csv", "labels.csv", "metadata.yml")))
check(all(file.exists(paths)), paste(
  "missing input files; run Rscript scripts/01_generate_pilot.R first.",
  paste(paths[!file.exists(paths)], collapse = ", ")
))
features <- utils::read.csv(paths[1], stringsAsFactors = FALSE, check.names = FALSE)
labels <- utils::read.csv(paths[2], stringsAsFactors = FALSE, check.names = FALSE)
metadata <- yaml::read_yaml(paths[3], eval.expr = FALSE)
schema <- metadata$transformation$features

check(identical(metadata$scenario$scenario_id, "pilot_001") &&
        isTRUE(metadata$scenario$observations == 100) &&
        isTRUE(metadata$scenario$variables == 3) &&
        isTRUE(metadata$scenario$clusters == 3), "expected Pilot 001 metadata (100 x 3, 3 clusters).")
check(identical(names(features), c("numeric_1", "categorical_1", "ordinal_1")) &&
        nrow(features) == 100L, "expected 100 rows and only the three feature columns.")
check(identical(schema$numeric_1$type, "numeric") &&
        identical(schema$categorical_1$type, "categorical") &&
        identical(schema$categorical_1$levels, paste0("cat_", 1:4)) &&
        identical(schema$categorical_1$ordered, FALSE) &&
        identical(schema$ordinal_1$type, "ordinal") &&
        identical(schema$ordinal_1$levels, paste0("ord_", 1:8)) &&
        identical(schema$ordinal_1$ordered, TRUE), "unexpected feature schema in metadata.")

# Restore CSV types using the recorded schema. Check unknown values before
# factor conversion, which would otherwise silently turn them into NA.
features$numeric_1 <- suppressWarnings(as.numeric(features$numeric_1))
check(all(is.finite(features$numeric_1)), "numeric_1 contains missing or non-numeric values.")
for (column in c("categorical_1", "ordinal_1")) {
  check(!anyNA(features[[column]]) &&
          all(features[[column]] %in% schema[[column]]$levels),
        paste("missing or unknown levels in", column))
  features[[column]] <- factor(features[[column]], levels = schema[[column]]$levels,
                                ordered = schema[[column]]$ordered)
}

# Export contract: observation_id is the 1-based feature CSV data row number.
# Match by ID rather than assuming that labels.csv is still in row order.
check(identical(names(labels), c("observation_id", "true_cluster")) &&
        nrow(labels) == nrow(features) && !anyNA(labels) &&
        !anyDuplicated(labels$observation_id) &&
        setequal(labels$observation_id, seq_len(nrow(features))),
      "labels must contain one unique observation_id for every feature row.")
cluster_levels <- seq_len(metadata$scenario$clusters)
check(setequal(unique(labels$true_cluster), cluster_levels), "expected generating clusters 1, 2, 3.")
diagnostics <- features
diagnostics$true_cluster <- factor(
  labels$true_cluster[match(seq_len(nrow(features)), labels$observation_id)],
  levels = cluster_levels
)
cluster_counts <- table(diagnostics$true_cluster)
check(identical(as.integer(cluster_counts),
                as.integer(unlist(metadata$generation$cluster_counts))),
      "observed cluster counts differ from metadata.")

numeric_summary <- do.call(rbind, lapply(levels(diagnostics$true_cluster), function(cluster) {
  x <- diagnostics$numeric_1[diagnostics$true_cluster == cluster]
  data.frame(true_cluster = cluster, n = length(x), mean = mean(x), sd = stats::sd(x),
             min = min(x), q1 = unname(stats::quantile(x, 0.25)), median = stats::median(x),
             q3 = unname(stats::quantile(x, 0.75)), max = max(x))
}))
level_counts <- function(column) {
  # table() retains every defined level, including zero counts within a cluster.
  table(true_cluster = diagnostics$true_cluster, level = diagnostics[[column]])
}
categorical_counts <- level_counts("categorical_1")
ordinal_counts <- level_counts("ordinal_1")

cat("Pilot 001 exploratory sanity check (known generating labels)\n")
cat("Feature dimensions:", nrow(features), "observations x", ncol(features), "features\n\n")
cat("Feature classes:\n")
print(vapply(features, function(x) paste(class(x), collapse = ", "), character(1)))
cat("\nTrue cluster counts:\n")
print(cluster_counts)
cat("\nCategorical frequencies (overall):\n")
print(table(features$categorical_1))
cat("\nCategorical frequencies by true cluster:\n")
print(categorical_counts)
cat("\nOrdinal frequencies (overall):\n")
print(table(features$ordinal_1))
cat("\nOrdinal frequencies by true cluster:\n")
print(ordinal_counts)
cat("\nNumeric summary by true cluster:\n")
print(numeric_summary, row.names = FALSE, digits = 4)

# One row per true cluster. Frequency columns are counts, with denominators n;
# ordinal levels are not treated as equally spaced numeric measurements.
summary_table <- cbind(numeric_summary,
                       as.data.frame.matrix(categorical_counts),
                       as.data.frame.matrix(ordinal_counts))
names(summary_table)[3:9] <- paste0("numeric_1_", names(numeric_summary)[3:9])
names(summary_table)[10:21] <- paste0(names(summary_table)[10:21], "_count")
rownames(summary_table) <- NULL

palette <- c("1" = "#0072B2", "2" = "#D55E00", "3" = "#009E73")
plot_theme <- theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(), legend.position = "bottom")
plot_note <- "Known generating labels; exploratory diagnostics only"
numeric_plot <- ggplot(diagnostics, aes(x = true_cluster, y = numeric_1, fill = true_cluster)) +
  geom_boxplot(width = 0.5, alpha = 0.45, outlier.shape = NA) +
  geom_point(aes(colour = true_cluster), size = 1.8, alpha = 0.7,
             position = position_jitter(width = 0.12, height = 0, seed = 20261119)) +
  scale_fill_manual(values = palette) + scale_colour_manual(values = palette) +
  labs(title = "Pilot 001: numeric variable by true cluster", subtitle = plot_note,
       x = "True generating cluster", y = "numeric_1") + plot_theme +
  guides(fill = "none", colour = "none")

distribution_plot <- function(counts, title, x_label) {
  proportions <- as.data.frame(counts, responseName = "count")
  proportions$proportion <- proportions$count /
    as.numeric(cluster_counts[as.character(proportions$true_cluster)])
  # Normalize within each cluster so unequal realized sizes remain comparable.
  ggplot(proportions, aes(x = level, y = proportion, fill = true_cluster)) +
    geom_col(position = position_dodge(width = 0.85), width = 0.8) +
    scale_x_discrete(drop = FALSE) +
    scale_y_continuous(labels = function(x) paste0(round(100 * x), "%"),
                       limits = c(0, 1), expand = expansion(mult = c(0, 0.03))) +
    scale_fill_manual(values = palette, drop = FALSE) +
    labs(title = title, subtitle = plot_note, x = x_label,
         y = "Proportion within true cluster", fill = "True generating cluster") + plot_theme
}
categorical_plot <- distribution_plot(categorical_counts,
  "Pilot 001: categorical levels by true cluster", "categorical_1 (unordered levels)")
ordinal_plot <- distribution_plot(ordinal_counts,
  "Pilot 001: ordinal levels by true cluster", "ordinal_1 (low to high)")

figure_dir <- file.path("results", "figures", "pilot_001")
metrics_dir <- file.path("results", "metrics")
dir.create(figure_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(metrics_dir, recursive = TRUE, showWarnings = FALSE)
plots <- list(numeric_by_cluster = numeric_plot,
              categorical_by_cluster = categorical_plot, ordinal_by_cluster = ordinal_plot)
for (name in names(plots)) {
  ggsave(file.path(figure_dir, paste0(name, ".png")), plot = plots[[name]],
         width = 9, height = 5.5, units = "in", dpi = 150, bg = "white")
}
utils::write.csv(summary_table, file.path(metrics_dir, "pilot_001_summary.csv"), row.names = FALSE)
cat("\nPilot 001 sanity check complete: 3 plots and 1 summary table saved.\n")
cat("These diagnostics do not evaluate clustering performance.\n")
