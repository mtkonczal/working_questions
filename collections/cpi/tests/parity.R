#!/usr/bin/env Rscript
# Source-script parity: run the ORIGINAL functions from the sibling BLS-CPI-Inflation-Analysis repo and the cpi/ code on the SAME saved run,
# and compare. Usage: Rscript collections/cpi/tests/parity.R [--run-id <run-id>] [--build-id <build-id>] [--source-repo <path>]
# The original files are parsed and only their function definitions are evaluated (no downloads, no plotting, no ggsave).
suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(readr); library(lubridate); library(stringr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)]); d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) d <- dirname(d); d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R")); for (f in c("snapshot", "calc", "charts")) source(file.path(root, "collections/cpi/R", paste0(f, ".R")))
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
src <- getarg("--source-repo") %||% normalizePath(file.path(root, "..", "BLS-CPI-Inflation-Analysis"), mustWork = FALSE)
if (!dir.exists(src)) { cat("SKIP: source repo not found at", src, "\n"); quit(status = 0) }
runs <- sort(list.files(file.path(root, "collections/cpi/data/runs"), pattern = "^run-")); run_id <- getarg("--run-id") %||% tail(runs, 1)
run <- load_run(root, run_id); cfg <- yaml::read_yaml(file.path(root, "collections/cpi/config.yml")); ref <- as.Date(paste0(run$manifest$reference_month, "-01"))

# Evaluate only top-level function definitions from the original files.
library(magrittr); src_env <- new.env(parent = globalenv())
for (file in c("0_run_analysis.R", "scripts/02_general_graphic_scripts.R")) {
  exprs <- parse(file.path(src, file), keep.source = FALSE)
  for (e in exprs) if (is.call(e) && identical(e[[1]], as.name("<-")) && is.call(e[[3]]) && identical(e[[3]][[1]], as.name("function"))) eval(e, src_env)
}
for (fn in c("create_cpi_changes", "fill_single_na_geomean", "make_three_six_data", "subtract_cpi_items")) stopifnot(exists(fn, src_env))

fails <- 0; ok <- function(label, cond, detail = "") { cat(sprintf("%s  %s %s\n", if (cond) "PASS" else "FAIL", label, detail)); if (!cond) fails <<- fails + 1 }
same <- function(x, y, tol = 1e-12) { b <- !is.na(x) & !is.na(y); only <- sum(xor(is.na(x), is.na(y))); c(n = sum(b), maxdiff = if (any(b)) max(abs(x[b] - y[b])) else 0, only_one_side = only) }

# ---- baseline table exactly as 0_run_analysis.R builds it (from PUBLISHED values; `value` is untouched in the stored table)
base <- run$cpi %>% filter(period != "M13", seasonal == "S", area_code == "0000", periodicity_code == "R")
base <- src_env$fill_single_na_geomean(base); base <- src_env$create_cpi_changes(base)
mine_ctx <- make_context(run$cpi, cfg, root, ref)

cmp <- function(col) { j <- inner_join(base %>% select(series_id, date, b = !!col), mine_ctx$sa %>% select(series_id, date, m = !!col), by = c("series_id", "date")); same(j$b, j$m) }
for (col in c("Pchange1", "Pchange1a", "Wchange1a")) { r <- cmp(col)
  cat(sprintf("     %-10s compared %d, max |diff| %.3g, NA on one side only: %d\n", col, r["n"], r["maxdiff"], r["only_one_side"]))
  ok(paste("filled table:", col, "identical where both defined"), r["maxdiff"] < 1e-12) }
