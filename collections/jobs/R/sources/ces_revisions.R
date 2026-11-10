# CES monthly revisions (BLS cesnaicsrev page). Validation + normalization.
# Network/scraping happens in collections/jobs/python/scrape_revisions.py via collections/jobs/scripts/refresh_revisions.R.
#
# Estimate maturity (the key rule): for reference month M, the release that publishes M also
# publishes: 1st estimate for M, 2nd estimate for M-1, 3rd estimate for M-2. So M-1 must have no
# 3rd estimate and M must have no 2nd/3rd. A feed holding the newest first estimate while lacking
# the newly revised earlier months is STALE even though its newest row date looks current.

REV_NUM_COLS <- c("sa_1st", "sa_2nd", "sa_3rd", "sa_rev_2nd_minus_1st", "sa_rev_3rd_minus_2nd",
                  "sa_rev_3rd_minus_1st", "nsa_1st", "nsa_2nd", "nsa_3rd", "nsa_rev_2nd_minus_1st",
                  "nsa_rev_3rd_minus_2nd", "nsa_rev_3rd_minus_1st")
REV_TOL <- 1   # thousands. Published revision = difference of ROUNDED estimates, so +/-1 is rounding;
               # frozen 2026-10-02 data: 569 rows, max |diff| = 1 (one case), none above.

# Same normalization as legacy load_revisions_data(): keep the row with the most non-NA estimates
# per (year, month_num). Pure function of the supplied table.
normalize_revisions <- function(df) {
  df |>
    dplyr::mutate(non_na_count = rowSums(!is.na(dplyr::select(df, dplyr::starts_with("sa_"), dplyr::starts_with("nsa_"))))) |>
    dplyr::arrange(year, month_num, non_na_count) |>
    dplyr::group_by(year, month_num) |>
    dplyr::slice_tail(n = 1) |>
    dplyr::ungroup() |>
    dplyr::select(-non_na_count)
}

validate_revisions <- function(df, reference_month, sa_chart_only = FALSE) {
  out <- list()
  add <- function(level, check, msg) out[[length(out) + 1]] <<- data.frame(level = level, check = check, message = msg, stringsAsFactors = FALSE)
  need <- c("date", "year", "month_num", REV_NUM_COLS)
  miss <- setdiff(need, names(df))
  if (length(miss)) { add("error", "missing_columns", paste("Missing:", paste(miss, collapse = ", "))); return(do.call(rbind, out)) }
  df$date <- as.Date(df$date)
  bad <- REV_NUM_COLS[!vapply(df[REV_NUM_COLS], is.numeric, logical(1))]
  if (length(bad)) { add("error", "non_numeric_columns", paste("Not numeric:", paste(bad, collapse = ", "))); return(do.call(rbind, out)) }   # arithmetic below needs numbers
  if (anyDuplicated(df[c("year", "month_num")])) add("error", "duplicate_periods", "Duplicate (year, month) rows.")
  cal <- seq(min(df$date), max(df$date), by = "month")
  gaps <- setdiff(cal, df$date)
  if (length(gaps)) add("warn", "calendar_gap", paste("Months absent:", paste(format(as.Date(gaps, origin = "1970-01-01"), "%Y-%m"), collapse = ", ")))
  M <- as.Date(reference_month); M1 <- seq(M, by = "-1 month", length.out = 2)[2]; M2 <- seq(M, by = "-1 month", length.out = 3)[3]
  val <- function(col, d) { v <- df[[col]][df$date == d]; if (length(v) == 1) v else NA_real_ }
  need_est <- list(c("sa_1st", format(M)), c("sa_2nd", format(M1)), c("sa_3rd", format(M2)))
  for (n in need_est) if (is.na(val(n[1], as.Date(n[2]))))
    add("error", "stale_or_missing_estimate", sprintf("%s for %s is missing: feed does not yet reflect the %s release.", n[1], substr(n[2], 1, 7), format(M, "%Y-%m")))
  for (n in list(c("nsa_1st", format(M)), c("nsa_2nd", format(M1)), c("nsa_3rd", format(M2)))) if (is.na(val(n[1], as.Date(n[2]))))
    add("warn", "missing_nsa_estimate", sprintf("%s for %s is missing.", n[1], substr(n[2], 1, 7)))
  # Maturity conflation: estimates that cannot exist yet.
  if (!is.na(val("sa_2nd", M)) || !is.na(val("sa_3rd", M))) add("error", "maturity_conflict", sprintf("%s has a 2nd/3rd estimate: feed is ahead of the requested reference month.", format(M, "%Y-%m")))
  if (!is.na(val("sa_3rd", M1))) add("error", "maturity_conflict", sprintf("%s has a 3rd estimate: feed is ahead of the requested reference month.", format(M1, "%Y-%m")))
  if (any(df$date > M & rowSums(!is.na(df[REV_NUM_COLS])) > 0)) add("warn", "ahead_of_reference", "Rows exist after the requested reference month.")
  # Revision arithmetic: published revisions must equal differences of the estimates (+/- rounding).
  arith <- list(c("sa_rev_2nd_minus_1st", "sa_2nd", "sa_1st"), c("sa_rev_3rd_minus_2nd", "sa_3rd", "sa_2nd"), c("sa_rev_3rd_minus_1st", "sa_3rd", "sa_1st"),
                c("nsa_rev_2nd_minus_1st", "nsa_2nd", "nsa_1st"), c("nsa_rev_3rd_minus_2nd", "nsa_3rd", "nsa_2nd"), c("nsa_rev_3rd_minus_1st", "nsa_3rd", "nsa_1st"))
  for (a in arith) { x <- df[[a[1]]] - (df[[a[2]]] - df[[a[3]]]); k <- which(!is.na(x) & abs(x) > REV_TOL)
    # An SA chart never uses NSA estimates. Keep their discrepancies visible
    # without treating them as errors in the chart-specific check.
    level <- if (sa_chart_only && startsWith(a[1], "nsa_")) "warn" else "error"
    if (length(k)) add(level, "revision_arithmetic", sprintf("%s differs from %s - %s by more than %d for %s", a[1], a[2], a[3], REV_TOL, paste(format(df$date[k], "%Y-%m"), collapse = ", "))) }
  if (!length(out)) data.frame(level = character(), check = character(), message = character()) else do.call(rbind, out)
}

# Load a retained ces_revisions run for build.R (--aux-run). Verifies integrity first.
# Returns list(manifest, revisions (normalized), dir). Status is NOT reinterpreted here: build.R
# marks dependent charts pending unless manifest$status is "complete".
load_ces_revisions_run <- function(root, run_id) {
  d <- file.path(root, "collections/jobs/data/runs", run_id)
  if (!dir.exists(d)) stop("Aux run not found: ", run_id)
  for (ln in readLines(file.path(d, "SHA256SUMS"))) {
    if (sha256_file(file.path(d, sub("^[^ ]+ ", "", ln))) != sub(" .*", "", ln)) stop("Aux run integrity check FAILED: ", run_id) }
  m <- jsonlite::fromJSON(file.path(d, "manifest.json"), simplifyVector = FALSE)
  if (!identical(m$kind, "ces_revisions")) stop("Aux run ", run_id, " has unsupported kind: ", m$kind)
  rev <- if (file.exists(file.path(d, "revisions.csv"))) normalize_revisions(read.csv(file.path(d, "revisions.csv"), stringsAsFactors = FALSE)) else NULL
  list(manifest = m, revisions = rev, dir = d, sums_sha256 = sha256_file(file.path(d, "SHA256SUMS")))
}
