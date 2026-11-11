# JOLTS transforms. Pure functions of a saved long table: no network, no files, no globals.
#
# Source of truth for each rule is the sibling repo BLS-JOLTS-Analysis (01_monthly_analysis.R, scripts/02_jolts_scripts.R) and, for
# openings against unemployed, the jobs repo's 15_openings_vs_unemployed.R; see collections/jolts/INVENTORY.md. The empirical
# definitions are the source's, including the ones the inventory flags (matching efficiency as coded, the baseline windows).
# Departures, recorded in DECISIONS.md: data come from the BLS API rather than the jt flat files and FRED (same published values);
# series are pinned by ID; every series is laid on a complete monthly calendar, so a missing month is an explicit NA.

# One series on a complete monthly calendar from its first to its last valued month: data.frame(date, value). Missing months are NA rows.
series_calendar <- function(long, id) {
  d <- long[long$series_id == id & !is.na(long$value), c("date", "value")]
  if (!nrow(d)) stop("Series ", id, " has no observations in this run.", call. = FALSE)
  cal <- data.frame(date = seq(min(d$date), max(d$date), by = "month"))
  cal$value <- d$value[match(cal$date, d$date)]
  cal
}

# Context for the builders. JOLTS series are cut at the reference month; CPS series at reference month + cfg$cps_months_ahead
# (CPS runs about a month ahead of JOLTS; the source's openings-against-unemployed chart lets the unemployed line run past openings).
# Structural problems (duplicates, unparseable values, months missing outside known_gaps) stop the build here; a series that does
# not reach the reference month is left to the builders, which report PENDING.
make_context <- function(long, cfg, root, ref) {
  s <- all_series(cfg); cps_ids <- s$id[s$family == "cps"]
  cps_end <- seq_months(ref, as.integer(cfg$cps_months_ahead %||% 1))
  long <- long[(long$series_id %in% cps_ids & long$date <= cps_end) | (!long$series_id %in% cps_ids & long$date <= ref), ]
  f <- check_all_series(long, cfg, ref, structure_only = TRUE); err <- f[f$level == "error", ]
  if (nrow(err)) stop("Input check failed; build stopped. ", paste0(err$series_id, ": ", err$message, collapse = " | "), call. = FALSE)
  # Months BLS flags preliminary (footnote P), per series: the latest JOLTS month is preliminary until the next release revises it.
  prelim <- lapply(setNames(nm = s$id), \(id) long$date[long$series_id == id & grepl("P", long$footnote_codes)])
  list(cfg = cfg, root = root, ref = ref, series = lapply(setNames(nm = s$id), \(id) series_calendar(long, id)), preliminary = prelim)
}
# Caption note when the reference month is preliminary in any of the JOLTS series a chart uses.
preliminary_note <- function(ctx, ids) if (any(vapply(ids, \(id) ctx$ref %in% ctx$preliminary[[id]], TRUE))) " Latest month preliminary." else ""
get_series <- function(ctx, id) { x <- ctx$series[[id]]; if (is.null(x)) stop("Series ", id, " is not pinned in config.yml."); x }
stop_if_stale <- function(x, ref, what) {
  last <- max(x$date[!is.na(x$value)])
  if (last < ref) stop(what, " ends ", format(last, "%Y-%m"), ", before reference month ", format(ref, "%Y-%m"), ".", call. = FALSE)
}

# Arithmetic mean of the monthly values over an inclusive window (scripts/02_jolts_scripts.R:59-64). Every month of the window must
# be present with a value: the source's mean() would return NA otherwise, and a partial baseline is not the stated baseline.
baseline_mean <- function(x, start, end, what) {
  start <- as.Date(start); end <- as.Date(end); w <- x[x$date >= start & x$date <= end, ]
  n <- length(seq(start, end, by = "month"))
  if (nrow(w) != n || anyNA(w$value)) stop("Baseline ", format(start, "%Y-%m"), " to ", format(end, "%Y-%m"), " is incomplete for ", what, ".", call. = FALSE)
  mean(w$value)
}

# The unemployment rate as the source carries it: the published one-decimal rate as a FRACTION, joined onto JOLTS dates (left join).
urate_on <- function(ctx, dates) { u <- get_series(ctx, ctx$cfg$series$cps$unrate$id); u$value[match(dates, u$date)] / 100 }

# Guard on the July 2017 to June 2018 variant (01_monthly_analysis.R:63-65): twelve months, mean unemployment within 0.1 pp of the target.
check_unrate_window <- function(ctx, start, end, target) {
  d <- seq(as.Date(start), as.Date(end), by = "month"); u <- urate_on(ctx, d)
  if (length(d) != 12 || anyNA(u) || !(abs(mean(u) - target) < 0.001))
    stop(sprintf("Unemployment check failed for the baseline window %s to %s: %d months, mean %.4f, expected within 0.001 of %.3f.",
                 format(as.Date(start), "%Y-%m"), format(as.Date(end), "%Y-%m"), length(d), mean(u), target), call. = FALSE)
  mean(u)
}

# Matching efficiency (scripts/02_jolts_scripts.R:248-254), as coded:
#   ME = hires / (urate^alpha * job_openings^(1 - alpha)), alpha = 0.4, then divided by its December 2019 value.
# hires and job_openings are total private RATES in percent; urate is the total civilian unemployment rate as a fraction.
# The normalization removes the scale. A month without an unemployment rate is NA (October 2025): a gap, not an interpolated point.
matching_efficiency <- function(ctx, alpha = 0.4, base = as.Date("2019-12-01")) {
  j <- ctx$cfg$series$jolts; h <- get_series(ctx, j$hires_rate$id); v <- get_series(ctx, j$openings_rate$id)
  if (!identical(h$date, v$date)) stop("Hires and job openings rates do not cover the same months.", call. = FALSE)
  d <- data.frame(date = h$date, hires = h$value, job_openings = v$value, urate = urate_on(ctx, h$date))
  d$matching_efficiency <- d$hires / ((d$urate^alpha) * d$job_openings^(1 - alpha))
  b <- d$matching_efficiency[d$date == base]
  if (length(b) != 1 || is.na(b)) stop("Matching efficiency has no value for the index base month ", format(base, "%Y-%m"), ".", call. = FALSE)
  d$matching_efficiencyN <- d$matching_efficiency / b
  d
}

# Openings against unemployed (jobs repo 15_openings_vs_unemployed.R:17-43): both in millions (thousands / 1000), full join on date.
openings_vs_unemployed <- function(ctx) {
  o <- get_series(ctx, ctx$cfg$series$jolts$openings_level$id); u <- get_series(ctx, ctx$cfg$series$cps$unemployed$id)
  d <- merge(data.frame(date = u$date, unemployed = u$value / 1000), data.frame(date = o$date, openings = o$value / 1000), by = "date", all = TRUE)
  d[order(d$date), ]
}
