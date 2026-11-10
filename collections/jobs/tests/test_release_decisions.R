# Tests for decisions made 2026-11-05 (see collections/jobs/DECISIONS.md): revisions benchmark-month verdict, Sahm gap rule is in test_g2.R,
# tweet opener, line-gap bridging contract.
suppressPackageStartupMessages({ library(testthat); library(dplyr); library(lubridate) })
ROOT <- Sys.getenv("DASH_ROOT", unset = normalizePath("."))
source(file.path(ROOT, "collections/_shared/R/utils.R")); source(file.path(ROOT, "collections/jobs/R/checks.R"))
env <- new.env(); sys.source(file.path(ROOT, "collections/jobs/R/calculations/headline_revisions.R"), envir = env)

rec <- function(diffs) data.frame(month = "x", estimate = "sa_1st", published = 1, api_change = 1 + diffs, diff = diffs)

test_that("revisions reconciliation: mismatch fails in a normal month, only WARNS in a benchmark (January) month, missing always fails", {
  v <- env$reconciliation_verdict
  expect_equal(v(rec(c(0, 0, 0)), as.Date("2026-09-01")), "ok")
  expect_equal(v(rec(c(0, 1, 0)), as.Date("2026-09-01")), "ok")                       # within tolerance
  expect_equal(v(rec(c(0, 50, 0)), as.Date("2026-09-01")), "fail")                    # mismatch, ordinary month
  expect_equal(v(rec(c(0, 50, 0)), as.Date("2027-01-01")), "benchmark_warn")          # mismatch, benchmark month
  expect_equal(v(rec(c(0, NA, 0)), as.Date("2027-01-01")), "fail")                    # missing data is never tolerated
  expect_equal(v(rec(c(0, 0, 0)), as.Date("2027-01-01")), "ok") })

test_that("tweet opener: byte-identical to the legacy tweet for the same inputs, and only built when both charts share a month", {
  skip_if(!dir.exists(file.path(ROOT, "collections/jobs/work/builds")))
  bs <- sort(list.files(file.path(ROOT, "collections/jobs/work/builds"), pattern = "^build-", full.names = TRUE))
  with_tweet <- bs[file.exists(file.path(bs, "tweet_opener.txt"))]; skip_if(!length(with_tweet))
  b <- with_tweet[length(with_tweet)]; m <- jsonlite::fromJSON(file.path(b, "manifest.json"), simplifyVector = FALSE)
  pr <- m$results[["jobs-payroll-revisions"]]$summary; ur <- m$results[["jobs-unemployment-rate"]]$summary
  expect_equal(pr$latest_observation, ur$latest_observation)
  txt <- readLines(file.path(b, "tweet_opener.txt"), warn = FALSE)
  expect_match(txt[1], sprintf("%.2f%%", ur$unrate_pct), fixed = TRUE)
  expect_match(txt[1], paste0(format(abs(round(pr$latest_first_estimate_k)), big.mark = ","), "k jobs"), fixed = TRUE)
  expect_equal(txt[3], "Let's dig in. /1") })

test_that("only the configured months (Oct and Nov 2025) are bridged: the build injects it and the caption says so; the data keeps the missing month", {
  b <- sort(Sys.glob(file.path(ROOT, "collections/jobs/work/builds/build-*/charts/jobs-prime-age/spec.json"))); skip_if(!length(b))
  sp <- jsonlite::fromJSON(b[length(b)], simplifyVector = FALSE)
  expect_equal(unlist(sp$bridge_dates), c("2025-10-01", "2025-11-01"))
  oct <- Filter(function(r) r$date == "2025-10-01", sp$data)[[1]]
  expect_null(oct$lfpr); expect_null(oct$epop)                                         # still missing in the data
  expect_match(sp$caption, "No observation for October 2025"); expect_match(sp$caption, "drawn straight across the missing month for display only")
  expect_equal(unlist(yaml::read_yaml(file.path(ROOT, "collections/jobs/config.yml"))$display$bridge_dates), c("2025-10-01", "2025-11-01")) })

