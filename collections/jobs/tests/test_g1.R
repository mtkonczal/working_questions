# G1 acceptance tests: headline payrolls/revisions + unemployment rate.
# Run: DASH_ROOT=<project root> Rscript -e 'testthat::test_file("collections/jobs/tests/test_g1.R")'
# Parity tests execute the ORIGINAL legacy statements, extracted verbatim from the preserved
# snapshots in collections/jobs/support/legacy_snapshot/, on frozen inputs. Only the network call is replaced.

suppressPackageStartupMessages({ library(testthat); library(dplyr); library(tidyr); library(lubridate); library(readr); library(scales) })
find_root <- function() { d <- Sys.getenv("DASH_ROOT", unset = getwd()); d <- normalizePath(d)
  while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("root not found"); d <- p }; d }
ROOT <- find_root()
source(file.path(ROOT, "collections/_shared/R/utils.R")); source(file.path(ROOT, "collections/jobs/R/checks.R")); source(file.path(ROOT, "collections/_shared/R/registry.R")); source(file.path(ROOT, "collections/jobs/R/registry.R"))
source(file.path(ROOT, "collections/jobs/R/sources/ces_revisions.R")); source(file.path(ROOT, "collections/jobs/R/calculations/headline_revisions.R"))

SNAP <- file.path(ROOT, "collections/jobs/support/legacy_snapshot")
REV_CSV <- file.path(SNAP, "bls_ces_monthly_revisions_scraped_2026-10-02.csv")   # frozen legacy input (scraped 2026-10-02)
FIX <- read.csv(file.path(ROOT, "collections/jobs/tests/fixtures/g1_headline6_long.csv"), stringsAsFactors = FALSE)
FIX$date <- as.Date(FIX$date); FIX$value <- as.numeric(FIX$value)
SIX <- c("LNS13000000", "LNS11000000", "CES0500000021", "CES0000000001", "CES0000000010", "CES9091000001")

# Emulates blsR::get_n_series_table(tidy = TRUE): int year/month; a series column is numeric unless any
# value is non-numeric (the API's "-"), in which case it stays character. Shape confirmed against live
# blsR calls on 2026-11-05 (CPS columns chr, CES columns num).
emulate_blsR_tidy <- function(long) {
  w <- long |> mutate(year = year(date), month = month(date)) |> select(year, month, series_id, value_raw) |>
    pivot_wider(names_from = series_id, values_from = value_raw) |> arrange(year, month)
  for (s in setdiff(names(w), c("year", "month"))) { num <- suppressWarnings(as.numeric(w[[s]])); if (!any(is.na(num) & !is.na(w[[s]]))) w[[s]] <- num }
  w
}
frozen_tidy <- emulate_blsR_tidy(FIX)

src_lines <- function(f) readLines(file.path(SNAP, f))
block <- function(src, from, to) { i <- grep(from, src)[1]; j <- grep(to, src)[1] - 1; stopifnot(!is.na(i), !is.na(j), j >= i); src[i:j] }

# Legacy loader, verbatim except the network call -> frozen table.
legacy_loader <- (function() {
  s <- src_lines("00_run_monthly.R")
  i0 <- grep("^load_headline_jobs_data <- function\\(\\) \\{", s); i <- i0 + which(grepl("get_n_series_table\\(", s[(i0 + 1):length(s)]))[1]
  j <- i + which(s[(i + 1):length(s)] == "  ) %>%")[1]; k <- j + which(s[(j + 1):length(s)] == "}")[1]
  eval(parse(text = paste(c("function(frozen_tidy) {", "  frozen_tidy %>%", s[(j + 1):k]), collapse = "\n")))
})()
legacy_rev_loader <- (function() {
  s <- src_lines("00_run_monthly.R"); i <- grep("^load_revisions_data <- function", s); k <- i + which(s[(i + 1):length(s)] == "}")[1]
  eval(parse(text = paste(s[i:k], collapse = "\n")))
})()

legacy_unrate <- legacy_loader(frozen_tidy)

# ---- Parity: loader (diffusion / federal / nonfederal / unrate definitions) -------------------------
test_that("ported loader definitions equal the ORIGINAL load_headline_jobs_data() statements on identical input", {
  mine <- headline_jobs_calc(to_wide_calendar(FIX, SIX))
  expect_equal(nrow(mine), nrow(legacy_unrate))               # no missing CES/CPS calendar months in this window
  cols <- c("unrate", "diffusion", "ces", "federal", "nonfederal", "CES0000000001", "CES0000000010", "CES9091000001")
  expect_equal(as.data.frame(mine[cols]), as.data.frame(legacy_unrate[cols]), tolerance = 1e-12)
  expect_equal(mine$date, legacy_unrate$date)
})

