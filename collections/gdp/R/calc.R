# GDP transforms. Pure functions of a saved table extract: no network, no files, no globals.
#
# Source of truth for each rule is the folder "R Projects/GDP" (00_summary.R, 01_real_gdp.R, 02_contribute_rgdp.R, 03_contribute_investment.R;
# verbatim copies under support/legacy_snapshot/) and collections/gdp/INVENTORY.md. The empirical definitions are the source's, including
# the ones the inventory flags (calendar-year baselines, compounding BEA's one-decimal rates, positional 4-quarter lags).
# Departures, recorded in DECISIONS.md: series are selected by table + SeriesCode + LineNo and the label and metric are checked;
# the build stops if a series skips a quarter, so a positional lag is always a calendar lag.
#
# DATING. A quarter is dated by its last month (2026 Q3 = 2026-09-01), the date getNIPAFiles gives it and the site's edition key.

seq_months <- function(d, k) { lt <- as.POSIXlt(d); lt$mon <- lt$mon + k; as.Date(lt) }
lag_k <- function(x, k) if (k >= length(x)) rep(NA_real_, length(x)) else c(rep(NA_real_, k), x[seq_len(length(x) - k)])
is_quarter_end <- function(d) format(d, "%m") %in% c("03", "06", "09", "12")
quarter_label <- function(d) sprintf("%s Q%d", format(d, "%Y"), (as.integer(format(d, "%m")) - 1L) %/% 3L + 1L)        # 2026-09-01 -> "2026 Q3"
estimate_label <- function(estimate) c(advance = "advance estimate", second = "second estimate", third = "third estimate")[[estimate]]

# Every quarter between the first and the last date must be present exactly once, three months apart.
assert_contiguous <- function(dates, what) {
  if (!length(dates)) stop(what, ": no observations.", call. = FALSE)
  if (!all(is_quarter_end(dates))) stop(what, ": a date is not a quarter-end month.", call. = FALSE)
  if (is.unsorted(dates, strictly = TRUE)) stop(what, ": dates are not strictly increasing (duplicate or unsorted quarters).", call. = FALSE)
  cal <- seq(dates[1], dates[length(dates)], by = "3 months")
  if (length(cal) != length(dates) || any(cal != dates)) {
    miss <- cal[!cal %in% dates]
    stop(what, ": quarterly dates are not contiguous (missing ", paste(quarter_label(utils::head(miss, 6)), collapse = ", "), if (length(miss) > 6) ", ..." else "",
         "). Positional lags would not be calendar lags; build stopped.", call. = FALSE)
  }
  invisible(TRUE)
}

# One series, one row per quarter, selected by table + SeriesCode + LineNo. Stops if the code is not on that line, if BEA has renamed it
# or changed its metric (checked, not used for selection), if a value is missing, or if a quarter is skipped.
pick_series <- function(tables, s, what = s$code) {
  d <- tables[tables$TableId == s$table & tables$SeriesCode == s$code & tables$LineNo == s$line, c("date", "Value", "SeriesLabel", "MetricName")]
  if (!nrow(d)) stop("Series ", s$code, " is not on line ", s$line, " of ", s$table, " in this run (", what, ").", call. = FALSE)
  for (f in c("SeriesLabel", "MetricName")) { got <- unique(d[[f]]); want <- s[[if (f == "SeriesLabel") "label" else "metric"]]
    if (length(got) != 1 || !identical(got, want)) stop("Series ", s$code, " (", s$table, ":", s$line, ") has ", if (f == "SeriesLabel") "label" else "metric", " '", paste(got, collapse = "' / '"),
      "', expected '", want, "'. BEA may have renamed or moved the line; check config.yml before building.", call. = FALSE) }
  d <- d[order(d$date), ]
  if (anyNA(d$Value)) stop("Series ", s$code, " (", s$table, ":", s$line, ") has missing values.", call. = FALSE)
  assert_contiguous(d$date, paste0(s$code, " (", s$table, ":", s$line, ")"))
  data.frame(date = d$date, value = d$Value)
}

# Context for the builders: every configured series, resolved once, cut off at the reference quarter (a run fetched after a later release
# still builds the quarter it was asked for; the manifest records the file's own latest period).
make_context <- function(tables, cfg, root, ref, estimate) {
  if (!is_quarter_end(ref)) stop("The reference month must be the last month of a quarter (03, 06, 09, 12); got ", format(ref, "%Y-%m"), ".", call. = FALSE)
  if (!estimate %in% unlist(cfg$estimates)) stop("estimate must be one of: ", paste(unlist(cfg$estimates), collapse = ", "), ".", call. = FALSE)
  tables <- tables[tables$date <= ref, ]
  s <- cfg$series
  list(cfg = cfg, root = root, ref = ref, estimate = estimate,
       growth = lapply(setNames(nm = names(s$growth)), \(k) pick_series(tables, s$growth[[k]], paste("growth", k))),
       levels = lapply(setNames(nm = names(s$levels)), \(k) pick_series(tables, s$levels[[k]], paste("levels", k))),
       contributions = lapply(setNames(nm = names(s$contributions)), \(k) pick_series(tables, s$contributions[[k]], paste("contributions", k))))
}

# Compound annual growth over whole calendar years from BEA's published (one-decimal) annualized quarterly rates
# (01_real_gdp.R:56-62 and 206-212): each quarter's factor is (1 + rate/100)^(1/4); the product over the quarters is raised to 1/(number of
# years) and reduced by one. Every quarter of every year must be present: a partial year is not a compound ANNUAL rate.
baseline_cagr <- function(df, years, what) {
  w <- df[as.integer(format(df$date, "%Y")) %in% years, ]
  if (nrow(w) != 4L * length(years) || anyNA(w$value)) stop("Baseline ", paste(years, collapse = "-"), " is incomplete for ", what, " (", nrow(w), " of ", 4L * length(years), " quarters in this run).", call. = FALSE)
  prod((1 + w$value / 100)^(1 / 4))^(1 / length(years)) - 1
}

# Change from the same quarter one year earlier, from levels (01_real_gdp.R:307-325): value / lag(value, 4) - 1, positional lag.
yoy_change <- function(df) data.frame(date = df$date, yoy = df$value / lag_k(df$value, 4) - 1)
