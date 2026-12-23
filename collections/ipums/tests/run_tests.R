#!/usr/bin/env Rscript
# Offline unit tests for collections/ipums (synthetic tables + chart text + staleness + window logic).
# Usage: Rscript collections/ipums/tests/run_tests.R

suppressPackageStartupMessages({
  library(data.table)
  library(dplyr)
  library(tidyr)
  library(jsonlite)
  library(yaml)
})

find_root <- function() {
  a <- commandArgs(FALSE)
  f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- if (length(f)) normalizePath(dirname(f)) else getwd()
  while (!file.exists(file.path(d, "collections/_shared/R/utils.R"))) {
    p <- dirname(d)
    if (p == d) stop("Project root not found")
    d <- p
  }
  d
}

ROOT <- find_root()
source(file.path(ROOT, "collections/_shared/R/utils.R"))
source(file.path(ROOT, "collections/_shared/R/registry.R"))
source(file.path(ROOT, "collections/cpi/R/checks.R"))
source(file.path(ROOT, "collections/ipums/R/charts.R"))
source(file.path(ROOT, "collections/ipums/R/collapse.R"))

passed <- 0L
check <- function(name, expr) {
  ok <- tryCatch({ force(expr); TRUE }, error = function(e) {
    stop(sprintf("FAIL [%s]: %s", name, conditionMessage(e)), call. = FALSE)
  })
  if (ok) { passed <<- passed + 1L; cat(sprintf("PASS  %s\n", name)) }
}

# 1. Trailing-12-calendar-month window logic with Oct 2025 gap and Dec 2025 duplication
check("annual_windows_nov_2026_and_oct_2025_gap", {
  all_d <- seq(as.Date("2024-01-01"), as.Date("2026-11-01"), by = "month")
  obs_d <- all_d[all_d != as.Date("2025-10-01")]
  w <- build_annual_windows(obs_d, 2024L, as.Date("2026-11-01"))
  stopifnot(setequal(unique(w$year), 2024:2026))
  stopifnot(w[year == 2024L]$months_observed[1L] == 12L)
  stopifnot(w[year == 2025L]$months_observed[1L] == 11L)   # Oct 2025 missing
  stopifnot(w[year == 2026L]$months_observed[1L] == 12L)   # Dec 2025..Nov 2026 = 12 full months
  stopifnot(w[year == 2026L]$label[1L] == "Dec 2025–Nov 2026")
  # Dec 2025 must appear in BOTH calendar 2025 and trailing-12 2026
  stopifnot(as.Date("2025-12-01") %in% w[year == 2025L]$date)
  stopifnot(as.Date("2025-12-01") %in% w[year == 2026L]$date)
})

# 2. December endpoint emits calendar year once (no duplicate 2026)
check("annual_windows_december_endpoint_no_duplicate", {
  obs_d <- seq(as.Date("2024-01-01"), as.Date("2026-12-01"), by = "month")
  obs_d <- obs_d[obs_d != as.Date("2025-10-01")]
  w <- build_annual_windows(obs_d, 2024L, as.Date("2026-12-01"))
  stopifnot(setequal(unique(w$year), 2024:2026))
  stopifnot(w[year == 2026L]$label[1L] == "2026")
  stopifnot(nrow(w[year == 2026L]) == 12L)
})

# 3. age_distribution returns TRUE data latest, never blindly `ref`
check("age_distribution_true_latest_not_ref", {
  bands <- AGE_BANDS
  syn <- bind_rows(
    tibble(group = "TOTAL", year = 2019L, age_band = bands, employment = 1e6,
           n_person_months = 1000L, share = rep(100 / 7, 7), population = "All employed",
           industry = "All industries", period_start = "2019-01-01", period_end = "2019-12-01",
           months_observed = 12L, label = "2019"),
    tibble(group = "TOTAL", year = 2026L, age_band = bands, employment = 1e6,
           n_person_months = 1000L, share = rep(100 / 7, 7), population = "All employed",
           industry = "All industries", period_start = "2025-10-01", period_end = "2026-09-01",
           months_observed = 11L, label = "Oct 2025–Sep 2026")
  )
  ch <- list(params = list(population = "All employed"))
  out <- BUILDERS$age_distribution(syn, ch, "2026-11")
  stopifnot(identical(out$latest, "2026-09"))  # MUST NOT say "2026-11"!
  stopifnot(grepl("Oct 2025–Sep 2026", out$caption))
})

