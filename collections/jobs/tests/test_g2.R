# Group G2 tests: jobs-diffusion-index, jobs-sahm-rule, jobs-jobs-table.
# Run: Rscript -e 'Sys.setenv(DASH_ROOT=".."); testthat::test_file("collections/jobs/tests/test_g2.R")'  (see jobs/provenance/g2.md)
# Parity tests evaluate the ORIGINAL statements, extracted verbatim from collections/jobs/support/legacy_snapshot/,
# on a frozen run. Only the network call is replaced by the frozen table.

suppressPackageStartupMessages({ library(testthat); library(dplyr); library(tidyr); library(lubridate); library(zoo); library(tibble) })
ROOT <- Sys.getenv("DASH_ROOT", unset = normalizePath(file.path(dirname(sys.frame(1)$ofile %||% "."), "../../..")))
source(file.path(ROOT, "collections/_shared/R/utils.R")); source(file.path(ROOT, "collections/jobs/R/checks.R")); source(file.path(ROOT, "collections/_shared/R/registry.R")); source(file.path(ROOT, "collections/jobs/R/registry.R"))
load_calc <- function(f) { e <- new.env(parent = globalenv()); sys.source(file.path(ROOT, "collections/jobs/R/calculations", f), e); e }
DIF <- load_calc("diffusion_index.R"); SAH <- load_calc("sahm_rule.R"); TAB <- load_calc("jobs_table.R")
SNAP <- file.path(ROOT, "collections/jobs/support/legacy_snapshot")
cfg <- yaml::read_yaml(file.path(ROOT, "collections/jobs/config.yml")); reg <- load_registry(ROOT, "jobs")

# Newest complete run whose manifest requested every series in `ids`.
g2_run <- function(ids) {
  runs <- sort(list.files(file.path(ROOT, "collections/jobs/data/runs"), pattern = "^run-"), decreasing = TRUE)
  for (r in runs) { mf <- file.path(ROOT, "collections/jobs/data/runs", r, "manifest.json"); if (!file.exists(mf)) next
    m <- jsonlite::fromJSON(mf, simplifyVector = FALSE)
    if (identical(m$status, "complete") && all(ids %in% names(m$series_requested))) return(r) }
  stop("No complete run contains: ", paste(ids, collapse = ", "))
}
load_run_long <- function(id) { d <- read.csv(file.path(ROOT, "collections/jobs/data/runs", id, "series_long.csv"), stringsAsFactors = FALSE)
  d$date <- as.Date(d$date); d$value <- as.numeric(d$value); d }
ids_dif <- "CES0500000021"; ids_sah <- c("LNS13000000", "LNS11000000")
ids_tab <- vapply(reg[["jobs-jobs-table"]]$series, function(s) s$id, "")
RUN <- g2_run(c(ids_dif, ids_sah, ids_tab)); LONG <- load_run_long(RUN)
# The reference month comes from the run, so a new release never makes these tests stale.
REF <- as.Date(paste0(substr(jsonlite::fromJSON(file.path(ROOT, "collections/jobs/data/runs", RUN, "manifest.json"))$reference_month, 1, 7), "-01"))

# Emulates blsR::get_n_series_table(tidy = TRUE): int year/month, one column per series; numeric when every
# value parses, character otherwise (shape confirmed against live blsR calls on 2026-11-05).
frozen_tidy <- function(long, ids) {
  w <- long[long$series_id %in% ids, ] |> mutate(year = year(date), month = month(date)) |>
    select(year, month, series_id, value_raw) |> pivot_wider(names_from = series_id, values_from = value_raw)
  w <- w[order(w$year, w$month), ]
  for (s in ids) { num <- suppressWarnings(as.numeric(w[[s]])); if (!any(is.na(num) & !is.na(w[[s]]))) w[[s]] <- num }
  w[, c("year", "month", ids)]
}
mk <- function(series, dates, vals) data.frame(series_id = series, date = as.Date(dates), value = vals,
  value_raw = ifelse(is.na(vals), "-", as.character(vals)), stringsAsFactors = FALSE)

