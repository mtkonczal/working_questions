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

# ---- vintage comparison (revisions) --------------------------------------------------------------------------------------------------------------
# Two saved runs of the SAME quarter, read from their raw BEA files (not from gdp_tables.csv.gz, which keeps only four tables). Offline.
# Stops unless `prior` is an EARLIER estimate of the same quarter than `cur`: a revision is only meaningful between two vintages of one quarter.
# Run id of the estimate just before cur_run's (second -> advance, third -> second): the newest complete, non-rehearsal saved run of the same quarter.
previous_estimate_run <- function(root, cur_run) {
  runs <- file.path(root, "collections/gdp/data/runs")
  mf <- function(id) jsonlite::fromJSON(file.path(runs, id, "manifest.json"), simplifyVector = FALSE)
  mc <- mf(cur_run); want <- c(second = "advance", third = "second")[mc$estimate]
  if (is.na(want)) stop("The ", mc$estimate, " estimate is the first of its quarter: there is no earlier estimate to compare with.", call. = FALSE)
  ids <- sort(list.files(runs, pattern = "^run-"))
  ids <- Filter(\(id) { if (!file.exists(file.path(runs, id, "manifest.json"))) return(FALSE)
    m <- mf(id); identical(m$reference_month, mc$reference_month) && identical(m$estimate, unname(want)) && !isTRUE(m$rehearsal) && identical(m$status, "complete") }, ids)
  if (!length(ids)) stop("No saved ", want, "-estimate run for ", mc$reference_month, ": the revision cannot be computed.", call. = FALSE)
  ids[length(ids)]
}
vintage_pair <- function(root, cur_run, prior_run, table_ids) {
  if (is.null(cur_run)) stop("This chart compares saved runs and needs this run's id.", call. = FALSE)
  rd <- function(id) file.path(root, "collections/gdp/data/runs", id)
  if (!dir.exists(rd(prior_run))) stop("Prior run ", prior_run, " is not in collections/gdp/data/runs.", call. = FALSE)
  bad <- verify_run_hashes(rd(prior_run)); if (length(bad)) stop("Prior run ", prior_run, " failed its integrity check: ", paste(bad, collapse = ", "), call. = FALSE)
  mc <- jsonlite::fromJSON(file.path(rd(cur_run), "manifest.json"), simplifyVector = FALSE); mp <- jsonlite::fromJSON(file.path(rd(prior_run), "manifest.json"), simplifyVector = FALSE)
  if (!identical(mc$reference_month, mp$reference_month)) stop("Prior run covers ", mp$reference_month, ", this run ", mc$reference_month, "; a revision compares one quarter.", call. = FALSE)
  rank <- c(advance = 1, second = 2, third = 3)
  if (is.null(mp$estimate) || is.null(mc$estimate) || rank[[mp$estimate]] >= rank[[mc$estimate]])
    stop("Revision charts need an earlier estimate of the same quarter: this run is the ", mc$estimate, " estimate and prior run ", prior_run, " is the ", mp$estimate, " estimate.", call. = FALSE)
  if (isTRUE(mp$rehearsal) || isTRUE(mc$rehearsal)) stop("A rehearsal run cannot anchor a revision comparison.", call. = FALSE)
  ld <- function(id) extract_tables(read_nipa_raw(file.path(rd(id), GDP_RAW_DIR)), table_ids)
  list(cur = ld(cur_run), prior = ld(prior_run), cur_estimate = mc$estimate, prior_estimate = mp$estimate, prior_retrieved = mp$retrieved_date_local)
}
# Value of one configured series at date d (pick_series checks code, line, label and metric and contiguity).
vintage_value <- function(tables, s, d) { x <- pick_series(tables, s); v <- x$value[x$date == d]; if (length(v) != 1) stop("No value for ", s$code, " at ", format(d), call. = FALSE); v }
# Annualized nominal growth of the reference quarter from current-dollar levels.
vintage_nominal_growth <- function(tables, s, d) { x <- pick_series(tables, s); i <- which(x$date == d); if (length(i) != 1 || i < 2) stop("No prior quarter for ", s$code, call. = FALSE); 100 * ((x$value[i] / x$value[i - 1])^4 - 1) }
# Earlier quarters whose published values changed between vintages (BEA normally leaves them alone outside an annual update).
count_earlier_quarters_changed <- function(pair, d, table_ids) {
  a <- pair$prior[pair$prior$date < d & pair$prior$TableId %in% table_ids, c("TableId", "LineNo", "SeriesCode", "date", "Value")]
  b <- pair$cur[pair$cur$date < d & pair$cur$TableId %in% table_ids, c("TableId", "LineNo", "SeriesCode", "date", "Value")]
  m <- merge(a, b, by = c("TableId", "LineNo", "SeriesCode", "date"), suffixes = c(".p", ".c")); sum(abs(m$Value.p - m$Value.c) > 1e-9, na.rm = TRUE)
}

# ---- AI-related demand, net of imports ------------------------------------------------------------------------------------------------------------
# Contribution of one component to real GDP growth from its chained-dollar quantity and its current-dollar level (BEA's weights are the previous period's
# nominal shares): quarterly, annualized x4: sign * 400 * nominal(t-1) * (real(t)/real(t-1) - 1) / nominal GDP(t-1); over four quarters:
# sign * 100 * nominal(t-4) * (real(t)/real(t-4) - 1) / nominal GDP(t-4). Tested against BEA's published contributions (RMS ~0.005 pp).
ai_component <- function(tables, comp, gdp_nom) {
  r <- pick_series(tables, comp$real); n <- pick_series(tables, comp$nominal); g <- pick_series(tables, gdp_nom)
  d <- Reduce(function(a, b) merge(a, b, by = "date"), list(setNames(r, c("date", "real")), setNames(n, c("date", "nom")), setNames(g, c("date", "gdp")))); d <- d[order(d$date), ]
  assert_contiguous(d$date, paste("AI component", comp$name))
  sg <- comp$sign %||% 1
  d$q <- sg * 400 * lag_k(d$nom, 1) * (d$real / lag_k(d$real, 1) - 1) / lag_k(d$gdp, 1)
  d$y4 <- sg * 100 * lag_k(d$nom, 4) * (d$real / lag_k(d$real, 4) - 1) / lag_k(d$gdp, 4)
  d[, c("date", "q", "y4")]
}
ai_table_ids <- function(p) unique(c(p$gdp_nominal$table, unlist(lapply(p$components, \(c) c(c$real$table, c$nominal$table)))))
run_tables <- function(root, run_id, table_ids) { if (is.null(run_id)) stop("This chart reads a saved run and needs its run id.", call. = FALSE); extract_tables(read_nipa_raw(file.path(root, "collections/gdp/data/runs", run_id, GDP_RAW_DIR)), table_ids) }
