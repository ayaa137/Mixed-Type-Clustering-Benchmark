# Run from the repository root in the project R environment.
local({
  app_dir <- "apps/visual_clustering_truth_lab"
  parse(file.path(app_dir, "app.R"))
  prior <- setwd(app_dir)
  on.exit(setwd(prior))
  app <- new.env()
  sys.source("app.R", envir = app)
  stopifnot(is.function(app$server), inherits(app$ui, "shiny.tag.list"))
  saved <- readRDS(file.path("data", "bench_s021_r01.rds"))

  for (id in saved$observation_id) {
    key <- as.character(id)
    original <- saved$neighbors$gower[[key]]
    rows <- app$neighborhood(id)
    stopifnot(identical(rows$rank, 1:15), identical(rows$observation_id, original))
    for (method in c("famd", "umap")) {
      expected <- original %in% saved$neighbors[[method]][[key]]
      score <- saved$scores$per_observation[[method]]
      stopifnot(identical(rows[[method]], expected),
                identical(sum(expected) / 15, score$preservation[match(id, score$observation_id)]))
      baseline <- app$plot_data(method, id, "true", rows)
      stopifnot(identical(baseline$observation_id[baseline$neighbor_status == "Selected"], id),
                identical(baseline$neighbor_status[match(original, baseline$observation_id)],
                          ifelse(expected, "Preserved", "Lost")))
      for (partition in unname(app$partitions)) {
        colored <- app$plot_data(method, id, partition, rows)
        stopifnot(identical(colored[names(colored) != "cluster"],
                            baseline[names(baseline) != "cluster"]),
                  identical(as.integer(colored$cluster), saved$color_labels[[partition]]))
      }
    }
  }
  click_at <- function(coords, id) {
    x <- coords$dim_1[id]
    y <- coords$dim_2[id]
    # Identity data-to-image scaling for a synthetic Shiny click event.
    mapping <- list(x = "dim_1", y = "dim_2")
    domain <- list(left = x - 1, right = x + 1, bottom = y - 1, top = y + 1)
    range <- list(left = 0, right = 100, bottom = 100, top = 0)
    list(x = x, y = y, mapping = mapping, domain = domain, range = range,
         coords_img = list(x = 50, y = 50), img_css_ratio = list(x = 1, y = 1))
  }
  shiny::testServer(app$server, {
    session$setInputs(observation_id = "10", partition = "true")
    stopifnot(selected() == 10L, identical(evidence(), app$neighborhood(10L)))
    session$setInputs(famd_click = click_at(saved$coordinates$famd, 24L))
    stopifnot(selected() == 24L, identical(evidence(), app$neighborhood(24L)))
    session$setInputs(umap_click = click_at(saved$coordinates$umap, 47L))
    stopifnot(selected() == 47L, identical(evidence(), app$neighborhood(47L)))
    check <- evidence()
    session$setInputs(partition = "gower_pam")
    stopifnot(selected() == 47L, identical(evidence(), check),
              grepl(sprintf("%d / 15", sum(check$famd)), output$famd_score$html, fixed = TRUE),
              grepl(sprintf("%d / 15", sum(check$umap)), output$umap_score$html, fixed = TRUE),
              grepl("Gower rank", output$evidence_table, fixed = TRUE))
  })
})
cat("Visual Clustering Truth Lab checks PASSED\n")