# ============================ provenance =====================================
test_that("legacy snapshot files match their recorded hashes", {
  for (ln in readLines(file.path(SNAP, "SHA256SUMS_g2.txt"))) {
    expect_equal(sha256_file(file.path(SNAP, sub("^[^ ]+ +", "", ln))), sub(" .*", "", ln)) } })

test_that("registry series for the table equal the legacy tribble exactly (no drift)", {
  src <- readLines(file.path(SNAP, "16_jobs_chart.R")); i <- grep("^jobs_chart_series <- tribble", src)
  j <- i + which(src[(i + 1):length(src)] == ")")[1]
  env <- new.env(parent = globalenv()); library(tibble); eval(parse(text = src[i:j]), envir = env)
  expect_equal(sort(env$jobs_chart_series$series_id), sort(ids_tab))
  expect_equal(length(ids_tab), 30)
  # history start must cover the 12-month lookback for any reference month >= 2025
  for (id in c("jobs-jobs-table", "jobs-diffusion-index", "jobs-sahm-rule")) for (s in reg[[id]]$series)
    expect_lte(s$start_year, 2024 + 0 * 1) })

# ============================ diffusion index ================================
test_that("diffusion: adapted calculation equals the ORIGINAL statements on identical frozen input", {
  src <- readLines(file.path(SNAP, "02_unrate_jobs.R"))
  hdr <- src[grepl("^diffusion_start <-", src)]
  i <- grep("^diffusion_df <- unrate %>%", src); k <- grep("^# Headline follows the data", src) - 1
  env <- new.env(parent = globalenv())
  # Minimal legacy `unrate` panel: the legacy mutate line is `diffusion = CES0500000021 / 100`.
  tid <- frozen_tidy(LONG, ids_dif)
  env$unrate <- tid |> mutate(date = as.Date(paste0(year, "/", month, "/", 1)), diffusion = CES0500000021 / 100)
  eval(parse(text = c(hdr, src[i:k])), envir = env)
  mine <- DIF$diffusion_calc(to_wide_calendar(LONG, ids_dif))
  leg <- as.data.frame(env$diffusion_df[, c("date", "diffusion", "diffusion_3m")])
  expect_equal(nrow(leg), nrow(mine)); expect_equal(leg$date, mine$date)
  expect_equal(leg$diffusion, mine$diffusion, tolerance = 1e-12)
  expect_equal(leg$diffusion_3m, mine$diffusion_3m, tolerance = 1e-12)
  expect_equal(env$latest_diffusion$diffusion, tail(mine$diffusion[!is.na(mine$diffusion)], 1))
  expect_equal(env$latest_3m$diffusion_3m, tail(mine$diffusion_3m[!is.na(mine$diffusion_3m)], 1)) })

test_that("diffusion: a missing month is NA in every 3-month window it touches (no averaging across the gap)", {
  d <- seq(as.Date("2018-01-01"), by = "month", length.out = 10); v <- c(50, 52, 54, 56, NA, 60, 62, 64, 66, 68)
  out <- DIF$diffusion_calc(to_wide_calendar(mk("CES0500000021", d, v), "CES0500000021"))
  expect_equal(nrow(out), 10)                          # the missing month is still a row
  expect_true(all(is.na(out$diffusion_3m[c(5, 6, 7)])))   # windows ending May, Jun, Jul 2018 touch the gap
  expect_equal(out$diffusion_3m[8], mean(c(60, 62, 64)) / 100)
  # What the legacy row-based mean would have done (drop NA row, roll over rows): averages ACROSS the gap.
  legacy <- tibble(date = d, diffusion = v / 100) |> filter(!is.na(diffusion)) |> mutate(m = rollmean(diffusion, 3, align = "right", fill = NA))
  expect_false(is.na(legacy$m[legacy$date == as.Date("2018-06-01")]))   # legacy produced a value there; ours is NA by design
})

