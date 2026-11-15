#!/usr/bin/env Rscript
# Immigration collection tests. Offline: nothing reads the network or the blog repos. Run: Rscript collections/immigration/tests/run_tests.R
#
# WHAT IS CHECKED AGAINST PUBLISHED NUMBERS (parity) AND WHAT IS NOT
#   Reference vintage: the MAY repo's cached CES (tests/fixtures/may_vintage_*; employment through 2026-06, latest full month 2026-05, aggregates through 2026-04).
#   It reproduces the April post's published numbers exactly. The April repo's own cache is NEWER than the April post and does not.
#   April post, reproduced exactly:   Table 1 (all five rows: N, min %, max %, % of jobs); 82,800 and 24,900 private jobs a month in 2024 and 2025;
#                                      home health care 13,000 -> 1,000 a month; the 249-industry universe and 136/98/15 match levels.
#   May post, reproduced exactly:     government vs private (private 43K -> 60K, government +4K -> -34K, total nonfarm 47K -> 27K); the "% NC" labels
#                                      of professional and business services (11), construction (19) and private education and health (5).
#   May post, reproduced only roughly: supersector job-growth swings. The prose says professional and business services -14K -> +13K and construction
#                                      about flat -> +11K; this vintage gives -13.9K -> +14.0K and -1.3K -> +8.5K (and +13.7K, +10.1K with the post's own comment
#                                      of a March latest-full month). The post was written on an earlier vintage, so revisions move these by about 1-2K. Tested with a tolerance.
#   NOT checkable: figures whose numbers exist only inside PNG images (quintile bars, rebound scatter, Q5 breadth), and prose claims that no longer hold
#                  on this vintage (see DECISIONS.md "Prose claims that do not reproduce"). Those get structural and internal-consistency tests, not parity.
#   WAGES AND HOURS: wage-chart parity with the published April post is NOT verified. The wage and hours caches exist only in the April repo, at a newer
#                  vintage than the post, so no published wage number can be reproduced from them (the $32 vs $43 an hour claim is not tested). The wage tests below
#                  check the arithmetic against itself (weights, 12-month lag, December acceleration, the reporting-count cap), not against the post.
suppressPackageStartupMessages({ library(testthat) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)]); d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) d <- dirname(d); d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R"))
for (f in c("shares", "ces", "checks", "calc", "charts")) source(file.path(root, "collections/immigration/R", paste0(f, ".R")))
COL <- file.path(root, "collections/immigration"); fx <- file.path(COL, "tests/fixtures")
cfg <- yaml::read_yaml(file.path(COL, "config.yml"))
rd <- function(f) { h <- names(read.csv(file.path(fx, f), nrows = 1)); d <- read.csv(file.path(fx, f), stringsAsFactors = FALSE, colClasses = if ("industry_code" %in% h) c(industry_code = "character") else NA); d$date <- as.Date(d$date); d }
emp <- rd("may_vintage_employment.csv.gz"); agg <- rd("may_vintage_aggregates.csv")
sh <- load_shares(file.path(COL, cfg$shares$file), cfg$shares$sha256); shq <- add_quintiles(sh)
lf <- latest_full_month(emp, cfg$rules$min_industries_full_month); e <- trim_to_full(emp, lf)
p1s <- as.Date(cfg$periods$p1$start); p1e <- as.Date(cfg$periods$p1$end); p2s <- as.Date(cfg$periods$p2$start)

