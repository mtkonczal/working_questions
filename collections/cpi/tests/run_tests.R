#!/usr/bin/env Rscript
# CPI rules that must hold every month. Offline. Run: Rscript collections/cpi/tests/run_tests.R
suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(readr); library(testthat) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)]); d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) d <- dirname(d); d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R")); for (f in c("snapshot", "calc", "charts", "checks", "review")) source(file.path(root, "collections/cpi/R", paste0(f, ".R")))
source(file.path(root, "collections/_shared/R/poll.R"))
cfg <- yaml::read_yaml(file.path(root, "collections/cpi/config.yml"))

mk <- function(item_code, item_name, seasonal, dates, values, weight = 100, effect = NA_real_) {
  tibble(series_id = paste0("CU", ifelse(seasonal == "S", "S", "U"), "R0000", item_code), item_code = item_code, item_name = item_name, seasonal = seasonal, area_code = "0000", periodicity_code = "R",
         period = sprintf("M%02d", as.integer(format(dates, "%m"))), date = dates, value = values, weight = weight, weight_12mo = weight, effect_1m = effect, effect_12m = effect)
}
months <- seq(as.Date("2025-06-01"), as.Date("2026-10-01"), by = "month")

test_that("horizons are matched by calendar month, never by row position", {
  d <- mk("SA0", "All items", "S", months, 100 + seq_along(months))
  d <- d[d$date != as.Date("2025-10-01"), ]                      # the row is ABSENT (BLS omits rows for intermittently priced items)
  x <- add_changes(d)
  nov <- x[x$date == as.Date("2025-11-01"), ]
  expect_true(is.na(nov$Pchange1))                               # Oct 2025 is not there: a positional lag() would have used Sep
  expect_true(is.na(x$Pchange3[x$date == as.Date("2026-01-01")]))  # 3 months back is Oct 2025
  expect_false(is.na(x$Pchange3[x$date == as.Date("2026-02-01")]))
  expect_equal(x$Pchange3[x$date == as.Date("2026-02-01")], d$value[d$date == as.Date("2026-02-01")] / d$value[d$date == as.Date("2025-11-01")] - 1)
})

test_that("single missing month is filled by the source geometric-mean rule, and only then", {
  d <- mk("SA0", "All items", "S", months[1:6], c(100, 110, NA, 121, 130, 140))
  expect_equal(fill_single_na_geomean(d)$value[3], sqrt(110 * 121))
  d2 <- d; d2$value[5] <- NA                                     # two missing -> untouched
  expect_true(all(is.na(fill_single_na_geomean(d2)$value[c(3, 5)])))
})

test_that("stored interpolation fills only isolated single gaps, keeps the published value, and leaves M13 alone", {
  d <- bind_rows(mk("A", "A", "S", months[1:6], c(100, 110, NA, 121, 130, 140)), mk("B", "B", "S", months[1:6], c(100, NA, NA, 121, 130, 140)))
  d <- bind_rows(d, mk("A", "A", "S", as.Date("2025-06-01"), 111) |> mutate(period = "M13"))
  x <- interpolate_index(d); a <- x[x$item_code == "A" & x$period != "M13", ]
  expect_equal(a$value_interp[3], sqrt(110 * 121)); expect_true(is.na(a$value[3])); expect_true(a$interpolated[3]); expect_equal(sum(a$interpolated), 1)
  expect_true(all(is.na(x$value_interp[x$item_code == "B"][2:3])))          # two missing months in a row: not filled
  expect_false(any(x$interpolated[x$period == "M13"]))
  expect_equal(interpolation_summary(x)$values_filled, 1)
})

test_that("October 2026 year-over-year is reported unavailable when the October 2025 NSA denominator is absent", {
  d <- bind_rows(mk("SA0", "All items", "S", months, 100 + seq_along(months), effect = NA), mk("SA0", "All items", "U", months, 100 + seq_along(months)))
  d$value[d$date == as.Date("2025-10-01")] <- NA                 # not collected
  h <- headline_table(d, as.Date("2026-10-01"), cfg$known_gaps$index_months)[[1]]
  expect_true(is.na(h$cur$y12)); expect_match(h$cur$y12_note, "October 2025"); expect_match(h$cur$y12_note, "not collected")
  expect_false(is.na(h$cur$m1))                                  # the monthly change is fine; only the 12-month comparison is lost
  h9 <- headline_table(d, as.Date("2026-09-01"), cfg$known_gaps$index_months)[[1]]
  expect_false(is.na(h9$cur$y12))                                # September 2026 vs September 2025 is available
})

