# Run from the repository root: Rscript scripts/01_generate_pilot.R
for (package in c("MixSim", "yaml")) {
  if (!requireNamespace(package, quietly = TRUE)) {
    stop("Required R package is not installed: ", package, call. = FALSE)
  }
  suppressPackageStartupMessages(library(package, character.only = TRUE))
}
source("R/data_generation.R")
source("R/validation.R")

config <- read_pilot_config("config/pilot_config.yml")
pilot <- generate_pilot(config)
validate_pilot(pilot, config)

output_dir <- file.path("data", "simulated")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
prefix <- file.path(output_dir, config$scenario_id)
utils::write.csv(pilot$features, paste0(prefix, "_features.csv"), row.names = FALSE)
utils::write.csv(
  data.frame(observation_id = seq_len(nrow(pilot$features)),
             true_cluster = pilot$true_labels),
  paste0(prefix, "_labels.csv"), row.names = FALSE
)
yaml::write_yaml(pilot$metadata, paste0(prefix, "_metadata.yml"), precision = 17)

cat(paste0(
  "\nPilot 001 generated successfully\n",
  "Observations: ", nrow(pilot$features), "\n",
  "Features: ", ncol(pilot$features), "\n",
  "Clusters: ", length(unique(pilot$true_labels)), "\n\n",
  "Feature types:\nnumeric: 1\ncategorical: 1\nordinal: 1\n\n",
  "Validation: PASSED\n"
))
