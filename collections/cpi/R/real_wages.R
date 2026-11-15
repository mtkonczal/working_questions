# Offline port of 0_run_analysis.R (since January 2025) and 9_real_wages_yoy.R.
# The dated source export is a frozen supplemental input, hashed with each build.
build_real_wages <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg
  path <- file.path(ctx$root, "collections/cpi/support", p$input)
  provenance <- jsonlite::fromJSON(sub("\\.csv$", ".json", path))
  if (!identical(sha256_file(path), provenance$sha256)) stop("Wage export hash does not match its provenance.")
  w <- readr::read_csv(path, show_col_types = FALSE)
  labels <- c("All Employees", "Production and Nonsupervisory Workers")
  if (!setequal(unique(w$series), labels) || anyDuplicated(w[c("series", "date")])) stop("Unexpected or duplicate wage series.")
  w <- w[order(w$series, w$date), ]
  for (label in labels) {
    x <- w[w$series == label, ]
    if (max(x$date) != ctx$ref) stop("Wage export ends ", max(x$date), "; refresh the wage supplement for ", ctx$ref, ".")
    if (!identical(x$date, seq(min(x$date), max(x$date), by = "month"))) stop("Wage export has missing calendar months.")
  }
  deflator <- ctx$sa[ctx$sa$series_id == "CUSR0000SA0", c("date", "value")]
  j <- merge(w, deflator, by = "date", all.x = TRUE)
  if (anyNA(j$value) || any(abs(j$cpi_rate - j$value) > 1e-9)) stop("Wage export CPI does not match the selected CPI snapshot.")
  if (anyNA(w[c("ahe", "cpi_rate")]) || any(w$ahe <= 0 | w$cpi_rate <= 0)) stop("Invalid wage or CPI levels.")
  real <- w$ahe / w$cpi_rate
  if (any(abs(real - w$real_wages) > 1e-10)) stop("Source real wage ratio does not match its levels.")
  w$real <- real
  # Both groups use CPI-U, exactly as in the source, including production workers.
  # This differs from the CPI-W convention in BLS's production-worker real earnings release.
  lagged <- w[c("series", "date", "real")]; lagged$date <- seq_months(lagged$date, 12); names(lagged)[3] <- "lag_real"
  checked <- dplyr::left_join(w, lagged, by = c("series", "date"))
  known <- !is.na(checked$lag_real)
  if (any(abs(checked$real[known] / checked$lag_real[known] - 1 - checked$real_wages12m[known]) > 1e-10)) stop("Source year-over-year values do not match calendar-month ratios.")
  base <- as.Date(p$base_month %||% "2024-12-01")
  keys <- c("all", "production"); out <- data.frame(date = sort(unique(w$date)))
  for (i in seq_along(labels)) {
    x <- w[w$series == labels[i], ]
    if (p$mode == "since") {
      b <- x$real[x$date == base]
      if (length(b) != 1 || is.na(b)) stop("Wage baseline month is absent.")
      values <- 100 * (x$real / b - 1)
    } else values <- 100 * x$real_wages12m
    out[[keys[i]]] <- values[match(out$date, x$date)]
  }
  out <- out[out$date >= as.Date(p$display_start), ]
  subtitle <- if (p$mode == "since") "Cumulative percent change in CPI-adjusted average hourly earnings." else "Year-over-year percent change in CPI-adjusted average hourly earnings."
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = subtitle,
    caption = paste0("BLS/FRED, seasonally adjusted. October 2025 CPI interpolated. ", cfg$display$byline, "."),
    series = list(list(key = "all", label = labels[1], color = pal(cfg)$navy),
                  list(key = "production", label = labels[2], color = pal(cfg)$coral)),
    y = list(suffix = "%", decimals = 1, signed = TRUE), show_latest = TRUE,
    ref_lines = list(list(value = 0, label = if (p$mode == "since") paste0(format(base, "%B %Y"), " = 0%") else "", color = pal(cfg)$navy)),
    windows = std_windows(if (p$mode == "since") paste("Since", format(base, "%B %Y")) else "Since 2024"), default_window = "max",
    data = rows_of(out, keys))
  list(spec = spec, csv = out, summary = list(latest_observation = format(ctx$ref, "%Y-%m"),
    all_pct = tail(out$all, 1), production_pct = tail(out$production, 1),
    baseline = if (p$mode == "since") format(base) else NULL, supplemental_input = p$input,
    input_sha256 = provenance$sha256, deflator = "CUSR0000SA0", earnings_series = provenance$earnings_series))
}