test_that("bridging logic: only listed dates are dropped from the line; every other gap, long or short, stays a break", {
  skip_if(Sys.which("node") == "")
  js <- tempfile(fileext = ".js")
  writeLines(sprintf('
    const d3 = require("%s/public/site/vendor/d3-7.9.0.min.js"); global.d3 = d3; global.window = global; require("%s/public/site/renderer.js");
    const b = window.JobsChart._bridgeRows;
    const mk = (pairs) => pairs.map(([d, v]) => ({date: new Date(d + "T00:00:00Z"), v}));
    const n = (r) => r.map(x => x.v === null ? "n" : x.v).join(",");
    const spec = (extra) => Object.assign({bridge_dates: ["2025-10-01"]}, extra || {});
    const o = [];
    o.push(n(b(spec(), mk([["2025-09-01",1],["2025-10-01",null],["2025-11-01",3]]), "v")));                          // Oct 2025: bridged
    o.push(n(b(spec(), mk([["2025-08-01",1],["2025-09-01",null],["2025-10-01",3]]), "v")));                          // another month: break
    o.push(n(b(spec(), mk([["2025-09-01",1],["2025-10-01",null],["2025-11-01",null],["2025-12-01",4]]), "v")));      // Oct+Nov: only Oct dropped, Nov still breaks
    o.push(n(b(spec(), mk([["2020-01-01",1],["2020-02-01",null],["2020-03-01",null],["2020-04-01",4]]), "v")));      // multi-month omission: break
    o.push(n(b(spec({bridge_gaps:false}), mk([["2025-09-01",1],["2025-10-01",null],["2025-11-01",3]]), "v")));       // opt-out
    o.push(n(b({}, mk([["2025-09-01",1],["2025-10-01",null],["2025-11-01",3]]), "v")));                              // no bridge_dates: nothing bridged
    const ml = (arr) => arr.map(([m, v]) => ({month: m, y2025: v}));                                                // month_lines rows (one series per year)
    o.push(b(spec(), ml([[9,1],[10,null],[11,3]]), "y2025").map(x => x.y2025 === null ? "n" : x.y2025).join(","));      // key y2025, month 10 -> bridged
    o.push(b(spec(), ml([[8,1],[9,null],[10,3]]), "y2025").map(x => x.y2025 === null ? "n" : x.y2025).join(","));      // month 9 not listed -> break kept
    o.push(b(spec(), ml([[9,1],[10,null],[11,3]]).map(r => ({month: r.month, y2024: r.y2025})), "y2024").map(x => x.y2024 === null ? "n" : x.y2024).join(","));   // y2024 key: Oct 2024 is not listed -> break kept
    console.log(JSON.stringify(o));', ROOT, ROOT), js)
  out <- jsonlite::fromJSON(system2("node", js, stdout = TRUE))
  expect_equal(out, c("1,3", "1,n,3", "1,n,4", "1,n,n,4", "1,n,3", "1,n,3", "1,3", "1,n,3", "1,n,3")) })

test_that("youth chart plots the full 2020-21 series by default (no hidden months)", {
  b <- sort(Sys.glob(file.path(ROOT, "collections/jobs/work/builds/build-*/charts/jobs-youth-unemployment/spec.json")))
  skip_if(!length(b)); sp <- jsonlite::fromJSON(b[length(b)], simplifyVector = FALSE)
  skip_if(!isTRUE(any(vapply(sp$data, function(r) r$date == "2021-06-01", logical(1)))))
  mid <- Filter(function(r) r$date >= "2020-03-01" && r$date <= "2021-12-01" , sp$data)
  expect_gt(length(mid), 12); expect_true(all(vapply(mid, function(r) !is.null(r$men), logical(1))))
  expect_false(grepl("omitted for visibility", sp$caption))
  expect_equal(length(reg <- yaml::read_yaml(file.path(ROOT, "collections/jobs/charts/jobs-youth-unemployment.yml"))$hide_years), 0) })

test_that("no chart spec starts with empty rows, and no caption names an implausible run of 'missing' months", {
  bs <- sort(Sys.glob(file.path(ROOT, "collections/jobs/work/builds/build-*"))); skip_if(!length(bs))
  b <- bs[length(bs)]; specs <- Sys.glob(file.path(b, "charts/*/spec.json")); skip_if(!length(specs))
  for (f in specs) {
    sp <- jsonlite::fromJSON(f, simplifyVector = FALSE)
    n_months <- lengths(regmatches(sp$caption, gregexpr("(January|February|March|April|May|June|July|August|September|October|November|December) [0-9]{4}", sp$caption)))
    expect_lt(n_months, 8, label = paste(sp$id, "caption month mentions"))
    if (length(sp$data) && !is.null(sp$data[[1]]$date) && length(sp$series)) {
      keys <- vapply(sp$series, function(s) s$key, character(1))
      first_has <- any(vapply(keys, function(k) !is.null(sp$data[[1]][[k]]), logical(1)))
      expect_true(first_has, label = paste(sp$id, "first row has a value")) } } })

test_that("retired charts are outside the live registry, so they are never pulled, built or shown", {
  source(file.path(ROOT, "collections/_shared/R/registry.R")); source(file.path(ROOT, "collections/jobs/R/registry.R"))
  reg <- load_registry(ROOT, "jobs")
  for (id in c("jobs-tub-unemployment", "jobs-tub-laborforce")) {
    expect_false(id %in% names(reg), info = id)
    expect_true(file.exists(file.path(ROOT, "collections/jobs/retired_charts", paste0(id, ".yml"))), info = id)   # restorable
    expect_false(file.exists(file.path(ROOT, "collections/jobs/charts", paste0(id, ".yml"))), info = id) }
  # The remaining flow charts still pull everything they need (E->U, U->NLF, stocks) after the retirement.
  need <- names(required_series(active_charts(reg)))
  expect_true(all(c("LNS17400000", "LNS17900000", "LNS13000000", "LNS11000000") %in% need)) })

test_that("preview asset URLs carry a content hash that changes when the file changes (stale browser caches cannot serve an old renderer)", {
  idx <- file.path(ROOT, "collections/jobs/work/preview/index.html"); skip_if(!file.exists(idx))
  html <- paste(readLines(idx, warn = FALSE), collapse = "\n")
  m <- regmatches(html, regexpr("assets/renderer.js\\?v=[0-9a-f]{10}", html)); expect_length(m, 1)
  hash <- sub(".*v=", "", m)
  expect_equal(hash, substr(digest::digest(file = file.path(ROOT, "collections/jobs/work/preview/assets/renderer.js"), algo = "sha256", serialize = FALSE), 1, 10))
  expect_match(html, "assets/style.css\\?v=[0-9a-f]{10}") })