test_that("economic invariants on the headline loader definitions", {
  m <- headline_jobs_calc(to_wide_calendar(FIX, SIX)) |> filter(!is.na(ces), !is.na(federal), !is.na(nonfederal))
  expect_equal(m$ces, m$federal + m$nonfederal, tolerance = 1e-9)                     # total change = federal + nonfederal change
  expect_true(all(m$diffusion >= 0 & m$diffusion <= 1))                                # diffusion index is a share
  u <- m$unrate[!is.na(m$unrate)]; expect_true(all(u > 0.02 & u < 0.16))             # a rate, not a percent or a level
  pandemic <- m$date >= as.Date("2020-03-01") & m$date <= as.Date("2020-12-01")
  expect_true(all(abs(m$ces[!pandemic]) < 3000))                                      # thousands of jobs per month outside the pandemic
  expect_true(min(m$ces) < -19000 && min(m$ces) > -23000)                             # April 2020 is about -20.5 MILLION jobs = -20,500 in thousands (unit check)
})

# ---- Parity: left panel (revisions, pace, revision sentence) ----------------------------------------
test_that("payroll panel calculations equal the ORIGINAL 01_initial_tweet.R statements on identical frozen inputs", {
  s <- src_lines("01_initial_tweet.R")
  env <- new.env(); env$revisions_df <- legacy_rev_loader(REV_CSV); env$unrate <- legacy_unrate
  hdr <- s[grepl("^(min_months_shown|ur_months_shown|ur_label_start) <-", s)]
  code <- c(hdr, block(s, "^rev_available <- revisions_df", "^# Pace comparison"), block(s, "^prior_year <- focus_year", "^pos <- position_dodge"),
            block(s, "^latest_jobs <- revisions_long", "^latest_unrate <-"), block(s, "^rev_value <- revisions_df", "^rev_direction <-"))
  suppressWarnings(eval(parse(text = paste(code, collapse = "\n")), envir = env))

  rev_mine <- normalize_revisions(read.csv(REV_CSV, stringsAsFactors = FALSE)); rev_mine$date <- as.Date(rev_mine$date)
  mine <- payroll_panel_calc(rev_mine, legacy_unrate[, c("date", "CES0000000001")])
  expect_equal(mine$focus_year, env$focus_year)
  expect_equal(mine$plot_months$date, env$plot_months$date)
  expect_equal(mine$prior_avg, env$prior_avg, tolerance = 1e-12); expect_equal(mine$ytd_avg, env$ytd_avg, tolerance = 1e-12)
  expect_equal(mine$rev_sum, env$rev_sum); expect_equal(mine$latest_jobs, env$latest_jobs)
  expect_equal(mine$rev_value$rev_value, env$rev_value$rev_value)
  # Normalizer equals the legacy loader on the same file:
  dcols <- setdiff(names(env$revisions_df), c("scraped_at", "source_url"))   # text/timestamp typing differs between read.csv and readr; data columns must be identical
  expect_equal(as.data.frame(rev_mine)[dcols], as.data.frame(mutate(env$revisions_df, date = as.Date(date)))[dcols], ignore_attr = TRUE)
})

# ---- Parity: right panel -----------------------------------------------------------------------------
test_that("unemployment panel equals the ORIGINAL right-panel statements on identical input", {
  s <- src_lines("01_initial_tweet.R"); env <- new.env(); env$unrate <- legacy_unrate
  hdr <- s[grepl("^(min_months_shown|ur_months_shown|ur_label_start) <-", s)]
  eval(parse(text = paste(c(hdr, block(s, "^unrate_plot <- unrate %>%", "^ur_span <-")), collapse = "\n")), envir = env)
  mine <- unrate_panel_calc(headline_jobs_calc(to_wide_calendar(FIX, SIX)))
  expect_equal(mine$date, env$unrate_plot$date); expect_equal(mine$unrate, env$unrate_plot$unrate, tolerance = 1e-12)
  expect_equal(mine$nudge_dir, env$unrate_plot$nudge_dir)
  expect_equal(nrow(mine), 23)   # 24-month window containing the October 2025 gap -> 23 observed months
})

# ---- Revisions validation: freshness, maturity, arithmetic -----------------------------------------
frozen_rev <- function() { d <- read.csv(REV_CSV, stringsAsFactors = FALSE); d$date <- as.Date(d$date); normalize_revisions(d) }
M <- as.Date("2026-09-01")

test_that("the frozen 2026-10-02 feed is valid for reference month 2026-09 and stale for 2026-10", {
  expect_false(any(validate_revisions(frozen_rev(), M)$level == "error"))
  f <- validate_revisions(frozen_rev(), as.Date("2026-10-01"))
  expect_true(any(f$level == "error" & f$check == "stale_or_missing_estimate"))      # a newer release must not be satisfied by an older feed
})

