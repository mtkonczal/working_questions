# jobs-blue-collar-trend. Legacy 05_goods_loglines.R (sha256 ad7118c7...). CES, SA, thousands.
# Five blue-collar components; per-series log-linear trend, lm(log(employment) ~ date), calibrated on
# proj_start..proj_end (2022-12-01..2024-12-01) and projected from proj_start onward. The trend is a
# DESCRIPTIVE extrapolation of the calibration window, not a counterfactual or an identified effect.
# logLinearProjection is vendored (g3_loglinear.R) from tidyusmacro 0.3.0.

BC_PROJ_START <- as.Date("2022-12-01")
BC_PROJ_END   <- as.Date("2024-12-01")

# Load the vendored helper into THIS file's environment (build.R sources calc files into a fresh env).
if (!exists("logLinearProjection", mode = "function")) {
  .bc_root <- get0("root", envir = globalenv(), ifnotfound = Sys.getenv("DASH_ROOT"))
  source(file.path(.bc_root, "collections/jobs/R/calculations/g3_loglinear.R"), local = TRUE)
}

bc_components <- function(wide, proj_start = BC_PROJ_START, proj_end = BC_PROJ_END) {
  wide |>
    dplyr::transmute(
      date,
      mining_logging = CES1000000001, construction = CES2000000001, manufacturing = CES3000000001,
      transportation_warehousing = CES4300000001, utilities = CES4422000001
    ) |>
    tidyr::pivot_longer(-date, names_to = "series", values_to = "value") |>
    dplyr::mutate(series = dplyr::recode(series,
      mining_logging = "Mining and Logging", construction = "Construction", manufacturing = "Manufacturing",
      transportation_warehousing = "Transportation and Warehousing", utilities = "Utilities")) |>
    dplyr::group_by(series) |>
    dplyr::mutate(project = logLinearProjection(date, value, proj_start, proj_end)) |>
    dplyr::ungroup()
}

# Legacy: sum over series of (projection - actual) at EACH series' own latest date, na.rm = TRUE.
bc_total_gap <- function(components) {
  components |>
    dplyr::group_by(series) |>
    dplyr::slice_max(date, n = 1, with_ties = FALSE) |>
    dplyr::ungroup() |>
    dplyr::summarize(total_gap = sum(project - value, na.rm = TRUE)) |>
    dplyr::pull(total_gap)
}

build_chart <- function(long, chart, cfg, run) {
  ids <- vapply(chart$series, \(s) s$id, character(1))
  comp <- bc_components(to_wide_calendar(long, ids))
  gap_k <- bc_total_gap(comp)
  pal <- cfg$display$palette; red <- "#B23A48"
  short <- c("Mining and Logging" = "mining_logging", "Construction" = "construction", "Manufacturing" = "manufacturing",
             "Transportation and Warehousing" = "transportation_warehousing", "Utilities" = "utilities")
  disp <- comp |> dplyr::filter(date >= BC_PROJ_START)          # legacy display window
  w <- disp |> dplyr::mutate(k = short[series]) |>
    tidyr::pivot_wider(id_cols = date, names_from = k, values_from = c(value, project), names_glue = "{k}_{.value}")
  # columns: <k>_value, <k>_project
  facets <- lapply(names(short), function(lbl) { k <- short[[lbl]]
    list(id = k, label = lbl, series = list(
      list(key = paste0(k, "_value"), label = "Employment", color = pal$navy),
      list(key = paste0(k, "_project"), label = "Log-linear trend (Dec 2022-Dec 2024)", color = red, dash = "6,4"))) })
  keys <- unlist(lapply(short, \(k) c(paste0(k, "_value"), paste0(k, "_project"))))
  latest <- max(comp$date[!is.na(comp$value)])
  spec <- list(
    schema = 1L, id = chart$id, type = "line", title = chart$title_neutral,
    subtitle = sprintf("Employment levels, thousands, with a log-linear trend fitted to Dec 2022-Dec 2024 and projected forward. At %s the five components together are %s jobs %s the projected trend (sum of per-series gaps, rounded to the nearest thousand).",
      format(latest, "%B %Y"), format(abs(round(gap_k * 1000, -3)), big.mark = ","), if (gap_k >= 0) "below" else "above"),
    caption = paste0("BLS, Current Employment Statistics, seasonally adjusted. Trend is descriptive, not a counterfactual. ", cfg$display$byline, "."),
    facets = facets,
    legend = list(list(label = "Employment", color = pal$navy), list(label = "Log-linear trend (Dec 2022-Dec 2024)", color = red, dash = "6,4")),
    y = list(decimals = 0), show_latest = TRUE,
    windows = list(list(id = "1y", label = "1 Year", months = 12), list(id = "2025", label = "Since Jan 2025", start = "2025-01-01"),
                   list(id = "all", label = "Since Dec 2022", start = NULL)),
    default_window = "all",
    data = lapply(seq_len(nrow(w)), function(i) { r <- list(date = format(w$date[i]))
      for (k in keys) r[[k]] <- if (is.na(w[[k]][i])) NULL else round(w[[k]][i], 4); r })
  )
  csv <- as.data.frame(w[, c("date", keys)])
  list(spec = spec, csv = csv,
       summary = list(latest_observation = format(latest, "%Y-%m"), total_gap_to_trend_thousands = round(gap_k, 1)))
}