test_that("diffusion: equal adjacent values stay as separate calendar rows in the chart spec", {
  d <- seq(as.Date("2018-01-01"), by = "month", length.out = 8); v <- c(50, 50, 50, 52, 52, 51, 51, 51)
  out <- DIF$build_chart(mk("CES0500000021", d, v), reg[["jobs-diffusion-index"]], cfg, NULL)
  rows <- out$spec$data
  expect_equal(length(rows), 8)
  expect_equal(vapply(rows, function(r) r$date, ""), format(d))
  expect_equal(vapply(rows, function(r) r$diffusion, 0), v)       # no value suppressed or merged
  expect_equal(nrow(out$csv), 8) })

test_that("diffusion: economic invariants and interpretation text", {
  out <- DIF$build_chart(LONG, reg[["jobs-diffusion-index"]], cfg, NULL); s <- out$spec
  vals <- unlist(lapply(s$data, function(r) r$diffusion)); expect_true(all(vals >= 0 & vals <= 100))   # share-type index
  last3 <- tail(vals, 3); latest3 <- tail(unlist(lapply(s$data, function(r) r$diffusion_3m)), 1)
  expect_equal(latest3, mean(last3), tolerance = 1e-3)   # spec values are stored rounded to 4 decimals
  expect_false(grepl("more than half|fewer than half|majority of industries are", paste(s$title, s$subtitle), ignore.case = TRUE))
  expect_true(grepl("does not mean a majority", s$subtitle))
  expect_equal(s$ref_lines[[1]]$value, 50)
  expect_equal(out$summary$latest_observation, format(REF, "%Y-%m")) })

test_that("diffusion: stale or missing input cannot be current (check_series)", {
  ref <- REF; stale <- LONG[LONG$series_id == ids_dif & LONG$date < ref, ]
  expect_true("stale" %in% check_series(stale, ids_dif, ref)$check)
  expect_true("missing_series" %in% check_series(LONG[LONG$series_id != ids_dif, ], ids_dif, ref)$check)
  expect_equal(nrow(check_series(LONG, ids_dif, ref)), 0) })

# ============================ Sahm rule ======================================
legacy_sahm <- function(long) {
  src <- readLines(file.path(SNAP, "graphic_scripts.R")); i <- grep("^make_Sahm <- function", src)
  j <- i + which(src[(i + 1):length(src)] == "}")[1]
  env <- new.env(parent = globalenv()); eval(parse(text = src[i:j]), envir = env)
  tid <- frozen_tidy(long, ids_sah)
  # Legacy mutate statements from 02_unrate_jobs.R / 00_run_monthly.R: levels -> numeric, rate = unemployed / labor force.
  u <- tid |> mutate(LNS11000000 = as.numeric(LNS11000000), LNS13000000 = as.numeric(LNS13000000),
    unrate = LNS13000000 / LNS11000000, date = as.Date(paste0(year, "/", month, "/", 1)))
  env$make_Sahm(u |> rename(unemployment = unrate)) }

test_that("sahm: adapted calculation equals the ORIGINAL make_Sahm (values AND NA pattern) on frozen input", {
  leg <- legacy_sahm(LONG); mine <- SAH$sahm_calc_legacy(to_wide_calendar(LONG, ids_sah))
  expect_equal(leg$date, mine$date)
  expect_identical(is.na(leg$diff), is.na(mine$diff))
  expect_equal(leg$diff, mine$diff, tolerance = 1e-12)
  expect_equal(leg$unemp_ma3, mine$unemp_ma3, tolerance = 1e-12) })

test_that("sahm: legacy helper unit bug is real but only in unused fields; plotted 0.005 reference is correct", {
  leg <- legacy_sahm(LONG)
  expect_true(any(leg$diff >= 0.005, na.rm = TRUE))             # months at/above the 0.5 pp signal exist (2024)
  expect_false(any(leg$sahm_trigger, na.rm = TRUE))             # ...yet the helper's trigger (diff >= 0.5) never fires
  expect_true(all(leg$gap_to_trigger[!is.na(leg$gap_to_trigger)] > 0.4))   # gap_to_trigger ~0.5, not ~0.005
  expect_equal(SAH$SAHM_THRESHOLD, 0.005) })