test_that("a feed with the newest first estimate but NO newly revised earlier months is stale", {
  d <- frozen_rev(); d$sa_2nd[d$date == as.Date("2026-08-01")] <- NA; d$sa_rev_2nd_minus_1st[d$date == as.Date("2026-08-01")] <- NA
  f <- validate_revisions(d, M)
  expect_true(any(f$check == "stale_or_missing_estimate" & grepl("sa_2nd", f$message)))
  expect_true(max(d$date[!is.na(d$sa_1st)]) == M)                                    # newest row date alone looks current
  d2 <- frozen_rev(); d2$sa_3rd[d2$date == as.Date("2026-07-01")] <- NA
  expect_true(any(validate_revisions(d2, M)$check == "stale_or_missing_estimate"))
})

test_that("estimates that cannot exist yet are flagged (maturity conflation)", {
  d <- frozen_rev(); d$sa_3rd[d$date == as.Date("2026-08-01")] <- 5     # 3rd estimate for the month getting its 2nd
  expect_true(any(validate_revisions(d, M)$check == "maturity_conflict"))
  d <- frozen_rev(); d$sa_2nd[d$date == M] <- 7
  expect_true(any(validate_revisions(d, M)$check == "maturity_conflict"))
})

test_that("an NSA discrepancy stays visible and cannot mask an SA discrepancy", {
  d <- frozen_rev()
  d$nsa_rev_2nd_minus_1st[d$date == as.Date("2026-07-01")] <- 999
  expect_true("error" %in% validate_revisions(d, M)$level)
  expect_identical(validate_revisions(d, M, sa_chart_only = TRUE)$level, "warn")
  d$sa_rev_2nd_minus_1st[d$date == as.Date("2026-07-01")] <- 999
  expect_true("error" %in% validate_revisions(d, M, sa_chart_only = TRUE)$level)
})

test_that("revision arithmetic, duplicates, columns and types are checked", {
  d <- frozen_rev(); d$sa_rev_2nd_minus_1st[d$date == as.Date("2026-07-01")] <- 999
  expect_true(any(validate_revisions(d, M)$check == "revision_arithmetic"))
  d <- frozen_rev(); expect_true("duplicate_periods" %in% validate_revisions(rbind(d, d[nrow(d), ]), M)$check)
  expect_true("missing_columns" %in% validate_revisions(frozen_rev()[, -which(names(frozen_rev()) == "sa_3rd")], M)$check)
  d <- frozen_rev(); d$sa_1st <- as.character(d$sa_1st); expect_true("non_numeric_columns" %in% validate_revisions(d, M)$check)
  d <- frozen_rev(); d <- d[d$date != as.Date("2020-04-01"), ]; expect_true("calendar_gap" %in% validate_revisions(d, M)$check)
})

# ---- Independent reconciliation against the API series --------------------------------------------------
test_that("latest 1st/2nd/3rd estimates reconcile to the current-vintage CES level changes", {
  lvl <- to_wide_calendar(FIX, "CES0000000001")
  rec <- reconcile_revisions_to_levels(frozen_rev(), lvl)
  expect_equal(nrow(rec), 3); expect_true(all(abs(rec$diff) <= HL_REV_TOL))
  bad <- lvl; bad$CES0000000001[bad$date == M] <- bad$CES0000000001[bad$date == M] + 40      # corrupt the newest level by 40k
  expect_true(any(abs(reconcile_revisions_to_levels(frozen_rev(), bad)$diff) > HL_REV_TOL))
})

test_that("build_chart returns PENDING rather than a chart when the sources disagree or the feed is missing", {
  cfg <- yaml::read_yaml(file.path(ROOT, "collections/jobs/config.yml")); ch <- load_registry(ROOT, "jobs")[["jobs-payroll-revisions"]]
  long <- FIX[FIX$series_id == "CES0000000001", ]
  expect_error(build_chart(long, ch, cfg, NULL, aux = NULL), "^PENDING:")
  long$value[long$date == M] <- long$value[long$date == M] + 40
  expect_error(build_chart(long, ch, cfg, NULL, aux = list(revisions = frozen_rev(), manifest = list(run_id = "x"))), "^PENDING: scraped revisions disagree")
})

