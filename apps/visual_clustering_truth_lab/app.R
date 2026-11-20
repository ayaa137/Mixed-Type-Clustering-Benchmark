library(shiny)
library(ggplot2)

# Shiny sources app.R from the app directory. Rscript keeps the caller's directory.
script_arg <- grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)
direct_launch <- sys.nframe() == 0L && length(script_arg) == 1L
app_dir <- if (direct_launch) dirname(sub("^--file=", "", script_arg)) else "."
artifact_path <- file.path(app_dir, "data", "bench_s021_r01.rds")
artifact_hash <- "8796c968cd9c2c0c08978c5f0b984f0d9cad12902b9cbff5b762dd08a09a708b"
if (!identical(unname(tools::sha256sum(artifact_path)), artifact_hash)) {
  stop("The validated bench_s021_r01 demo artifact is missing or its SHA-256 differs.")
}
demo <- readRDS(artifact_path)
ids <- demo$observation_id
k <- demo$settings$preservation$k
methods <- c(famd = "FAMD", umap = "Gower UMAP")
partitions <- c("True labels" = "true", "Huang k-prototypes" = "huang",
                "Gower k-prototypes" = "gower_kproto", "Gower PAM" = "gower_pam")
cluster_colors <- c("#386a91", "#a95035", "#46745c")
percent <- function(x) sprintf("%.1f%%", 100 * x)
limits <- lapply(demo$coordinates, function(x) lapply(x[c("dim_1", "dim_2")], range))
stopifnot(identical(demo$schema_version, "1.0"), identical(demo$dataset_id, "bench_s021_r01"),
          identical(ids, 1:100), identical(k, 15L), identical(demo$color_labels$observation_id, ids),
          all(vapply(demo$coordinates, function(x) identical(x$observation_id, ids), logical(1))),
          length(demo$famd_inertia_percent) == 2L, all(is.finite(demo$famd_inertia_percent)))
axes <- list(famd = sprintf("FAMD %d (%.1f%% inertia)", 1:2, demo$famd_inertia_percent),
             umap = c("UMAP 1", "UMAP 2"))

neighborhood <- function(id) {
  key <- as.character(id)
  original <- demo$neighbors$gower[[key]]
  retained <- lapply(demo$neighbors[names(methods)], function(sets) original %in% sets[[key]])
  stopifnot(length(original) == k)
  data.frame(rank = seq_along(original), observation_id = original,
             famd = retained$famd, umap = retained$umap)
}

plot_data <- function(method, id, partition, evidence) {
  points <- demo$coordinates[[method]]
  points$cluster <- factor(demo$color_labels[[partition]], levels = seq_len(demo$K))
  index <- match(points$observation_id, evidence$observation_id)
  points$neighbor_status <- "Other observation"
  nearby <- !is.na(index)
  points$neighbor_status[nearby] <- ifelse(evidence[[method]][index[nearby]], "Preserved", "Lost")
  points$neighbor_status[points$observation_id == id] <- "Selected"
  points
}

draw_projection <- function(points, method) {
  other <- points$neighbor_status == "Other observation"
  selected <- points$neighbor_status == "Selected"
  ggplot(points, aes(dim_1, dim_2)) +
    geom_point(data = points[other, ], aes(colour = cluster), size = 2.4, alpha = 0.32) +
    geom_point(data = points[!other & !selected, ], aes(fill = cluster, shape = neighbor_status),
               colour = "#292b28", size = 4, stroke = 0.65) +
    geom_point(data = points[selected, ], shape = 23, size = 7.2, stroke = 0.85,
               colour = "#222422", fill = "white") +
    geom_point(data = points[selected, ], aes(fill = cluster), shape = 23, size = 4.6,
               colour = "#222422", stroke = 0.7) +
    scale_colour_manual(values = cluster_colors, guide = "none") +
    scale_fill_manual(values = cluster_colors, guide = "none") +
    scale_shape_manual(values = c(Preserved = 21, Lost = 24), guide = "none") +
    coord_equal(xlim = limits[[method]]$dim_1, ylim = limits[[method]]$dim_2) +
    labs(x = axes[[method]][1], y = axes[[method]][2]) +
    theme_minimal(base_size = 15, base_family = "sans") +
    theme(panel.grid.minor = element_blank(), panel.grid.major = element_line(colour = "#e8e8e4"),
          panel.border = element_rect(colour = "#d8d9d4", fill = NA, linewidth = 0.45),
          axis.title = element_text(colour = "#252824"),
          axis.text = element_text(colour = "#50554f"), plot.margin = margin(4, 12, 6, 8))
}

