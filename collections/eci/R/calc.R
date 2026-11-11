# ECI transforms. Pure functions of a saved long table: no network, no files (except the frozen history), no globals.
#
# Source of truth for each rule is the repo BLS_ECI_Monthly_Numbers (scripts/02_ECI_analysis.R and 03_healthcare.R; the verbatim copy of the
# first is under support/legacy_snapshot/) and collections/eci/INVENTORY.md. The empirical definitions are the source's, including the
# ones the inventory flags (compounding BLS's one-decimal rates, hard-coded baselines and display starts, the SIC/NAICS overlap, headline
# CPI-U as the only deflator, the X-13 default specification and its positional dating).
# Departures, recorded in DECISIONS.md: data come from the BLS API rather than the ci flat files (the first refresh was compared value by
# value); series are pinned by ID; every ECI series must be contiguous at three-month spacing; the shaded gap between two lines is not drawn.
#
# DATING. A quarter is dated by its LAST month (2026 Q3 = 2026-09-01), the edition key and tidyusmacro's convention.

lag_k <- function(x, k) if (k >= length(x)) rep(NA_real_, length(x)) else c(rep(NA_real_, k), x[seq_len(length(x) - k)])
annualize_q <- function(v) 100 * ((1 + v / 100)^4 - 1)       # (1 + v/100)^4 - 1 on BLS's one-decimal 3-month change, in percent

# One ECI series, one row per quarter from its first to its latest value, contiguous at three-month spacing (checked).
series_quarterly <- function(long, id) {
  d <- long[long$series_id == id & !is.na(long$value), c("date", "value", "year", "period")]; d <- d[order(d$date), ]
  if (!nrow(d)) stop("Series ", id, " has no observations in this run.", call. = FALSE)
  if (anyDuplicated(d$date)) stop("Series ", id, " has a duplicate quarter.", call. = FALSE)
  if (!all(is_quarter_end(d$date))) stop("Series ", id, " has a date that is not a quarter-end month.", call. = FALSE)
  cal <- seq(d$date[1], d$date[nrow(d)], by = "3 months")
  if (length(cal) != nrow(d) || any(cal != d$date)) stop("Series ", id, " is not contiguous quarter by quarter (missing ", paste(quarter_label(cal[!cal %in% d$date]), collapse = ", "), "). Positional lags would not be calendar lags; build stopped.", call. = FALSE)
  d
}
# One monthly series on a complete calendar from its first to its last valued month: missing months are NA rows, so lag(value, k) is k calendar months back.
series_monthly <- function(long, id) {
  d <- long[long$series_id == id & !is.na(long$value), c("date", "value")]
  if (!nrow(d)) stop("Series ", id, " has no observations in this run.", call. = FALSE)
  cal <- data.frame(date = seq(min(d$date), max(d$date), by = "month")); cal$value <- d$value[match(cal$date, d$date)]; cal
}

# The frozen SIC history (eci_long.csv: the file stores the month AFTER quarter end, the source shifts it back one month: 1980-04-01 is 1980 Q1).
load_sic_3month <- function(path) {
  d <- read.csv(path, stringsAsFactors = FALSE); d <- d[d$type %in% "ECI Wage Growth (SIC)", ]
  if (!nrow(d) || !all(c("date", "value") %in% names(d))) stop("The frozen SIC 3-month history is missing or malformed: ", path, call. = FALSE)
  d$date <- seq_months(as.Date(d$date), -1); d <- d[order(d$date), c("date", "value")]
  if (!all(is_quarter_end(d$date)) || any(diff(d$date) < 80 | diff(d$date) > 93)) stop("The frozen SIC history is not contiguous quarter by quarter after the one-month shift.", call. = FALSE)
  d
}

# Context for the builders. Every series is cut at the reference quarter (ECI) or month (CPI-U) and structure-checked here: a duplicate,
# an unparseable value, or a missing quarter/month outside known_gaps stops the build. A series that does not reach the reference is left to
# the builders, which report PENDING.
make_context <- function(long, cfg, root, ref) {
  if (!is_quarter_end(ref)) stop("The reference month must be the last month of a quarter (03, 06, 09, 12); got ", format(ref, "%Y-%m"), ".", call. = FALSE)
  long <- long[long$date <= ref, ]
  f <- check_all_series(long, cfg, ref, structure_only = TRUE); err <- f[f$level == "error", ]
  if (nrow(err)) stop("Input check failed; build stopped. ", paste0(err$series_id, ": ", err$message, collapse = " | "), call. = FALSE)
  e <- cfg$series$eci
  list(cfg = cfg, root = root, ref = ref, long = long,
       eci = lapply(setNames(nm = names(e)), \(k) series_quarterly(long, e[[k]]$id)),
       cpi = series_monthly(long, cfg$series$cpi$cpi_u_sa$id),
       sic = load_sic_3month(file.path(root, "collections/eci", cfg$frozen$sic_3month)))
}
get_eci <- function(ctx, key) { x <- ctx$eci[[key]]; if (is.null(x)) stop("Unknown ECI series key: ", key); x }
stop_if_stale <- function(dates, ref, what) {
  last <- max(dates)
  if (last < ref) stop(what, " ends ", quarter_label(last), ", before reference quarter ", quarter_label(ref), ".", call. = FALSE)
}