# ---- Chart content --------------------------------------------------------------------------------------------
test_that("spec carries first/second/third ESTIMATES distinct from today's revised monthly change", {
  cfg <- yaml::read_yaml(file.path(ROOT, "collections/jobs/config.yml")); ch <- load_registry(ROOT, "jobs")[["jobs-payroll-revisions"]]
  out <- build_chart(FIX[FIX$series_id == "CES0000000001", ], ch, cfg, NULL, aux = list(revisions = frozen_rev(), manifest = list(run_id = "frozen")))
  rows <- do.call(rbind, lapply(out$spec$data, \(r) data.frame(date = as.Date(r$date), a = r$sa_1st %||% NA, b = r$sa_2nd %||% NA, c = r$sa_3rd %||% NA)))
  fz <- frozen_rev(); j <- match(rows$date, fz$date)
  expect_equal(rows$a, fz$sa_1st[j]); expect_equal(rows$b, fz$sa_2nd[j]); expect_equal(rows$c, fz$sa_3rd[j])
  lvl <- to_wide_calendar(FIX, "CES0000000001"); chg <- lvl$CES0000000001 - lag(lvl$CES0000000001)
  differ <- sum(abs(chg[match(rows$date, lvl$date)] - rows$a) > 1, na.rm = TRUE)
  expect_gt(differ, 5)                                                                 # first prints are NOT today's revised changes
  expect_equal(out$spec$series[[1]]$label, "1st estimate"); expect_equal(out$spec$type, "grouped_column")
  expect_true(is.na(out$summary$ytd_avg_k) || out$summary$ytd_avg_k == round(out$summary$ytd_avg_k))
})

test_that("unemployment chart: missing CPS month stays a null row; rate is the unrounded ratio of levels", {
  cfg <- yaml::read_yaml(file.path(ROOT, "collections/jobs/config.yml")); ch <- load_registry(ROOT, "jobs")[["jobs-unemployment-rate"]]
  out <- build_chart(FIX[FIX$series_id %in% c("LNS13000000", "LNS11000000"), ], ch, cfg, NULL)
  oct <- Filter(\(r) r$date == "2025-10-01", out$spec$data); expect_length(oct, 1); expect_null(oct[[1]]$unrate)
  last <- out$spec$data[[length(out$spec$data)]]
  u <- FIX$value[FIX$series_id == "LNS13000000" & FIX$date == as.Date(last$date)]; lf <- FIX$value[FIX$series_id == "LNS11000000" & FIX$date == as.Date(last$date)]
  expect_equal(last$unrate, 100 * u / lf, tolerance = 1e-5)
  expect_equal(out$spec$default_window, "24m"); expect_equal(out$spec$windows[[1]]$months, 24)
})

# ---- Offline Python scraper replay (pinned environment) -------------------------------------------------------
test_that("the pinned-environment scraper reproduces the retained run's CSV from its saved HTML, offline", {
  runs <- list.files(file.path(ROOT, "collections/jobs/data/runs"), pattern = "^revrun-", full.names = TRUE)
  runs <- Filter(\(r) { m <- jsonlite::fromJSON(file.path(r, "manifest.json")); identical(m$fetch$fetch_method, "curl_cffi:chrome120") && identical(m$status, "complete") }, runs)
  skip_if(length(runs) == 0, "no live complete ces_revisions run retained")
  r <- runs[length(runs)]; py <- file.path(ROOT, "collections/jobs/python/.venv/bin/python"); skip_if(!file.exists(py))
  out <- file.path(tempdir(), "replay"); dir.create(out)
  st <- system2(py, c(file.path(ROOT, "collections/jobs/python/scrape_revisions.py"), "--out-dir", out, "--html-file", file.path(r, "raw/cesnaicsrev.html")), stdout = FALSE, stderr = FALSE)
  expect_equal(st, 0)
  a <- read.csv(file.path(out, "revisions.csv")); b <- read.csv(file.path(r, "revisions.csv"))
  cols <- setdiff(names(a), "scraped_at"); expect_equal(a[cols], b[cols])
  expect_equal(jsonlite::fromJSON(file.path(out, "fetch.json"))$raw_sha256, jsonlite::fromJSON(file.path(r, "fetch.json"))$raw_sha256)
})

test_that("the retained revisions run is immutable, hashed, and credential-free", {
  runs <- list.files(file.path(ROOT, "collections/jobs/data/runs"), pattern = "^revrun-", full.names = TRUE); skip_if(length(runs) == 0)
  r <- runs[length(runs)]
  for (ln in readLines(file.path(r, "SHA256SUMS"))) expect_equal(sha256_file(file.path(r, sub("^[^ ]+ ", "", ln))), sub(" .*", "", ln))
  expect_equal(file.access(file.path(r, "manifest.json"), 2)[[1]], -1)
  key <- Sys.getenv("BLS_KEY"); if (nzchar(key)) for (f in list.files(r, recursive = TRUE, full.names = TRUE))
    expect_false(any(grepl(key, readLines(f, warn = FALSE, encoding = "UTF-8"), fixed = TRUE)), info = f)
})