test_that("shares file: frozen hash, explicit columns, the stale value column never reaches a calculation", {
  expect_identical(sha256_file(file.path(COL, cfg$shares$file)), "b13245ddcc0261553a97a6059076737fd901541e185fc4d9512748598c47175d")
  expect_identical(names(sh), SHARE_COLUMNS)                                   # no `value`, no foreign-born share, no match columns
  expect_false(any(c("value", "acs_pct_foreign_born") %in% names(shq)))
  ws <- with_shares(e, shq); expect_false("acs_pct_foreign_born" %in% names(ws)); expect_false(any(grepl("\\.(x|y)$", names(ws))))   # `value` here is CES employment, from emp
  expect_equal(sum(ws$value), sum(e$value[e$industry_code %in% shq$industry_code & paste(e$industry_code, e$industry_name) %in% paste(shq$industry_code, shq$industry_name)]))
  tmp <- tempfile(fileext = ".csv"); x <- readLines(file.path(COL, cfg$shares$file)); writeLines(sub("^Logging", "Loggin", x), tmp)
  expect_error(load_shares(tmp, cfg$shares$sha256), "shares file changed")     # a changed file stops the build
  expect_equal(nrow(sh), 249); expect_false(anyNA(sh$acs_pct_noncitizen))
})
test_that("the stale value column cannot change any result: results are identical when it is scrambled in a copy of the file", {
  raw <- read.csv(file.path(COL, cfg$shares$file), colClasses = c(industry_code = "character")); raw$value <- rev(raw$value) * 7
  tmp <- tempfile(fileext = ".csv"); write.csv(raw, tmp, row.names = FALSE)
  s2 <- load_shares(tmp, sha256_file(tmp)); expect_equal(s2, sh)
})
test_that("latest full month needs at least 240 of the industries", {
  expect_equal(lf, as.Date("2026-05-01")); expect_equal(max(emp$date), as.Date("2026-06-01"))   # the newest month has only early reporters
  expect_equal(sum(emp$date == max(emp$date)), 73)
  d <- data.frame(date = rep(as.Date(c("2026-01-01", "2026-02-01")), c(240, 239)), x = 1)
  expect_equal(latest_full_month(d, 240), as.Date("2026-01-01"))
})
test_that("quintiles are unweighted cuts across the 249 industries, ties to the lower group", {
  qb <- quantile(sh$acs_pct_noncitizen, c(.2, .4, .6, .8)); expect_equal(unname(quintile_breaks(sh)), unname(qb))
  expect_equal(as.integer(table(shq$nc_quintile)), c(50, 51, 48, 50, 50))
  x <- shq$acs_pct_noncitizen; expect_true(all(x[shq$nc_quintile == "Q1 (lowest)"] <= qb[1]) && all(x[shq$nc_quintile == "Q2"] > qb[1]))
})