# 4. cal_ma12 handles missing Oct 2025 by averaging 11 observed months, then 12 clean months at Nov 2026
check("cal_ma12_oct_2025_gap", {
  dates <- seq(as.Date("2024-01-01"), as.Date("2026-11-01"), by = "month")
  dates <- dates[dates != as.Date("2025-10-01")]
  vals <- rep(5.0, length(dates))
  m <- cal_ma12(dates, vals)
  stopifnot(all(is.na(m[1:10])))
  stopifnot(abs(m[dates == as.Date("2026-09-01")] - 5.0) < 1e-12)
  stopifnot(abs(m[dates == as.Date("2026-11-01")] - 5.0) < 1e-12)
})

# 4b. Seasonal factors recover a known pattern, ignore a level shift after training, and average 1
check("seasonal_factors_recover_known_pattern", {
  dates <- seq(as.Date("1992-01-01"), as.Date("2026-11-01"), by = "month")
  dates <- dates[dates != as.Date("2025-10-01")]
  mo <- as.integer(format(dates, "%m")); yr <- as.integer(format(dates, "%Y"))
  truth <- 1 + 0.1 * sin(2 * pi * (1:12) / 12); truth <- truth / mean(truth)
  level <- 1 + 0.01 * (yr - 1992) + 0.3 * (yr >= 2020)
  f <- seasonal_factors(dates, level * truth[mo], c(1992L, 2019L))
  stopifnot(max(abs(f - truth[mo])) < 1e-10, abs(mean(f[1:12]) - 1) < 1e-12)
  m3 <- cal_ma(dates, level * truth[mo] / f, 3L)
  stopifnot(all(is.na(m3[1:2])), abs(m3[dates == as.Date("2025-12-01")] - level[yr == 2025][1]) < 1e-10)
})

# 5. Chart registry & chart-text standard for all 25 charts
check("registry_chart_text_and_metadata", {
  reg <- load_registry(ROOT, "ipums")
  stopifnot(length(reg) == 25L)
  stopifnot(identical(reg[["ipums-construction-by-nativity"]]$units, "percent"))
  stopifnot(identical(reg[["ipums-job-finding-by-nativity"]]$max_lag_months, 1L))
  stopifnot(identical(reg[["ipums-telework-by-age"]]$max_lag_months, "annual"))
  for (ch in reg) {
    spec <- list(title = ch$title_neutral, subtitle = ch$subtitle, caption = ch$caption)
    v <- check_chart_text(spec, "Mike Konczal")
    if (length(v)) stop(ch$id, ": ", paste(v, collapse = "; "))
  }
})

# 6. Construction share builder produces percent in [0, 100] and reads period_end
check("construction_share_builder", {
  syn <- tibble(
    yr = c(2024L, 2025L, 2026L),
    F_for_share_con = c(0.304, 0.292, 0.271),
    period_start = c("2024-01-01", "2025-01-01", "2025-12-01"),
    period_end = c("2024-12-01", "2025-12-01", "2026-11-01"),
    months_observed = c(12L, 11L, 12L),
    label = c("2024", "2025", "Dec 2025–Nov 2026")
  )
  reg <- load_registry(ROOT, "ipums")
  ch <- reg[["ipums-construction-by-nativity"]]
  out <- BUILDERS[[ch$calc]](syn, ch, "2026-11")
  stopifnot(identical(out$latest, "2026-11"))
  stopifnot(abs(tail(out$csv$value, 1L) - 27.1) < 1e-9)
  v <- check_chart_text(list(subtitle = ch$subtitle, caption = out$caption), "Mike Konczal")
  stopifnot(length(v) == 0L)
})