test_that("sahm: the LEGACY rolling calculation is NA from 2025-10 through 2026-12 (documented fact; superseded by calendar windows)", {
  m <- SAH$sahm_calc_legacy(to_wide_calendar(LONG, ids_sah))
  expect_true(all(is.na(m$diff[m$date >= as.Date("2025-10-01") & m$date <= as.Date("2026-12-01")])))
  # Bounded: the legacy window clears the gap in January 2027, so later months may be defined again.
  expect_equal(max(m$date[!is.na(m$diff) & m$date <= as.Date("2026-12-01")]), as.Date("2025-09-01")) })

test_that("sahm: calendar-window method equals the legacy value in EVERY month where the legacy is defined", {
  w <- to_wide_calendar(LONG, ids_sah); leg <- SAH$sahm_calc_legacy(w); new <- SAH$sahm_calc(w); ok <- !is.na(leg$diff)
  expect_gt(sum(ok), 100)   # non-vacuous: a substantial span is compared
  expect_equal(new$diff[ok], leg$diff[ok], tolerance = 1e-12)
  expect_equal(new$unemp_ma3[!is.na(leg$unemp_ma3)], leg$unemp_ma3[!is.na(leg$unemp_ma3)], tolerance = 1e-12) })

test_that("sahm: calendar method is defined after the gap, NA only for the missing month itself, and never interpolates", {
  w <- to_wide_calendar(LONG, ids_sah); new <- SAH$sahm_calc(w)
  oct <- new$date == as.Date("2025-10-01")
  expect_true(is.na(new$diff[oct]) && is.na(new$unrate[oct]) && is.na(new$unemp_ma3[oct]))                              # no value for a month with no survey
  after <- new$date > as.Date("2025-10-01"); expect_false(any(is.na(new$diff[after])))     # defined for every later month
  # Independent hand computation for the latest month: mean of the last 3 rates minus the lowest of the prior 12 available 3-month averages.
  n <- nrow(new); r <- new$unrate; ma3_last <- mean(r[(n - 2):n])
  prior <- new$unemp_ma3[(n - 12):(n - 1)]; expect_equal(new$diff[n], ma3_last - min(prior, na.rm = TRUE), tolerance = 1e-12)
  expect_equal(sum(is.na(prior)), as.integer(as.Date("2025-10-01") %in% new$date[(n - 12):(n - 1)]))                                                        # exactly the missing month is skipped, not filled
  expect_equal(new$unrate[after & is.na(w$LNS13000000)], numeric(0)) })

test_that("sahm: minimum-observation rules (2 of 3 months, 10 of 12 averages) are enforced", {
  base <- data.frame(date = seq(as.Date("2020-01-01"), by = "month", length.out = 30)); base$LNS13000000 <- 4000 + (seq_len(30) %% 5) * 10; base$LNS11000000 <- 100000
  w1 <- base; w1$LNS13000000[20] <- NA                            # one missing month
  expect_false(is.na(SAH$sahm_calc(w1)$diff[21]))                 # month 21: window has 2 of 3, averages 11 of 12 -> defined
  w2 <- base; w2$LNS13000000[c(19, 20)] <- NA                     # two adjacent missing months
  expect_true(is.na(SAH$sahm_calc(w2)$diff[21]))                  # month 21 has only 1 of 3 -> NA, not guessed
  w3 <- base; w3$LNS13000000[c(10, 12, 14, 16)] <- NA             # scattered gaps leave <10 of 12 averages for later months
  expect_true(is.na(SAH$sahm_calc(w3)$diff[22])) })

test_that("sahm: the chart now builds from the frozen run with the latest value, and the caption discloses the method", {
  out <- SAH$build_chart(LONG, reg[["jobs-sahm-rule"]], cfg, NULL)
  expect_equal(out$summary$latest_observation, format(REF, "%Y-%m"))
  expect_equal(out$summary$sahm_pp, round(tail(SAH$sahm_calc(to_wide_calendar(LONG, ids_sah))$diff, 1) * 100, 2))
  expect_match(out$spec$caption, "calendar window"); expect_match(out$spec$caption, "No observation for October 2025")
  expect_equal(reg[["jobs-sahm-rule"]]$status, "migrated"); expect_equal(reg[["jobs-sahm-rule"]]$method_version, 2) })