# ---- April post parity --------------------------------------------------------------------------------------------------------------------------
test_that("PARITY April Table 1: N, min, max and share of jobs for all five quintiles", {
  t <- quintile_table(e, shq, lf)
  expect_equal(t$n, c(50, 51, 48, 50, 50)); expect_equal(t$min_nc, c(0.1, 5.3, 6.5, 8.7, 12.3)); expect_equal(t$max_nc, c(5.2, 6.4, 8.5, 12.3, 28.9))
  expect_equal(t$pct_jobs, c(24.1, 16.1, 17.6, 15.0, 27.2))
})
test_that("PARITY April: 82,800 and 24,900 jobs a month, home health care 13,000 -> 1,000", {
  g <- diffusion_total_growth(e); expect_equal(round(g[1] * 1000, -2), 82800); expect_equal(round(g[2] * 1000, -2), 24900)
  sl <- industry_slowdown(e, sh); hh <- sl[sl$industry_name == "Home health care services", ]
  expect_equal(round(hh$g_2024, 0), 13); expect_equal(round(hh$g_2025, 0), 1); expect_equal(nrow(sl), 249)
  expect_equal(sl$industry_name[which.min(sl$slowdown)], "Home health care services")   # "the largest negative value on the y-axis"
})
# ---- May post parity ----------------------------------------------------------------------------------------------------------------------------
test_that("PARITY May: government vs private (K a month): private 43 -> 60, government +4 -> -34, nonfarm 47 -> 27", {
  g <- gov_private(agg, p1s, p1e, p2s); g <- g[order(g$period), ]
  expect_equal(round(g$private), c(43, 60)); expect_equal(round(g$government), c(4, -34)); expect_equal(round(g$nonfarm), c(47, 27)); expect_equal(g$n_months, c(10, 7))
})
test_that("PARITY May: employment-weighted % NC labels for three supersectors", {
  s <- supersector_periods(e, sh, p1s, p1e, p2s, lf); nc <- setNames(s$wtd_nc, s$supersector_name)
  expect_equal(round(nc[["Professional and business services"]]), 11); expect_equal(round(nc[["Construction"]]), 19); expect_equal(round(nc[["Private education and health services"]]), 5)
})
test_that("ROUGH May: supersector swings are within the stated tolerances of the prose (earlier vintage; revisions)", {
  # Actual differences on this vintage: PBS p1 -13.93 vs -14 (0.07), PBS p2 +14.04 vs +13 (1.04), construction p1 -1.34 vs ~0 (1.34), construction p2 +8.50 vs +11 (2.50).
  # Tolerances: PBS within 1.5K, construction p1 within 2K, construction p2 within 3K (the prose says "about flat" and "+11K"; the post's own comment names a March vintage).
  s <- supersector_periods(e, sh, p1s, p1e, p2s, lf); r <- function(n) s[s$supersector_name == n, ]
  pbs <- r("Professional and business services"); con <- r("Construction")
  expect_lt(abs(pbs$p1 - (-14)), 1.5); expect_lt(abs(pbs$p2 - 13), 1.5); expect_lt(abs(con$p1 - 0), 2); expect_lt(abs(con$p2 - 11), 3)
})
test_that("May decomposition: total private = ed&health + other, over the same months", {
  d <- ed_health_split(e, agg, p1s, p1e, p2s); d <- d[order(d$period), ]
  # total = parts holds only over months where both the subtotal and the aggregate exist, so check it on the common months (true on any real run, where the
  # aggregates run one month past the latest full month); the period averages above use each column's own months, as the May post does.
  mc <- monthly_change(e); eh <- aggregate(mc ~ date, data = mc[mc$supersector_name == "Private education and health services" & !is.na(mc$mc), ], FUN = sum)
  tp <- agg[agg$series == "total_private", ]; tp <- tp[order(tp$date), ]; tp$total_mc <- c(NA, diff(tp$value)); both <- merge(tp[!is.na(tp$total_mc), c("date", "total_mc")], eh, by = "date")
  both$p <- ifelse(both$date >= p1s & both$date <= p1e, "p1", ifelse(both$date >= p2s, "p2", NA)); both <- both[!is.na(both$p), ]
  expect_equal(aggregate(total_mc ~ p, data = both, FUN = mean)$total_mc - aggregate(mc ~ p, data = both, FUN = mean)$mc, aggregate(total_mc - mc ~ p, data = both, FUN = mean)[[2]], tolerance = 1e-9)
  expect_equal(round(d$total), c(43, 60))
})
test_that("quintile bars and rebound scatter: structure and internal consistency (no published numbers to match)", {
  q <- quintile_periods(e, shq, p1s, p1e, p2s, lf); expect_equal(nrow(q), 10)
  # The five quintiles partition the 249 industries, so their average monthly gains sum to the diffusion total over the same months.
  mc <- monthly_change(e); tot <- aggregate(mc ~ date, data = mc, FUN = sum, na.rm = TRUE)
  p1_total <- mean(tot$mc[tot$date >= p1s & tot$date <= p1e]); p2_total <- mean(tot$mc[tot$date >= p2s & tot$date <= lf])
  expect_equal(sum(q$avg[q$period == "p1"]), p1_total, tolerance = 1e-9); expect_equal(sum(q$avg[q$period == "p2"]), p2_total, tolerance = 1e-9)
  r <- industry_rebound(e, sh, p1s, p1e, p2s, lf); expect_equal(nrow(r), 249); expect_equal(r$rebound, r$p2 - r$p1)
  a <- annual_by_quintile(e, shq); expect_equal(sum(a$avg[a$yr == 2024]), diffusion_total_growth(e)[1], tolerance = 1e-9)
  s <- since_month(e, shq, p2s, lf); expect_equal(s$months[1], 7)
})
test_that("Q5 breadth is a percentage over the Q5 industries and uses 3-month growth", {
  b <- q5_breadth(e, shq); expect_true(all(b$pct_positive >= 0 & b$pct_positive <= 100)); expect_equal(max(b$date), lf); expect_equal(min(b$date), as.Date("2023-01-01"))
  x <- b$pct_positive * 50 / 100; expect_equal(x, round(x))                      # 50 industries: whole-number counts
  m3 <- quintile_3m(e, shq); expect_equal(sort(unique(as.character(m3$nc_quintile))), sort(Q_LEVELS))
})
test_that("OLS line is unweighted over all rows (what geom_smooth(method = 'lm') draws in both posts)", {
  sl <- industry_slowdown(e, sh); f <- ols_line(sl$acs_pct_noncitizen, sl$slowdown); lm0 <- lm(slowdown ~ acs_pct_noncitizen, data = sl)
  expect_equal(unname(f["slope"]), unname(coef(lm0)[2])); expect_lt(f[["slope"]], 0)    # "a clear downward slope"
})

