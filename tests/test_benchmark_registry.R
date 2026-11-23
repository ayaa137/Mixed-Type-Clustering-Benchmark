# Run after scripts/09_build_benchmark_registry.R, from the repository root.
source("R/benchmark_registry.R")

read_registry <- function(directory, filename) {
  utils::read.csv(file.path(directory, filename), check.names = FALSE,
                  colClasses = c(generation_block_reason = "character"))
}
registry_file <- "benchmark_scenarios_full.csv"
plan_file <- "benchmark_run_plan.csv"
scenarios <- read_registry("config", registry_file)
plan <- read_registry("config", plan_file)
factors <- c("K", "n", "p", "composition", "BarOmega", "PiLow")
stopifnot(
  nrow(scenarios) == 96L, nrow(plan) == 960L,
  !anyNA(scenarios), !anyNA(plan),
  !anyDuplicated(scenarios$scenario_id), !anyDuplicated(scenarios[factors]),
  !anyDuplicated(plan$dataset_id), !anyDuplicated(plan$generation_seed),
  all(scenarios$repetitions == 10L),
  all(table(plan$scenario_id) == 10L),
  setequal(plan$scenario_id, scenarios$scenario_id),
  identical(plan$repetition, rep(1:10, 96L)),
  identical(plan$dataset_id, sprintf("%s_r%02d", plan$scenario_id, plan$repetition))
)

# Factor levels and their frequencies in both the scenario and instance tables.
expected_levels <- list(K = c(3L, 8L), n = c(100L, 1000L), p = c(3L, 9L),
                        composition = c("C", "O", "E"), BarOmega = c(0.01, 0.1),
                        PiLow = c(0.05, 1))
for (name in factors) {
  levels <- expected_levels[[name]]
  stopifnot(
    setequal(scenarios[[name]], levels),
    all(table(scenarios[[name]]) == 96L / length(levels)),
    all(table(plan[[name]]) == 960L / length(levels))
  )
}
index <- match(plan$scenario_id, scenarios$scenario_id)
for (name in c(factors, "generation_ready", "generation_block_reason")) {
  stopifnot(identical(plan[[name]], scenarios[[name]][index]))
}

# Pin the ordering against the historical scenario and repository fixture IDs.
stopifnot(
  identical(scenarios$scenario_id, sprintf("bench_s%03d", 1:96)),
  identical(scenarios$composition[c(2L, 66L, 94L)], c("C", "O", "E")),
  identical(scenarios$p[c(2L, 66L, 94L)], c(3L, 9L, 9L)),
  identical(scenarios$n[c(2L, 66L, 94L)], c(100L, 100L, 1000L)),
  identical(scenarios$K[c(2L, 66L, 94L)], c(3L, 8L, 8L)),
  all(scenarios$generation_ready), all(plan$generation_ready),
  all(scenarios$generation_block_reason == ""), all(plan$generation_block_reason == "")
)
historical <- utils::read.csv("config/benchmark_scenarios.csv")
saved <- scenarios[scenarios$scenario_id == "bench_s022", ]
stopifnot(
  nrow(historical) == 1L, nrow(saved) == 1L,
  identical(saved$scenario_id, historical$scenario_id),
  isTRUE(all.equal(unname(as.list(saved[factors])), unname(as.list(historical[
    c("clusters", "observations", "variables", "variable_composition", "cluster_overlap",
      "cluster_balance")
  ])))),
  identical(unname(as.list(saved[factors])), list(3L, 100L, 9L, "E", 0.01, 1)),
  identical(plan$generation_seed, 20260000L + 100L * index + plan$repetition),
  identical(plan$generation_seed[plan$scenario_id == "bench_s022"], 20262201:20262210),
  identical(historical$seed_start, 20262201L), identical(historical$repetitions, 5L)
)

expected_composition <- data.frame(
  p = rep(c(3L, 9L), each = 3L), composition = rep(c("C", "O", "E"), 2L),
  numeric_variables = 1L, nominal_variables = c(2L, 0L, 1L, 8L, 0L, 4L),
  ordinal_variables = c(0L, 2L, 1L, 0L, 8L, 4L)
)
counts <- unique(scenarios[names(expected_composition)])
stopifnot(nrow(counts) == 6L,
          nrow(merge(counts, expected_composition)) == 6L,
          all(rowSums(counts[c("numeric_variables", "nominal_variables", "ordinal_variables")]) ==
                counts$p))

temporary_config <- tempfile("benchmark_registry_")
write_benchmark_registry(temporary_config)
files <- c(registry_file, plan_file)
stopifnot(identical(
  unname(tools::md5sum(file.path(temporary_config, files))),
  unname(tools::md5sum(file.path("config", files)))
))
cat("Benchmark registry checks: PASSED (96 scenarios, 960 unique dataset IDs and seeds)\n")