test_that("input check requires the reference month in every input, and expects the 12-month weight gap", {
  d <- bind_rows(mk("SA0", "All items", "S", months, 100 + seq_along(months)), mk("SA0", "All items", "U", months, 100 + seq_along(months)),
                 mk("SA0L1E", "Core", "S", months, 100 + seq_along(months), effect = 0.2), mk("SA0L1E", "Core", "U", months, 100 + seq_along(months), effect = 0.2))
  ok <- check_inputs(d, as.Date("2026-09-01"), cfg$known_gaps$weight_base_months); expect_true(all(ok$present))
  d2 <- d[!(d$date == as.Date("2026-09-01")), ]                  # reference month missing everywhere
  bad <- check_inputs(d2, as.Date("2026-09-01"), cfg$known_gaps$weight_base_months); expect_false(any(bad$present))
  d3 <- d; d3$weight[d3$date == as.Date("2026-09-01")] <- NA     # the weight for the reference month is stale
  s <- check_inputs(d3, as.Date("2026-09-01"), cfg$known_gaps$weight_base_months); expect_false(s$present[s$input == "weight_1m"]); expect_true(s$required[s$input == "weight_1m"])
  oct <- check_inputs(d, as.Date("2026-10-01"), cfg$known_gaps$weight_base_months); expect_false(oct$required[oct$input == "weight_12m"])   # base month Nov 2025 is a known weight gap
})

test_that("raw replay refuses anything it did not save (no network is possible)", {
  skip_if_not_installed("tidyusmacro"); td <- tempfile(); dir.create(td); writeLines("x", file.path(td, "cu.item"))
  expect_error(with_bls_replay(td, function() tidyusmacro:::bls_get("https://download.bls.gov/pub/time.series/cu/cu.nothing", "x")), "OFFLINE")
})

runs <- sort(list.files(file.path(root, "collections/cpi/data/runs"), pattern = "^run-"))
test_that("a saved run reloads, verifies, and a later month is PENDING, never current", {
  skip_if(!length(runs), "no saved run")
  rid <- tail(runs, 1); run <- load_run(root, rid); expect_length(verify_run_hashes(run$dir), 0)
  ref <- as.Date(paste0(run$manifest$reference_month, "-01")); later <- seq_months(ref, 1)
  ctx <- make_context(run$cpi, cfg, root, later, run$wages)      # ask for a month the data do not contain
  reg <- load_registry(root, "cpi")
  for (id in names(reg)) { ch <- reg[[id]]; if (!identical(ch$status, "migrated")) next
    res <- tryCatch(BUILDERS[[ch$calc]](ctx, ch), error = function(e) conditionMessage(e))
    expect_true(is.character(res), info = paste(id, "must not build for a month beyond the data")) }
  ctx0 <- make_context(run$cpi, cfg, root, ref, run$wages)       # and every migrated figure builds at the true reference month
  for (id in names(reg)) { ch <- reg[[id]]; if (!identical(ch$status, "migrated")) next
    res <- BUILDERS[[ch$calc]](ctx0, ch); expect_equal(res$summary$latest_observation, format(ref, "%Y-%m"), info = id) }
  expect_equal(run$cpi$weight[run$cpi$item_code == "SA0" & run$cpi$seasonal == "S" & run$cpi$area_code == "0000" & !is.na(run$cpi$date) & run$cpi$date == ref][1], 100)
})

test_that("chart text follows the one-line standard", {
  ok <- list(subtitle = "Services. Annualized percent change.", caption = "BLS, CPI-U, seasonally adjusted. Missing values interpolated. Mike Konczal.")
  expect_length(check_chart_text(ok, "Mike Konczal"), 0)
  expect_gt(length(check_chart_text(modifyList(ok, list(subtitle = "Services. September 2026: 3.2%.")), "Mike Konczal")), 0)
  expect_gt(length(check_chart_text(modifyList(ok, list(caption = strrep("x", 130))), "Mike Konczal")), 0)
  expect_gt(length(check_chart_text(modifyList(ok, list(caption = "BLS.")), "Mike Konczal")), 0)
})

source(file.path(root, "collections/cpi/tests/poll.R"), local = TRUE)   # release-morning polling (offline, fake clock)
test_that("real wages rebuild from the CPI run's own earnings (separate process: it skips with quit() when no run has wages.csv)", {
  expect_equal(system2("Rscript", file.path(root, "collections/cpi/tests/real_wages.R"), stdout = FALSE, stderr = FALSE), 0L)
})