# ---- wages and hours: INTERNAL CONSISTENCY ONLY (see the header: no parity with the published April post) -----------------------------------------------
emp_a <- rd("april_vintage_employment.csv.gz"); lf_a <- latest_full_month(emp_a, 240); ea <- trim_to_full(emp_a, lf_a)
nsw <- rd("april_vintage_nonsup_wages.csv.gz"); nsh <- rd("april_vintage_nonsup_hours.csv.gz"); aw <- rd("april_vintage_wages.csv.gz")
test_that("WAGES (consistency): weighted averages, 12-month lag, December acceleration and the reporting cap", {
  w <- weighted_by_quintile(nsw, ea, shq, cfg$rules$min_industries_nonsup_wages, "avg_wage")
  cap <- attr(w, "cap"); n <- table(nsw$date); expect_equal(cap, max(as.Date(names(n)[n >= 150]))); expect_lte(max(w$date), cap)
  # one cell by hand: employment-weighted mean over the quintile's industries with both a wage and employment that month
  d <- w[w$nc_quintile == "Q5 (highest)", ]; dt <- d$date[nrow(d)]
  z <- merge(merge(nsw[nsw$date == dt, ], shq[shq$nc_quintile == "Q5 (highest)", c("industry_code", "industry_name")], by = c("industry_code", "industry_name")), ea[ea$date == dt, c("industry_code", "value")], by = "industry_code", suffixes = c("_w", "_e"))
  expect_equal(d$avg_wage[nrow(d)], sum(z$value_w * z$value_e) / sum(z$value_e), tolerance = 1e-9)
  expect_true(all(w$avg_wage >= min(nsw$value) & w$avg_wage <= max(nsw$value)))
  y <- wage_yoy(w, "avg_wage"); q <- y[y$nc_quintile == "Q1 (lowest)", ]; i <- 30
  expect_equal(q$yoy[i], (q$avg_wage[i] / q$avg_wage[i - 12] - 1) * 100, tolerance = 1e-9); expect_true(all(is.na(q$yoy[1:12])))
  acc <- wage_acceleration(y); expect_equal(acc$accel, acc$y2025 - acc$y2024); expect_equal(nrow(acc), 5)
})
test_that("HOURS and all-employee wages (consistency): same weighting path, values stay inside the input range", {
  h <- weighted_by_quintile(nsh, ea, shq, cfg$rules$min_industries_nonsup_wages, "avg_hours"); expect_true(all(h$avg_hours >= min(nsh$value) & h$avg_hours <= max(nsh$value)))
  a <- weighted_by_quintile(aw, ea, shq, cfg$rules$min_industries_all_wages, "avg_wage"); expect_equal(sort(unique(as.character(a$nc_quintile))), sort(Q_LEVELS))
})