# 3/6/12-month horizons: the original uses POSITIONAL lag(); ours is calendar-matched. They may differ ONLY where the original's lag lands on a
# different month than k calendar months back (intermittently priced items with absent rows). Prove every differing cell is of that kind.
for (k in c(3, 6, 12)) {
  col <- c(`3` = "Pchange3", `6` = "Pchange6", `12` = "Pchange12")[[as.character(k)]]
  pos <- base %>% arrange(series_id, date) %>% group_by(series_id) %>% mutate(lag_date = lag(date, k)) %>% ungroup() %>% select(series_id, date, lag_date, b = !!col)
  j <- inner_join(pos, mine_ctx$sa %>% select(series_id, date, m = !!col), by = c("series_id", "date")) %>% filter(!is.na(b), !is.na(m), abs(b - m) > 1e-12)
  wrong_reach <- j %>% filter(lag_date == seq_months(date, -k))
  cat(sprintf("     %-10s cells differing from positional lag: %d (%d items); of those, positional lag landed on the SAME calendar month: %d\n", col, nrow(j), n_distinct(j$series_id), nrow(wrong_reach)))
  ok(paste(col, "differs from the source only where its positional lag reaches across a missing month"), nrow(wrong_reach) == 0)
  agg <- j %>% inner_join(mine_ctx$sa %>% distinct(series_id, item_name), by = "series_id") %>% filter(item_name %in% c("All items", "All items less food and energy", "All items less food, shelter, energy, and used cars and trucks", "Shelter", "Energy", "Food", "Services less energy services", "Commodities less food and energy commodities"))
  ok(paste(col, "headline/core aggregates identical to the source"), nrow(agg) == 0)
}
# Where the two differ in WHICH cells are defined, it must be calendar-vs-positional lag on intermittently priced items. List them.
j <- inner_join(base %>% select(series_id, item_name, date, b = Pchange1), mine_ctx$sa %>% select(series_id, date, m = Pchange1), by = c("series_id", "date"))
d1 <- j %>% filter(xor(is.na(b), is.na(m))) %>% count(item_name, sort = TRUE); cat("     1-month cells defined on one side only (positional vs calendar lag):", sum(d1$n), "cells,", nrow(d1), "items\n")
core_names <- c("All items", "All items less food and energy", "All items less food, shelter, energy, and used cars and trucks", "Shelter", "Energy", "Food", "Services less energy services", "Commodities less food and energy commodities")
ok("headline/core aggregates: no cell differs in definedness", !any(d1$item_name %in% core_names))

# ---- core 3/6 chart rows (01_three_six_and_onion.R rule, on the source-filled table)
unf <- base %>% filter(item_name == "All items less food and energy") %>% arrange(date)   # the source's filled table; every figure now uses the stored interpolation
exp <- unf %>% transmute(date, m1 = 100 * ((value / lag(value, 1))^12 - 1), m3 = 100 * ((value / lag(value, 3))^4 - 1), m6 = 100 * ((value / lag(value, 6))^2 - 1))
bd <- file.path(root, "collections/cpi/work/builds", getarg("--build-id") %||% tail(list.files(file.path(root, "collections/cpi/work/builds")), 1))
mine <- read.csv(file.path(bd, "charts/cpi-core-momentum/data.csv")) %>% mutate(date = as.Date(date))
j <- inner_join(exp, mine, by = "date", suffix = c("_b", "_m"))
ok("core momentum 1/3/6-month rows", max(abs(j$m1_b - j$m1_m), abs(j$m3_b - j$m3_m), abs(j$m6_b - j$m6_m), na.rm = TRUE) < 1e-3, sprintf("(%d months; CSV rounded to 4 dp)", nrow(j)))

# ---- 3-part core onion (Wchange1a), recomputed from the source rule
o3 <- base %>% filter(item_name %in% c("Services less energy services", "Shelter", "Commodities less food and energy commodities")) %>% select(date, item_name, Wchange1a) %>% pivot_wider(names_from = item_name, values_from = Wchange1a) %>% mutate(rest = `Services less energy services` - Shelter) %>% filter(date == ref)
m3 <- read.csv(file.path(bd, "charts/cpi-onion-core/data.csv")) %>% mutate(date = as.Date(date)) %>% filter(date == ref)
ok("core onion: 3 parts equal source Wchange1a", max(abs(m3$Shelter - 100 * o3$Shelter), abs(m3$Rest.of.core.services - 100 * o3$rest), abs(m3$Core.goods - 100 * o3$`Commodities less food and energy commodities`)) < 1e-3)