# ---- seasonal adjustment of the NSA incentive-excluded series (02_ECI_analysis.R::seasonal_adjustment, lines 129-137) ---------------------------------
# The source: ts(values, start = c(min(year), 2), frequency = 4); seas(ts) with defaults (X-13ARIMA-SEATS); final(); dates from
# as.Date(as.yearmon(time(.))) shifted back ONE month. The ts is labelled as starting in Q2, the yearmon of a Q2 start is April, and the
# one-month shift lands on March, so the dates are right ONLY IF the first observation is a first-quarter value. The source's method is kept
# exactly; this function asserts that condition (and that the rows are contiguous, sorted and carry no annual rows) and that the resulting
# dates equal the rows' own dates, and stops otherwise. If the seasonal package or its X-13 binary is missing it stops: no other adjustment is substituted.
seasonal_adjust_incentive <- function(long, id) {
  for (p in c("seasonal", "zoo")) if (!requireNamespace(p, quietly = TRUE)) stop("Package '", p, "' is required for the X-13 seasonal adjustment and is not installed. No other adjustment is substituted.", call. = FALSE)
  d <- long[long$series_id == id & !is.na(long$value), ]; d <- d[order(d$date), ]
  if (!nrow(d)) stop("Series ", id, " has no observations in this run.", call. = FALSE)
  if (!identical(d$period[1], "Q01")) stop("X-13 dating condition failed: the first observation of ", id, " is ", d$year[1], " ", d$period[1], ", not a first-quarter value. The source's positional shift would date every adjusted value one or more quarters wrong; build stopped.", call. = FALSE)
  if (d$year[1] != min(d$year)) stop("X-13 dating condition failed: the first row is not in the earliest year.", call. = FALSE)
  if (!all(d$period %in% c("Q01", "Q02", "Q03", "Q04"))) stop("Series ", id, " carries a non-quarterly period; the time series would be corrupted.", call. = FALSE)
  cal <- seq(d$date[1], d$date[nrow(d)], by = "3 months"); if (length(cal) != nrow(d) || any(cal != d$date)) stop("Series ", id, " is not contiguous quarter by quarter; the time series would be misdated.", call. = FALSE)
  x <- ts(d$value, start = c(min(d$year), 2), frequency = 4)                  # as in the source, including the Q2 label
  m <- seasonal::seas(x); sa <- seasonal::final(m)                            # defaults, as in the source
  out <- data.frame(value = as.matrix(sa)[, 1], date = zoo::as.Date.yearmon(zoo::as.yearmon(time(sa))))   # the source calls as.Date() with zoo attached (library(xts)); the method is called explicitly here
  out$date <- seq_months(out$date, -1)
  if (nrow(out) != nrow(d) || any(out$date != d$date)) stop("X-13 dating check failed: the shifted dates of the adjusted series do not equal the rows' own dates; build stopped.", call. = FALSE)
  attr(out, "versions") <- list(seasonal = as.character(utils::packageVersion("seasonal")), x13binary = if (requireNamespace("x13binary", quietly = TRUE)) as.character(utils::packageVersion("x13binary")) else NA_character_)
  out
}

# Geometric average annual growth over the 2018 and 2019 quarters of an adjusted 3-month series (02_ECI_analysis.R:170-176):
# cumprod(1 + v/100) at the last quarter, to the power 1/(number of years), minus one. Needs all eight quarters.
incentive_baseline <- function(sa, years = 2018:2019) {
  w <- sa[as.integer(format(sa$date, "%Y")) %in% years, ]
  if (nrow(w) != 4L * length(years)) stop("The ", min(years), "-", max(years), " baseline holds ", nrow(w), " quarters, not ", 4L * length(years), ".", call. = FALSE)
  prod(1 + w$value / 100)^(1 / length(years)) - 1
}

# CPI-U change over k months, on the complete monthly calendar: (v / lag(v, k))^(12/k) - 1 (3-month annualized: k = 3, 12-month: k = 12).
cpi_change <- function(cpi, k) data.frame(date = cpi$date, cpi = (cpi$value / lag_k(cpi$value, k))^(12 / k) - 1)