projection_card <- function(method) {
  tags$section(class = "card projection",
    tags$div(class = "card-head", tags$h2(methods[[method]]), uiOutput(paste0(method, "_score"))),
    plotOutput(paste0(method, "_plot"), height = "430px", click = paste0(method, "_click"))
  )
}

ui <- fluidPage(
  tags$head(tags$title("Visual Clustering Truth Lab"), tags$style(HTML("
    body { background:#f6f5f1; color:#252824; font-family:Arial,Helvetica,sans-serif; }
    .shell { max-width:1790px; margin:auto; padding:16px 20px 18px; }
    .study-header { border-bottom:1px solid #d5d7d1; padding-bottom:10px; }
    .study-header h1 { margin:0 0 4px; font-size:30px; font-weight:700; letter-spacing:-.025em; }
    .study-header p { margin:0; font-size:15px; color:#4c534d; }
    .study-header strong { color:#2c332e; margin-right:8px; }
    .toolbar { display:flex; flex-wrap:wrap; align-items:center; gap:10px 21px; padding:10px 0; }
    .toolbar .form-group { margin:0; width:120px; }
    .toolbar .partition-control .form-group { width:218px; }
    .toolbar label { color:#343a34; margin-bottom:3px; }
    .toolbar select { border-color:#cbd0c9; border-radius:3px; }
    .legends { display:flex; flex-wrap:wrap; gap:8px 24px; align-items:center; }
    .key { display:flex; flex-wrap:wrap; align-items:center; gap:6px 11px; font-size:14px; }
    .key + .key { border-left:1px solid #d5d7d1; padding-left:20px; }
    .key span { white-space:nowrap; }
    .dot { display:inline-block; width:12px; height:12px; border-radius:50%; margin-right:4px; }
    .mark { display:inline-block; width:12px; text-align:center; margin-right:4px; color:#252824; }
    .pair,.details { display:grid; gap:14px; grid-template-columns:repeat(2,minmax(0,1fr)); }
    .card { background:white; border:1px solid #d9dad5; border-radius:5px; padding:10px 14px; }
    .card-head { display:flex; flex-wrap:wrap; align-items:center; justify-content:space-between; gap:7px; }
    .card h2 { margin:0; font-size:18px; font-weight:700; }
    .score { color:#343d36; font-size:14px; font-weight:600;
             font-variant-numeric:tabular-nums; white-space:nowrap; }
    .caveat { margin:10px 0; background:#eeeee8; color:#343b33; border-left:3px solid #67786b;
              padding:7px 12px; font-size:14px; }
    .details .table { margin:5px 0 0; font-size:14px; font-variant-numeric:tabular-nums; }
    .details .table td,.details .table th { padding:4px 8px; }
    .evidence-scroll { max-height:248px; overflow:auto; }
    .evidence-scroll thead th { position:sticky; top:0; background:#fff; }
    .provenance { margin:9px 0 0; font-size:13px; color:#4c534d; }
    @media(max-width:950px) { .pair,.details { grid-template-columns:1fr; } .shell { padding:10px; } }
  "))),
  tags$main(class = "shell",
    tags$header(class = "study-header", tags$h1("Visual Clustering Truth Lab"),
                tags$p(tags$strong("Can We Trust What We See?"),
                       "Select an observation to track its 15 original Gower neighbors in both projections.")),
    tags$div(class = "toolbar",
      selectInput("observation_id", "Observation ID", choices = ids, selected = ids[1], selectize = FALSE),
      tags$div(class = "partition-control",
               selectInput("partition", "Color by partition", choices = partitions, selectize = FALSE)),
      tags$div(class = "legends",
        tags$div(class = "key", tags$strong("Cluster color"),
          lapply(seq_along(cluster_colors), function(i) tags$span(
            tags$i(class = "dot", style = paste0("background:", cluster_colors[i])), i))),
        tags$div(class = "key", tags$strong("Neighbor status"),
          tags$span(tags$b(class = "mark", "\u25c7"), "Selected"),
          tags$span(tags$b(class = "mark", "\u25cf"), "Preserved"),
          tags$span(tags$b(class = "mark", "\u25b2"), "Lost")))),
    tags$div(class = "pair", projection_card("famd"), projection_card("umap")),
    tags$aside(class = "caveat", tags$strong("Interpretation"),
      "Neighborhood preservation is measured relative to Gower dissimilarity, which is also UMAP's input geometry. These scores do not measure clustering accuracy or prove one method is universally better."),
    tags$div(class = "details",
      tags$section(class = "card", tags$h2("Original Gower neighbors"),
        tags$div(class = "evidence-scroll", tabindex = "0", role = "region",
                 `aria-label` = "15 original Gower neighbors", tableOutput("evidence_table"))),
      tags$section(class = "card", tags$h2("Dataset-wide preservation"), tableOutput("summary_table"),
        tags$p(class = "provenance", "Preserved means inside the projection's top 15. Lost means outside it.",
               "Exact distance ties use ascending observation ID. Cluster numbers are local to the selected partition."))),
    tags$footer(class = "provenance",
      sprintf("%s | n = %d | k = %d | FAMD seed %d | UMAP seed %d | %s | SHA-256 %s\u2026",
              demo$dataset_id, length(ids), k, demo$settings$embeddings$famd$seed,
              demo$settings$embeddings$umap$seed, basename(artifact_path), substr(artifact_hash, 1, 16)))
  )
)

server <- function(input, output, session) {
  selected <- reactiveVal(ids[1])
  observeEvent(input$observation_id, {
    id <- as.integer(input$observation_id)
    if (id %in% ids) selected(id)
  })
  select_clicked <- function(method, click) {
    point <- nearPoints(demo$coordinates[[method]], click, xvar = "dim_1", yvar = "dim_2",
                        threshold = 14, maxpoints = 1)
    if (nrow(point)) {
      selected(point$observation_id[1])
      updateSelectInput(session, "observation_id", selected = point$observation_id[1])
    }
  }
  observeEvent(input$famd_click, select_clicked("famd", input$famd_click))
  observeEvent(input$umap_click, select_clicked("umap", input$umap_click))
  evidence <- reactive(neighborhood(selected()))
  points <- function(method) plot_data(method, selected(), req(input$partition), evidence())
  for (method in names(methods)) local({
    projection <- method
    output[[paste0(projection, "_plot")]] <- renderPlot(draw_projection(points(projection), projection),
                                                       res = 96)
    output[[paste0(projection, "_score")]] <- renderUI({
      count <- sum(evidence()[[projection]])
      tags$span(class = "score", sprintf("%d / %d preserved (%s)", count, k, percent(count / k)))
    })
  })
  output$evidence_table <- renderTable({
    e <- evidence()
    data.frame("Gower rank" = e$rank, "Observation ID" = e$observation_id,
               FAMD = ifelse(e$famd, "Preserved", "Lost"), UMAP = ifelse(e$umap, "Preserved", "Lost"),
               check.names = FALSE)
  }, striped = TRUE, hover = TRUE, digits = 0)
  output$summary_table <- renderTable({
    s <- demo$scores$summary
    data.frame(Projection = unname(methods), Mean = percent(s[, "mean"]),
               Median = percent(s[, "median"]), Minimum = percent(s[, "minimum"]),
               "10th percentile" = percent(s[, "p10"]), check.names = FALSE)
  })
}

app <- shinyApp(ui, server)
if (direct_launch) runApp(app, host = "127.0.0.1", launch.browser = FALSE) else app