test_that("sahm: before the gap the chart builds and matches the legacy value; units are percentage points", {
  pre <- LONG[LONG$date <= as.Date("2025-09-01"), ]
  out <- SAH$build_chart(pre, reg[["jobs-sahm-rule"]], cfg, NULL); leg <- legacy_sahm(pre)
  last_leg <- tail(leg$diff[!is.na(leg$diff)], 1)
  expect_equal(out$summary$sahm_pp, round(last_leg * 100, 2))
  expect_equal(out$summary$latest_observation, "2025-09")
  expect_equal(out$spec$ref_lines[[1]]$value, 0.5)             # 0.005 fraction == 0.5 percentage point
  d <- out$csv; expect_equal(d$sahm_pp, (d$ma3_pct - d$prior_12m_min_ma3_pct), tolerance = 1e-9)
  expect_true(all(d$unemployment_rate_pct[!is.na(d$unemployment_rate_pct)] > 2 & d$unemployment_rate_pct[!is.na(d$unemployment_rate_pct)] < 15)) })

test_that("sahm: unrate comes from unrounded levels, not the published rounded rate", {
  w <- to_wide_calendar(LONG, ids_sah); m <- SAH$sahm_calc(w)
  expect_equal(m$unrate, w$LNS13000000 / w$LNS11000000)
  expect_gt(length(unique(round(m$unrate[!is.na(m$unrate)], 3))), length(unique(round(m$unrate[!is.na(m$unrate)], 1)))) })

# ============================ jobs table =====================================
meta_tab <- do.call(rbind, lapply(reg[["jobs-jobs-table"]]$series, function(s) data.frame(series_id = s$id, industry = s$industry,
  level = s$level, data_type = s$data_type, stringsAsFactors = FALSE)))

test_that("table: adapted calculation equals the ORIGINAL make_jobs_chart data preparation on frozen input", {
  src <- readLines(file.path(SNAP, "16_jobs_chart.R"))
  i1 <- grep("^jobs_chart_series <- tribble", src); j1 <- i1 + which(src[(i1 + 1):length(src)] == ")")[1]
  i2 <- grep("^ces_data <- jobs_chart_wide", src); j2 <- grep("mutate\\(seasonal = \"S\"\\)", src)[1]
  f1 <- grep("^make_jobs_chart <- function", src); f2 <- grep("# Shared color domain", src) - 1
  env <- new.env(parent = globalenv()); eval(parse(text = src[i1:j1]), envir = env)
  env$jobs_chart_wide <- frozen_tidy(LONG, ids_tab)
  eval(parse(text = src[i2:j2]), envir = env)                    # legacy reshape into ces_data (verbatim)
  eval(parse(text = c(src[f1:f2], "  jobs_chart", "}")), envir = env)   # legacy prep, verbatim, returning before the gt styling
  leg <- as.data.frame(env$make_jobs_chart(env$ces_data))
  mine <- as.data.frame(TAB$jobs_table_calc(LONG, meta_tab)$table)
  leg <- leg[order(leg$industry_name), ]; mine <- mine[order(mine$industry_name), ]
  expect_equal(leg$industry_name, mine$industry_name); expect_equal(leg$series_id, mine$series_id)
  for (cc in c("change", "change_3mo_avg", "change_6mo_avg", "change_12mo_avg", "wage_growth_yoy"))
    expect_equal(leg[[cc]], mine[[cc]], tolerance = 1e-12, info = cc)
  expect_equal(as.character(leg$chart_type), as.character(mine$chart_type)) })