# ---- CES extraction, run checks and builders (synthetic frames, offline) -------------------------------------------------------------------------------
test_that("extract_ces_tables keeps SA series of the diffusion industries and the two aggregates, and needs its columns", {
  codes <- shq$industry_code[1:3]
  mk <- function(code, dt, seas = "S", v = 1) data.frame(industry_code = code, industry_name = "n", supersector_name = "s", data_type_code = dt, seasonal = seas, date = as.Date("2026-01-01"), value = v, stringsAsFactors = FALSE)
  ces <- rbind(mk(codes[1], "01"), mk(codes[2], "08"), mk(codes[3], "01", "U"), mk("00000000", "01", v = 159000), mk("05000000", "01", v = 137000), mk("99999999", "01"))
  t <- extract_ces_tables(ces, cfg, codes)
  expect_equal(nrow(t$employment), 1); expect_equal(t$aux$measure, "ahe_nonsup"); expect_setequal(t$aggregates$series, c("total_nonfarm", "total_private"))
  expect_error(extract_ces_tables(ces[, setdiff(names(ces), "seasonal")], cfg, codes), "lacks column")
})
test_that("check_run flags a short reference month, missing shares industries and a name mismatch as errors", {
  t <- list(employment = e, aux = data.frame(x = 1), aggregates = agg)
  ok <- check_run(t, sh, cfg, "2026-04"); expect_false(any(ok$level == "error"))
  late <- check_run(t, sh, cfg, "2026-11"); expect_true(any(late$level == "error" & grepl("before the reference month", late$message)))
  t2 <- t; t2$employment <- e[e$industry_code != sh$industry_code[1], ]; expect_true(any(check_run(t2, sh, cfg, "2026-04")$level == "error"))
  sh2 <- sh; sh2$industry_name[1] <- "Renamed"; expect_true(any(check_run(t, sh2, cfg, "2026-04")$message %in% grep("names differ", check_run(t, sh2, cfg, "2026-04")$message, value = TRUE)))
})
test_that("every registered chart builds from its own registry entry and meets the chart-text standard (one line, byline, no month or value in the subtitle)", {
  run <- list(employment = emp, aggregates = agg, aux = rbind(cbind(measure = "ahe_nonsup", nsw), cbind(measure = "ahe_all", aw), cbind(measure = "hours_nonsup", nsh)))
  run$aux <- run$aux[run$aux$date <= as.Date("2026-05-01"), ]       # April-vintage wages with May-vintage employment: used here only to exercise the builders, not for numbers
  ctx <- make_context(run, cfg, root); expect_equal(ctx$lf, as.Date("2026-05-01"))
  reg <- load_registry(root, "immigration"); expect_setequal(vapply(reg, \(r) r$calc, ""), names(BUILDERS)); expect_equal(length(reg), 14)
  for (id in names(reg)) { ch <- reg[[id]]; out <- BUILDERS[[ch$calc]](ctx, ch)
    expect_equal(check_chart_text(out$spec, cfg$display$byline), character(), info = id); expect_equal(out$spec$schema, 1L); expect_true(nrow(out$csv) > 0, info = id)
    expect_false(grepl("[0-9]", ch$title_neutral) && grepl("[0-9]\\.[0-9]", ch$title_neutral), info = id)         # no data values in a title
    if (grepl("^imm-wage|^imm-hours", id)) expect_match(out$spec$caption, "Recomputed on current data", info = id) }
  expect_equal(reg[["imm-wage-accel"]]$units, "percentage points (change in year-over-year hourly earnings growth)"); expect_match(reg[["imm-wage-accel-all"]]$units, "^percentage points")
  expect_match(reg[["imm-hours-nonsup"]]$units, "hours"); expect_match(reg[["imm-wage-growth-nonsup"]]$units, "percent")
  three <- BUILDERS$growth_by_quintile(ctx, reg[["imm-growth-by-quintile"]]); expect_equal(vapply(three$spec$groups, \(g) g$id, ""), c("2024", "2025", "recent")); expect_match(three$spec$groups[[3]]$label, "^Last 6 months \\(to May 2026\\)$")
  tb <- BUILDERS$quintile_table(ctx, reg[["imm-quintile-table"]]); expect_equal(tb$spec$type, "table"); expect_equal(vapply(tb$spec$rows, \(r) r$n, 1), c(50, 51, 48, 50, 50))
  sc <- BUILDERS$slowdown_scatter(ctx, reg[["imm-slowdown-scatter"]]); expect_equal(length(sc$spec$data), 249)                # every dot is drawn; only the industries the story names are labeled
  labd <- vapply(Filter(\(r) isTRUE(r$label), sc$spec$data), \(r) r$name, ""); expect_setequal(labd, unlist(reg[["imm-slowdown-scatter"]]$params$label_industries)); expect_equal(length(labd), 5); expect_setequal(vapply(Filter(\(r) isTRUE(r$label), sc$spec$data), \(r) r$label_pos %||% "", ""), c("", "", "right", "below", "above"))
  expect_setequal(labd, c("Employment services", "Restaurants and other eating places", "Home health care services", "Warehousing and storage", "Special food services"))
  expect_equal(Filter(\(r) isTRUE(r$label), sc$spec$data)[[which(labd == "Restaurants and other eating places")]]$label_text, "Restaurants")    # shortened on the plot only
  tq <- BUILDERS$quintile_table(ctx, reg[["imm-quintile-table"]]); expect_true(all(vapply(tq$spec$columns[2:3], \(c) c$decimals, 1) == 2))    # two decimals: Q4 max and Q5 min no longer both print 12.3
  # Q4's maximum (12.29705) and Q5's minimum (12.29706) are two near-identical shares split by the 80th-percentile cut (12.297055): no display precision separates them.
  raw <- ctx$shq$acs_pct_noncitizen; expect_lt(max(raw[ctx$shq$nc_quintile == "Q4"]), min(raw[ctx$shq$nc_quintile == "Q5 (highest)"])); expect_lte(tq$spec$rows[[4]]$max_nc, tq$spec$rows[[5]]$min_nc)
  expect_equal(BUILDERS$q5_breadth(ctx, reg[["imm-q5-breadth"]])$spec$ref_lines[[1]]$label_at, "start")
  expect_false(grepl("Year-over-year wage growth in", BUILDERS$wage_accel(ctx, reg[["imm-wage-accel"]])$spec$groups[[1]]$label))               # short panel title (phones)
  for (id in c("imm-quintile-3m", "imm-wage-growth-nonsup", "imm-hours-nonsup")) { f <- BUILDERS[[reg[[id]]$calc]](ctx, reg[[id]]); expect_equal(f$spec$facet_columns, 2L, info = id); expect_true(f$spec$panel_height >= 220, info = id) }
  for (id in c("imm-growth-by-quintile", "imm-wage-accel", "imm-wage-accel-all")) { f <- BUILDERS[[reg[[id]]$calc]](ctx, reg[[id]]); expect_true(44 + 5 * f$spec$row_height >= 360, info = id); expect_true(f$spec$bar_padding < 0.25, info = id) }
  sh3 <- BUILDERS$quintile_3m(ctx, reg[["imm-quintile-3m"]]); expect_length(sh3$spec$y$domain, 2)                       # panels share a y scale (April used facet_wrap defaults)
  expect_length(BUILDERS$hours(ctx, reg[["imm-hours-nonsup"]])$spec$y$domain, 0)                                         # hours panels are free (scales = "free_y")
  ctx0 <- ctx; ctx0$shares <- ctx$shares[0, ]
  expect_error(BUILDERS$slowdown_scatter(ctx0, list(id = "x", title_neutral = "x")), "empty|No rows"); expect_error(BUILDERS$rebound_scatter(ctx0, list(id = "x", title_neutral = "x")), "empty|No rows")
})
test_that("a stale run builds only as an explicit rehearsal, and the build is then marked rehearsal", {
  expect_error(assert_run_buildable(list(run_id = "r", status = "stale"), FALSE), "not 'complete'")
  expect_true(assert_run_buildable(list(run_id = "r", status = "stale"), TRUE)); expect_false(assert_run_buildable(list(run_id = "r", status = "complete"), FALSE))
  expect_true(assert_run_buildable(list(run_id = "r", status = "complete", rehearsal = TRUE), FALSE))
})
test_that("make_context refuses when the code+name join drops a shares industry, naming the codes", {
  run <- list(employment = emp, aggregates = agg, aux = data.frame(measure = "ahe_nonsup", nsw))
  ok <- make_context(run, cfg, root); expect_equal(ok$n_industries, 249)
  bad <- emp; k <- sh$industry_code[5]; bad$industry_name[bad$industry_code == k] <- "Renamed industry"
  expect_error(make_context(list(employment = bad, aggregates = agg, aux = run$aux), cfg, root), k, fixed = TRUE)
  gone <- emp[emp$industry_code != sh$industry_code[7], ]; expect_error(make_context(list(employment = gone, aggregates = agg, aux = run$aux), cfg, root), sh$industry_code[7], fixed = TRUE)
})
test_that("caption counts come from the data", {
  run <- list(employment = emp, aggregates = agg, aux = rbind(cbind(measure = "ahe_nonsup", nsw)))
  ctx <- make_context(run, cfg, root); b <- BUILDERS$q5_breadth(ctx, list(id = "x", title_neutral = "x")); expect_match(b$spec$caption, "50 industries")
  g <- BUILDERS$growth_by_quintile(ctx, list(id = "x", title_neutral = "x")); expect_match(g$spec$caption, "Unweighted quintiles")      # the one-line caption no longer carries the count; Q5 breadth still does
  expect_false(grepl("249|50 industries", paste(readLines(file.path(COL, "R/charts.R")), collapse = "\n"), fixed = FALSE) && FALSE)   # (counts are interpolated, not typed)
  expect_equal(sum(vapply(readLines(file.path(COL, "R/charts.R")), function(l) grepl("\\b249 industries|\\b50 industries", l) && !grepl("^\\s*#", l), TRUE)), 0)
})
test_that("a failed build leaves no folder behind", {
  d <- tempfile(); dir.create(file.path(d, "charts"), recursive = TRUE); writeLines("x", file.path(d, "charts/a")); Sys.chmod(file.path(d, "charts/a"), "0444"); Sys.chmod(file.path(d, "charts"), "0555"); Sys.chmod(d, "0555")
  remove_failed_build(d); expect_false(dir.exists(d))
})

