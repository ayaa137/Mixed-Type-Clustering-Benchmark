# Base-R regression checks; run from the repository root.
source("R/data_generation.R")
source("R/validation.R")

expect_error <- function(expression, pattern) {
  error <- tryCatch({ force(expression); NULL }, error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

config <- read_pilot_config()
pilot <- generate_pilot(config)
validate_pilot(pilot, config)

invalid <- config
invalid$observations <- 101
expect_error(validate_pilot_config(invalid), "observations")
invalid <- config
invalid$ordinal_levels <- NULL
expect_error(validate_pilot_config(invalid), "must contain exactly")
invalid <- config
invalid$seed <- NA_real_
expect_error(validate_pilot_config(invalid), "seed")

invalid <- pilot
invalid$features$true_cluster <- pilot$true_labels
expect_error(validate_pilot_data(invalid, config), "3 feature variables")
invalid <- pilot
names(invalid$features)[1] <- "true_cluster"
expect_error(validate_pilot_data(invalid, config), "no labels/IDs")
invalid <- pilot
invalid$features <- invalid$features[-1, ]
expect_error(validate_pilot_data(invalid, config), "100 observations")
invalid <- pilot
invalid$true_labels[invalid$true_labels == 3] <- 2L
expect_error(validate_pilot_data(invalid, config), "exactly clusters")
invalid <- pilot
invalid$features$numeric_1[1] <- NA_real_
expect_error(validate_pilot_data(invalid, config), "missing or non-finite")
invalid <- pilot
invalid$features$ordinal_1 <- factor(invalid$features$ordinal_1)
# factor() retains orderedness on an ordered input unless explicitly disabled.
invalid$features$ordinal_1 <- factor(invalid$features$ordinal_1, ordered = FALSE)
expect_error(validate_pilot_data(invalid, config), "unordered factor|ordered factor")
invalid <- pilot
levels(invalid$features$categorical_1) <- c(levels(invalid$features$categorical_1)[1:3], "wrong")
expect_error(validate_pilot_data(invalid, config), "4 defined levels")
invalid <- pilot
invalid$metadata$scenario$seed <- 1
expect_error(validate_pilot_data(invalid, config), "scenario metadata")
invalid <- pilot
invalid$metadata$generation$achieved_average_overlap <- 0.1
expect_error(validate_pilot_data(invalid, config), "average overlap")
invalid <- pilot
invalid$metadata$generation$mixing_proportions <- c(0.2, 0.3, 0.5)
expect_error(validate_pilot_data(invalid, config), "balanced generating")
expect_error(discretize_pilot_variable(rep(1, 100), 4), "Duplicate quantile")

# Verify persisted artifacts, factor restoration, row alignment and file-level
# reproducibility across two complete entry-point runs.
source("scripts/01_generate_pilot.R")
paths <- file.path("data/simulated", paste0("pilot_001_", c("features.csv", "labels.csv", "metadata.yml")))
before <- tools::md5sum(paths)
source("scripts/01_generate_pilot.R")
stopifnot(identical(before, tools::md5sum(paths)))
saved_features <- read.csv(paths[1])
saved_labels <- read.csv(paths[2])
saved_metadata <- yaml::read_yaml(paths[3])
stopifnot(nrow(saved_features) == 100L, ncol(saved_features) == 3L,
          identical(names(saved_features), names(pilot$features)),
          identical(names(saved_labels), c("observation_id", "true_cluster")),
          identical(saved_labels$observation_id, seq_len(100)),
          identical(saved_labels$true_cluster, pilot$true_labels),
          identical(saved_metadata$scenario, config))
for (column in c("categorical_1", "ordinal_1")) {
  schema <- saved_metadata$transformation$features[[column]]
  saved_features[[column]] <- factor(saved_features[[column]],
                                     levels = schema$levels, ordered = schema$ordered)
}
stopifnot(isTRUE(all.equal(saved_features, pilot$features, tolerance = 1e-14)))
cat("\nPilot regression checks: PASSED\n")