test_that("table: component sums and arithmetic hold in the actual data (thousands of jobs)", {
  w <- to_wide_calendar(LONG, ids_tab); lm <- max(w$date[!is.na(w$CES0000000001)]); at <- function(s, d) w[[s]][w$date == d]
  expect_lte(abs(at("CES0500000001", lm) - (at("CES0600000001", lm) + at("CES0800000001", lm))), 1)        # private = goods + services
  expect_lte(abs(at("CES0000000001", lm) - (at("CES0500000001", lm) + at("CES9091000001", lm) + at("CES9092000001", lm) + at("CES9093000001", lm))), 1)
  res <- TAB$jobs_table_calc(LONG, meta_tab); t <- res$table; r <- t[t$industry_name == "All jobs", ]
  expect_equal(r$change, at("CES0000000001", lm) - at("CES0000000001", lm %m-% months(1)))
  expect_equal(r$change_3mo_avg, round((at("CES0000000001", lm) - at("CES0000000001", lm %m-% months(3))) / 3))
  expect_true(all(t$wage_growth_yoy[!is.na(t$wage_growth_yoy)] > -0.05 & t$wage_growth_yoy[!is.na(t$wage_growth_yoy)] < 0.15))   # nominal AHE yoy sane
  expect_equal(res$last_month, REF) })

test_that("table: legitimate blank wages are reported separately from unexpectedly missing inputs", {
  res <- TAB$jobs_table_calc(LONG, meta_tab)
  expect_true(all(c("Federal", "State government", "Local government") %in% res$problems$wage_blank_structural))   # no AHE series exists
  expect_length(res$problems$employment_missing, 0); expect_length(res$problems$wage_missing_unexpected, 0)
  # Unexpectedly missing wage input (series exists, value absent at the latest month): flagged, NOT an error.
  bad <- LONG; bad$value[bad$series_id == "CES2000000003" & bad$date == REF] <- NA
  r2 <- TAB$jobs_table_calc(bad, meta_tab); expect_equal(r2$problems$wage_missing_unexpected, "Construction")
  expect_false("Construction" %in% r2$problems$wage_blank_structural)
  expect_error(TAB$build_chart(bad, reg[["jobs-jobs-table"]], cfg, NULL), NA)
  # Unexpectedly missing EMPLOYMENT input: error, and the industry is not silently dropped.
  bad2 <- LONG; bad2$value[bad2$series_id == "CES2000000001" & bad2$date == REF %m-% months(6)] <- NA   # 6-month lookback month
  r3 <- TAB$jobs_table_calc(bad2, meta_tab); expect_equal(r3$problems$employment_missing, "Construction")
  expect_equal(nrow(r3$table), nrow(res$table))
  expect_error(TAB$build_chart(bad2, reg[["jobs-jobs-table"]], cfg, NULL), "Unexpectedly missing employment inputs for: Construction") })

test_that("independence: building the table never changes another chart or leaves a global ces_data", {
  a1 <- jsonlite::toJSON(DIF$build_chart(LONG, reg[["jobs-diffusion-index"]], cfg, NULL)$spec, auto_unbox = TRUE, digits = NA)
  invisible(TAB$build_chart(LONG, reg[["jobs-jobs-table"]], cfg, NULL))
  a2 <- jsonlite::toJSON(DIF$build_chart(LONG, reg[["jobs-diffusion-index"]], cfg, NULL)$spec, auto_unbox = TRUE, digits = NA)
  expect_identical(a1, a2)
  expect_false(exists("ces_data", envir = globalenv()))
  # The table panel (30 supersector series) must not be mistaken for detailed-industry coverage:
  expect_true(all(meta_tab$level <= 3)); expect_lt(length(unique(meta_tab$industry)), 30) })

test_that("offline determinism: rebuilding each chart from the same run gives identical specs and CSVs", {
  for (id in c("jobs-diffusion-index", "jobs-jobs-table")) {
    e <- if (id == "jobs-diffusion-index") DIF else TAB
    a <- e$build_chart(LONG, reg[[id]], cfg, NULL); b <- e$build_chart(LONG, reg[[id]], cfg, NULL)
    expect_identical(jsonlite::toJSON(a$spec, auto_unbox = TRUE, digits = NA), jsonlite::toJSON(b$spec, auto_unbox = TRUE, digits = NA))
    expect_identical(a$csv, b$csv) } })