# 7. Synthetic chunk-invariance test with warnings escalated to errors (guards against external-vector scoping bugs)
check("chunk_invariance_with_warn_as_error", {
  old_warn <- getOption("warn")
  on.exit(options(warn = old_warn), add = TRUE)
  options(warn = 2)
  set.seed(42L)
  n_rows <- 400L
  syn <- data.table(
    date = as.Date(sample(c("2025-11-01", "2025-12-01", "2026-01-01", "2026-02-01"), n_rows, TRUE)),
    YEAR = 2026L, STATEFIP = sample(c(1L, 6L, 36L, 48L), n_rows, TRUE),
    AGE = sample(16:65, n_rows, TRUE), SEX = sample(1:2, n_rows, TRUE),
    CITIZEN = sample(c(1L, 2L, 4L, 5L), n_rows, TRUE),
    EMPSTAT = sample(c(10L, 12L, 21L, 36L), n_rows, TRUE),
    EDUC = sample(c(73L, 81L, 111L), n_rows, TRUE),
    IND1990 = sample(c(60L, 641L, 812L), n_rows, TRUE),
    UHRSWORKT = sample(c(35L, 40L, 999L), n_rows, TRUE),
    WTFINL = runif(n_rows, 500, 3000)
  )
  syn[, `:=`(YEAR = as.integer(format(date, "%Y")),
             emp = as.integer(EMPSTAT %in% c(10L, 12L)),
             native = as.integer(CITIZEN %in% 1:3),
             foreign = as.integer(CITIZEN %in% 4:5),
             noncit = as.integer(CITIZEN == 5L))]
  agg_chunks <- function(sz) {
    idx_list <- split(seq_len(nrow(syn)), ceiling(seq_len(nrow(syn)) / sz))
    con_l <- lapply(idx_list, function(ii) {
      s <- copy(syn[ii])
      s[, `:=`(con = as.integer(emp == 1L & !is.na(IND1990) & IND1990 == 60L),
               prime = as.integer(AGE >= 25L & AGE <= 54L),
               male = as.integer(SEX == 1L),
               noba = as.integer(!is.na(EDUC) & EDUC > 1L & EDUC < 111L),
               uhrs_ok = as.integer(!is.na(UHRSWORKT) & UHRSWORKT < 997L),
               uhrs_val = fifelse(!is.na(UHRSWORKT) & UHRSWORKT < 997L, as.numeric(UHRSWORKT), 0))]
      s[, .(F_num = sum(WTFINL * con * foreign), F_den = sum(WTFINL * con),
            A_num = sum(WTFINL * con * native * prime * male), A_den = sum(WTFINL * native * prime * male)),
        by = .(date, yr = YEAR)]
    })
    st_l <- lapply(idx_list, function(ii) {
      s <- copy(syn[ii])
      s[, `:=`(pa = as.integer(AGE >= 25L & AGE <= 54L),
               menoba = as.integer(AGE >= 25L & AGE <= 54L & native == 1L & SEX == 1L & EDUC >= 2L & EDUC <= 110L))]
      s[, .(pa_pop = sum(WTFINL * pa), pa_nc_emp = sum(WTFINL * pa * emp * noncit),
            menoba_emp = sum(WTFINL * menoba * emp)), by = .(STATEFIP, date)]
    })
    list(
      con = rbindlist(con_l)[, lapply(.SD, sum), by = .(date, yr)][order(date, yr)],
      st  = rbindlist(st_l)[, lapply(.SD, sum), by = .(STATEFIP, date)][order(STATEFIP, date)]
    )
  }
  r1 <- agg_chunks(400L); r2 <- agg_chunks(37L)
  stopifnot(isTRUE(all.equal(r1$con, r2$con, tolerance = 1e-12)))
  stopifnot(isTRUE(all.equal(r1$st, r2$st, tolerance = 1e-12)))
})

