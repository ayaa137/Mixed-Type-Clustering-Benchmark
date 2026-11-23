# Run from the repository root: Rscript scripts/09_build_benchmark_registry.R
source("R/benchmark_registry.R")

registry <- write_benchmark_registry()
cat("Planned", nrow(registry$scenarios), "scenarios and", nrow(registry$run_plan),
    "dataset instances.\n")
print(table(generation_ready = registry$run_plan$generation_ready))
