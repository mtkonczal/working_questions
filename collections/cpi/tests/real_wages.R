#!/usr/bin/env Rscript
suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(readr) })
root <- getwd()
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R"); for (f in c("snapshot", "calc", "charts", "checks")) source(file.path("collections/cpi/R", paste0(f, ".R")))
run <- load_run(root, "run-20261110T133246Z-19a4")
cfg <- yaml::read_yaml("collections/cpi/config.yml")
ctx <- make_context(run$cpi, cfg, root, as.Date("2026-10-01"))
reg <- load_registry(root, "cpi")
since <- build_real_wages(ctx, reg[["cpi-real-wages-since"]])
yoy <- build_real_wages(ctx, reg[["cpi-real-wages-yoy"]])
w <- read_csv("collections/cpi/support/real_wages_2026-11-10.csv", show_col_types = FALSE)
stopifnot(all(unlist(since$csv[since$csv$date == as.Date("2024-12-01"), c("all", "production")]) == 0))
stopifnot(since$summary$baseline == "2024-12-01", nrow(since$csv) == 23)
# Independent source-export parity, including the interpolated October YoY point.
for (group in c("All Employees", "Production and Nonsupervisory Workers")) {
  key <- if (group == "All Employees") "all" else "production"
  x <- w[w$series == group, ]
  stopifnot(max(abs(yoy$csv[[key]] - 100 * x$real_wages12m)) < 1e-10)
  baseline <- x$ahe[x$date == as.Date("2024-12-01")] / x$cpi_rate[x$date == as.Date("2024-12-01")]
  latest <- x[x$date == max(x$date), ]
  stopifnot(abs(tail(since$csv[[key]], 1) - 100 * ((latest$ahe / latest$cpi_rate) / baseline - 1)) < 1e-10)
}
stopifnot(length(check_chart_text(since$spec, cfg$display$byline)) == 0,
          length(check_chart_text(yoy$spec, cfg$display$byline)) == 0)
fails <- function(x) inherits(tryCatch(force(x), error = identity), "error")
stale <- ctx; stale$ref <- as.Date("2026-11-01")
stopifnot(fails(build_real_wages(stale, reg[["cpi-real-wages-since"]])))
wrong <- ctx; wrong$sa$value[wrong$sa$series_id == "CUSR0000SA0" & wrong$sa$date == ctx$ref] <- 1
stopifnot(fails(build_real_wages(wrong, reg[["cpi-real-wages-yoy"]])))
cat("PASS: December 2024 zero baseline; source YoY parity; cumulative level-ratio parity; chart text; stale wages and mismatched CPI rejected.\n")