check("prune_raw_keeps_latest_and_preserves_checksums", {
  source(file.path(ROOT, "collections/ipums/R/artifacts.R"))
  source(file.path(ROOT, "collections/ipums/scripts/prune_raw.R"))
  td <- tempfile("ipums_prune_test_")
  dir.create(td, recursive = TRUE)
  on.exit(unlink(td, recursive = TRUE, force = TRUE), add = TRUE)
  runs_dir <- file.path(td, "runs")
  cache_dir <- file.path(td, "extract_cache")
  latest_file <- file.path(td, "latest.txt")
  dir.create(file.path(cache_dir, "2026-11"), recursive = TRUE)
  writeLines("cached-bytes", file.path(cache_dir, "2026-11", "cps_00096.dat.gz"))

  make_run <- function(rid, ref, rehearsal = FALSE) {
    rd <- file.path(runs_dir, rid)
    dir.create(file.path(rd, "raw", "extract_a"), recursive = TRUE)
    dir.create(file.path(rd, "raw", "extract_b"), recursive = TRUE)
    writeLines("x,y\n1,2", file.path(rd, "nativity.csv"))
    writeLines("<ddi/>", file.path(rd, "raw", "extract_a", "cps_a.xml"))
    writeLines("big-raw-a", file.path(rd, "raw", "extract_a", "cps_a.dat.gz"))
    writeLines("<ddi/>", file.path(rd, "raw", "extract_b", "cps_b.xml"))
    writeLines("big-raw-b", file.path(rd, "raw", "extract_b", "cps_b.dat.gz"))
    write_json_pretty(list(run_id = rid, status = "complete", reference_month = ref, rehearsal = rehearsal),
                      file.path(rd, "manifest.json"))
    write_sums(rd)
    lock_dir(rd)
    rd
  }
  old_rd <- make_run("run-20261101T000000Z-aaaa", "2026-10")
  new_rd <- make_run("run-20261201T000000Z-bbbb", "2026-11")
  writeLines("run=run-20261201T000000Z-bbbb build=build-20261201T000001Z-cccc ref=2026-11", latest_file)

  res <- prune_ipums_raw(runs_dir, cache_dir, latest_file, dry_run = FALSE)
  stopifnot(identical(res$kept, "run-20261201T000000Z-bbbb"))
  stopifnot(identical(res$pruned_runs, "run-20261101T000000Z-aaaa"))
  stopifnot(identical(res$pruned_caches, "2026-11"))
  # Latest run keeps its raw .dat.gz intact
  stopifnot(file.exists(file.path(new_rd, "raw", "extract_a", "cps_a.dat.gz")))
  stopifnot(file.exists(file.path(new_rd, "raw", "extract_b", "cps_b.dat.gz")))
  verify_sums(new_rd)
  # Older run pruned .dat.gz but kept CSVs, XMLs, manifest (with raw_pruned_utc), and valid SHA256SUMS
  stopifnot(!file.exists(file.path(old_rd, "raw", "extract_a", "cps_a.dat.gz")))
  stopifnot(!file.exists(file.path(old_rd, "raw", "extract_b", "cps_b.dat.gz")))
  stopifnot(file.exists(file.path(old_rd, "nativity.csv")))
  stopifnot(file.exists(file.path(old_rd, "raw", "extract_b", "cps_b.xml")))
  stopifnot(!is.null(jsonlite::read_json(file.path(old_rd, "manifest.json"))$raw_pruned_utc))
  verify_sums(old_rd)
  # Cache removed
  stopifnot(!dir.exists(file.path(cache_dir, "2026-11")))
  # Cleanup unlock for temp removal
  unlock_dir(old_rd); unlock_dir(new_rd)
})

# 8. youth_ratio orders Bachelor's+ first (#0f5c66) and No bachelor's second (#d55e00), solid lines across all views
check("youth_ratio_series_order_and_colors", {
  dates <- seq(as.Date("1992-01-01"), as.Date("2026-11-01"), by = "month")
  dates <- dates[dates != as.Date("2025-10-01")]
  # Construct synthetic counts: overall u = 4%, college 22-27 u = 5% (1.25x), noncollege 22-27 u = 6.6% (1.65x)
  syn <- bind_rows(
    tibble(date = dates, age = 40L, educ = 111L, lf = 1000, unemp = 40),
    tibble(date = dates, age = 24L, educ = 111L, lf = 100, unemp = 5),
    tibble(date = dates, age = 24L, educ = 73L, lf = 100, unemp = 6.6)
  )
  # Overall u = (40 + 5 + 6.6) / 1200 = 51.6 / 1200 = 0.043
  exp_overall <- 51.6 / 1200
  reg <- load_registry(ROOT, "ipums")
  ch <- reg[["ipums-young-unemployment-relative"]]
  out <- BUILDERS$youth_ratio(syn, ch, "2026-11")
  check_ser <- function(ser) {
    stopifnot(length(ser) == 2L)
    stopifnot(identical(ser[[1]]$key, "s1"),
              identical(ser[[1]]$label, "Bachelor’s degree or higher"),
              identical(ser[[1]]$color, "#0f5c66"),
              is.null(ser[[1]]$dash))
    stopifnot(identical(ser[[2]]$key, "s2"),
              identical(ser[[2]]$label, "No bachelor’s degree"),
              identical(ser[[2]]$color, "#d55e00"),
              is.null(ser[[2]]$dash))
  }
  check_ser(out$spec$series)
  stopifnot(length(out$spec$views) == 3L)
  for (v in out$spec$views) check_ser(v$series)
  last_row <- out$spec$data[nrow(out$spec$data), ]
  stopifnot(abs(last_row$s1 - (0.05 / exp_overall)) < 1e-10)
  stopifnot(abs(last_row$s2 - (0.066 / exp_overall)) < 1e-10)
})

cat(sprintf("\nAll %d IPUMS tests passed.\n", passed))