# ---- five-part headline onion: source published effects times 12, including missing-month coverage
o5 <- base %>% filter(item_name %in% c("Food", "Energy", "Commodities less food and energy commodities", "Shelter", "Services less energy services")) %>%
  select(date, item_name, effect_1m) %>% pivot_wider(names_from = item_name, values_from = effect_1m) %>%
  transmute(date, Food = 12 * Food, Energy = 12 * Energy, `Core goods` = 12 * `Commodities less food and energy commodities`,
    `Rest of core services` = 12 * (`Services less energy services` - Shelter), Shelter = 12 * Shelter)
m5 <- read.csv(file.path(bd, "charts/cpi-onion-headline/data.csv"), check.names = FALSE) %>% mutate(date = as.Date(date))
j5 <- inner_join(o5, m5, by = "date", suffix = c("_b", "_m"))
parts5 <- setdiff(names(o5), "date")
ok("headline onion: all five published effects and missing months match source rule", nrow(j5) == nrow(m5) &&
  all(vapply(parts5, \(k) { x <- j5[[paste0(k, "_b")]]; y <- j5[[paste0(k, "_m")]]
    identical(is.na(x), is.na(y)) && all(abs(x - y) < 1e-9, na.rm = TRUE) }, logical(1))))

# ---- custom basket: original subtract_cpi_items()
for (spec in list(list(id = "cpi-core-services-breakdown", base = "Services less energy services", sub = c("Shelter", "Medical care services", "Transportation services"), add = "Food away from home", start = "2022-01-01", rest = "Rest of Variable"),
                  list(id = "cpi-core-goods-breakdown", base = "Commodities less food and energy commodities", sub = "Transportation commodities less motor fuel", add = NA, start = "2018-01-01", rest = "Core goods ex autos"))) {
  e <- src_env$subtract_cpi_items(base, spec$start, spec$base, spec$sub, add_on_array = spec$add, rest_name_variable = spec$rest) %>% filter(date == ref) %>% select(item_name, Wchange1a)
  mm <- read.csv(file.path(bd, "charts", spec$id, "data.csv"), check.names = FALSE) %>% mutate(date = as.Date(date)) %>% filter(date == ref) %>% select(-date) %>% pivot_longer(everything(), names_to = "item_name", values_to = "v")
  jj <- inner_join(e, mm, by = "item_name"); ok(paste("subtract_cpi_items:", spec$id), nrow(jj) == nrow(e) && max(abs(100 * jj$Wchange1a - jj$v)) < 1e-3, sprintf("(%d components)", nrow(jj)))
}

# ---- breadth: the source's own pipeline, verbatim logic
lowest <- read_csv(file.path(root, "collections/cpi/support/most_prices.csv"), show_col_types = FALSE) %>% filter(category != "Meta", lowest == 1)
core <- lowest %>% filter(category %in% c("Services", "Goods"))
src_core <- base %>% filter(item_name %in% core$item_name, !is.na(Pchange1)) %>% mutate(p3 = (Pchange1a > 0.03)) %>% group_by(date) %>% summarize(total_3 = sum(p3) / n()) %>% filter(date == ref)
mb <- read.csv(file.path(bd, "charts/cpi-breadth-core/data.csv")) %>% mutate(date = as.Date(date)) %>% filter(date == ref)
ok("breadth (core): share equals source pipeline", abs(mb$unweighted - src_core$total_3) < 1e-9, sprintf("(%.4f)", src_core$total_3))
src_neg <- base %>% filter(item_name %in% lowest$item_name, !is.na(Pchange12), date >= "2013-01-01") %>% mutate(p12 = (Pchange12 < 0)) %>% group_by(date) %>% summarize(total_12 = sum(p12) / n()) %>% filter(date == ref)
mn <- read.csv(file.path(bd, "charts/cpi-negative-share/data.csv")) %>% mutate(date = as.Date(date)) %>% filter(date == ref)
ok("negative-share: equals source pipeline", abs(mn$pct / 100 - src_neg$total_12) < 1e-9)
cat(sprintf("\n%s (%d failure(s))\n", if (fails == 0) "PARITY OK" else "PARITY FAILED", fails)); quit(status = as.integer(fails > 0))
