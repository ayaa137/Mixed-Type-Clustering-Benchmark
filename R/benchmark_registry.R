build_benchmark_registry <- function() {
  # expand.grid varies its first argument fastest. Order the factors so the
  # IDs follow K, n, p, composition, BarOmega and PiLow, with PiLow fastest.
  grid <- expand.grid(
    PiLow = c(0.05, 1), BarOmega = c(0.01, 0.1), composition = c("C", "O", "E"),
    p = c(3L, 9L), n = c(100L, 1000L), K = c(3L, 8L),
    KEEP.OUT.ATTRS = FALSE, stringsAsFactors = FALSE
  )
  scenario_number <- seq_len(nrow(grid))
  scenarios <- data.frame(
    scenario_id = sprintf("bench_s%03d", scenario_number),
    grid[c("K", "n", "p", "composition", "BarOmega", "PiLow")],
    repetitions = 10L
  )
  non_numeric <- scenarios$p - 1L
  scenarios$numeric_variables <- 1L
  nominal <- scenarios$composition == "C"
  equal <- scenarios$composition == "E"
  scenarios$nominal_variables <- non_numeric * nominal + (non_numeric %/% 2L) * equal
  scenarios$ordinal_variables <- non_numeric - scenarios$nominal_variables
  # Readiness covers native MixSim generation, including its PiLow behavior.
  scenarios$generation_ready <- TRUE
  scenarios$generation_block_reason <- ""

  scenario_rows <- rep(scenario_number, scenarios$repetitions)
  planned <- scenarios[scenario_rows, ]
  repetition <- sequence(scenarios$repetitions)
  run_plan <- data.frame(
    dataset_id = sprintf("%s_r%02d", planned$scenario_id, repetition),
    scenario_id = planned$scenario_id,
    repetition = repetition,
    generation_seed = 20260000L + 100L * scenario_rows + repetition,
    planned[c("K", "n", "p", "composition", "BarOmega", "PiLow",
              "generation_ready", "generation_block_reason")],
    row.names = NULL
  )
  list(scenarios = scenarios, run_plan = run_plan)
}

write_benchmark_registry <- function(output_dir = "config") {
  registry <- build_benchmark_registry()
  if (!dir.exists(output_dir)) dir.create(output_dir, recursive = TRUE)
  utils::write.csv(registry$scenarios, file.path(output_dir, "benchmark_scenarios_full.csv"),
                   row.names = FALSE)
  utils::write.csv(registry$run_plan, file.path(output_dir, "benchmark_run_plan.csv"),
                   row.names = FALSE)
  invisible(registry)
}