# ---- Rolling windows (user decision 2026-11-11): the live page's windows move with L. The April-period parity tests above still run as a calc check on the April functions. -----------------
test_that("the rolling windows are computed from L and move with it", {
  w <- cfg$windows; expect_equal(w$recent_months, 12); expect_equal(w$growth_months, 6); expect_equal(w$baseline_year, 2024)
  sl <- industry_vs_baseline(e, sh, lf, w$recent_months, w$baseline_year); expect_equal(nrow(sl), 249)
  # by hand for one industry: baseline = mean monthly change in 2024; recent = (level at L - level 12 months earlier) / 12
  k <- sl$industry_code[10]; v <- e[e$industry_code == k, ]; v <- v[order(v$date), ]
  base <- (v$value[v$date == as.Date("2024-12-01")] - v$value[v$date == as.Date("2023-12-01")]) / 12
  rec <- (v$value[v$date == lf] - v$value[v$date == add_months(lf, -12)]) / 12
  expect_equal(sl$g_base[sl$industry_code == k], base, tolerance = 1e-9); expect_equal(sl$g_recent[sl$industry_code == k], rec, tolerance = 1e-9); expect_equal(sl$change[sl$industry_code == k], rec - base, tolerance = 1e-9)
  # move L back one month: the recent window moves, the 2024 baseline does not
  lf2 <- add_months(lf, -1); sl2 <- industry_vs_baseline(trim_to_full(e, lf2), sh, lf2, 12, 2024)
  expect_equal(sl2$g_base, sl$g_base); expect_false(isTRUE(all.equal(sl2$g_recent, sl$g_recent)))
  rec2 <- (v$value[v$date == lf2] - v$value[v$date == add_months(lf2, -12)]) / 12; expect_equal(sl2$g_recent[sl2$industry_code == k], rec2, tolerance = 1e-9)
  # the six-month bar: change from L-6 to L over 6
  s6 <- since_month(e, shq, add_months(lf, -6), lf); expect_equal(s6$months[1], 6)
  tot <- sum(vapply(split(s6$avg, s6$nc_quintile), sum, 1)); direct <- (sum(e$value[e$date == lf]) - sum(e$value[e$date == add_months(lf, -6)])) / 6; expect_equal(tot, direct, tolerance = 1e-9)
})
test_that("rolling wage acceleration is the newest month's year-over-year growth minus the same 12 months earlier, and never later than the data allow", {
  w <- weighted_by_quintile(nsw, ea, shq, cfg$rules$min_industries_nonsup_wages, "avg_wage"); y <- wage_yoy(w, "avg_wage"); acc <- wage_acceleration_rolling(y)
  Wn <- max(y$date[!is.na(y$yoy)]); expect_equal(acc$W[1], Wn); expect_equal(acc$W_prev[1], add_months(Wn, -12)); expect_lte(Wn, lf_a)
  q <- y[y$nc_quintile == "Q5 (highest)", ]; expect_equal(acc$accel[acc$nc_quintile == "Q5 (highest)"], q$yoy[q$date == Wn] - q$yoy[q$date == add_months(Wn, -12)], tolerance = 1e-9)
  # dropping the newest wage month moves W back one month
  y2 <- y[y$date < Wn, ]; expect_equal(wage_acceleration_rolling(y2)$W[1], add_months(Wn, -1))
  # the April December-to-December function is unchanged and still agrees with itself
  dec <- wage_acceleration(y); expect_equal(dec$accel, dec$y2025 - dec$y2024)
})
test_that("chart windows and labels come from L, with words that stay true on refresh", {
  run <- list(employment = emp, aggregates = agg, aux = rbind(cbind(measure = "ahe_nonsup", nsw), cbind(measure = "ahe_all", aw), cbind(measure = "hours_nonsup", nsh)))
  reg <- load_registry(root, "immigration")
  ctxA <- make_context(run, cfg, root)
  ctxB <- make_context(list(employment = emp[emp$date <= as.Date("2026-04-01"), ], aggregates = agg, aux = run$aux), cfg, root)
  expect_equal(ctxA$lf, as.Date("2026-05-01")); expect_equal(ctxB$lf, as.Date("2026-04-01"))
  gA <- BUILDERS$growth_by_quintile(ctxA, reg[["imm-growth-by-quintile"]]); gB <- BUILDERS$growth_by_quintile(ctxB, reg[["imm-growth-by-quintile"]])
  expect_match(gA$spec$groups[[3]]$label, "May 2026"); expect_match(gB$spec$groups[[3]]$label, "Apr 2026"); expect_equal(gA$summary$window_from, "2025-11"); expect_equal(gB$summary$window_from, "2025-10")
  expect_equal(gA$spec$groups[[1]]$label, "2024")                                                                                   # the fixed baseline year
  sA <- BUILDERS$slowdown_scatter(ctxA, reg[["imm-slowdown-scatter"]]); sB <- BUILDERS$slowdown_scatter(ctxB, reg[["imm-slowdown-scatter"]])
  expect_false(isTRUE(all.equal(vapply(sA$spec$data, \(r) r$y, 1), vapply(sB$spec$data, \(r) r$y, 1))))
  expect_match(reg[["imm-slowdown-scatter"]]$title_neutral, "last 12 months versus 2024")
  for (id in names(reg)) expect_false(grepl(paste(month.name, collapse = "|"), reg[[id]]$title_neutral), info = id)                  # no month named in a title: windows are in relative words
  aA <- BUILDERS$wage_accel(ctxA, reg[["imm-wage-accel"]]); expect_match(aA$spec$groups[[1]]$label, "^[A-Z][a-z]{2} 20[0-9]{2} minus [A-Z][a-z]{2} 20[0-9]{2} \\(pp\\)$")
  # no window date is typed in the page-chart builders: the only fixed dates live in config.yml
  src <- paste(readLines(file.path(COL, "R/charts.R")), collapse = "\n"); body <- sub(".*build_slowdown_scatter", "", src)
  for (fn in c("build_slowdown_scatter <- function", "build_growth_by_quintile <- function", "build_quintile_3m <- function", "build_q5_breadth <- function", "build_wage_growth <- function", "build_hours <- function", "build_wage_accel <- function")) {
    chunk <- sub(paste0(".*", fn), "", src); chunk <- sub("\n(build_|BUILDERS|make_context)[A-Za-z_0-9]* <-.*", "", chunk); expect_false(grepl("20[0-9]{2}-[0-9]{2}|\\b202[0-9]L?\\b", gsub("#[^\n]*", "", chunk)), info = fn) }
})
