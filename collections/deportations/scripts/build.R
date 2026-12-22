#!/usr/bin/env Rscript
# OFFLINE. Builds the deportations / native-born workers charts directly from an immutable IPUMS run.
# Usage: Rscript collections/deportations/scripts/build.R [--ipums-run-id RUN_ID] [--rehearsal]

suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")

parse_args <- function(args) {
  out <- list(ipums_run_id = NULL, rehearsal = FALSE)
  i <- 1L
  while (i <= length(args)) {
    if (args[i] == "--ipums-run-id" && i < length(args)) {
      out$ipums_run_id <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--rehearsal") {
      out$rehearsal <- TRUE; i <- i + 1L
    } else {
      stop("Unknown argument: ", args[i])
    }
  }
  out
}

resolve_ipums_run <- function(repo_root, explicit_id = NULL) {
  required_files <- c(
    "fig2_prime_epop_native_official.csv",
    "prime_sex.csv",
    "dep_educ3_unrate.csv",
    "dep_state_exposure.csv",
    "wage_nominal.csv",
    "flows.csv"
  )
  check_dir <- function(rd) {
    mp <- file.path(rd, "manifest.json")
    if (!file.exists(mp)) return(NULL)
    m <- jsonlite::read_json(mp)
    if (!identical(m$status, "complete")) return(NULL)
    if (!all(file.exists(file.path(rd, required_files)))) return(NULL)
    sums <- readLines(file.path(rd, "SHA256SUMS"))
    hashes <- setNames(sub(" .*", "", sums), sub("^[^ ]+ ", "", sums))
    for (fn in required_files) {
      if (!identical(sha256_file(file.path(rd, fn)), unname(hashes[fn]))) {
        stop("Checksum mismatch for ", file.path(rd, fn))
      }
    }
    list(dir = rd, run_id = basename(rd), manifest = m, rehearsal = isTRUE(m$rehearsal))
  }
  if (!is.null(explicit_id) && nzchar(explicit_id)) {
    rd <- file.path(repo_root, "collections/ipums/data/runs", explicit_id)
    res <- check_dir(rd)
    if (is.null(res)) stop("Explicit IPUMS run missing or lacks deportations tables: ", rd)
    return(res)
  }
  latest_txt <- file.path(repo_root, "collections/ipums/work/latest.txt")
  if (file.exists(latest_txt)) {
    txt <- paste(readLines(latest_txt, warn = FALSE), collapse = "\n")
    m <- regmatches(txt, regexpr("run=run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}", txt))
    if (length(m) == 1L && nzchar(m)) {
      res <- check_dir(file.path(repo_root, "collections/ipums/data/runs", sub("^run=", "", m)))
      if (!is.null(res) && !res$rehearsal) return(res)
    }
  }
  runs <- list.dirs(file.path(repo_root, "collections/ipums/data/runs"), recursive = FALSE, full.names = TRUE)
  cands <- list()
  for (rd in runs) {
    if (startsWith(basename(rd), ".")) next
    res <- check_dir(rd)
    if (is.null(res) || res$rehearsal || isTRUE(res$manifest$draft)) next
    ts <- res$manifest$retrieved_utc %||% res$manifest$imported_utc %||% ""
    cands[[length(cands) + 1L]] <- list(ref = res$manifest$reference_month, ts = ts, res = res)
  }
  if (!length(cands)) stop("No complete IPUMS run with deportations tables found.")
  ord <- order(vapply(cands, `[[`, "", "ref"), vapply(cands, `[[`, "", "ts"), decreasing = TRUE)
  cands[[ord[1L]]]$res
}

opts <- parse_args(commandArgs(trailingOnly = TRUE))
repo_root <- getwd()
ipums_src <- resolve_ipums_run(repo_root, opts$ipums_run_id)
is_rehearsal <- isTRUE(opts$rehearsal) || isTRUE(ipums_src$rehearsal)

root <- "collections/deportations"
read_in <- function(f) read_csv(file.path(ipums_src$dir, f), show_col_types = FALSE)
registry <- load_registry(repo_root, "deportations")

run_id <- new_id("run")
build_id <- new_id("build")
out <- file.path(root, "work/builds", build_id)
out_stage <- file.path(root, "work/builds", paste0(".", build_id))
run_dir <- file.path(root, "data/runs", run_id)
run_stage <- file.path(root, "data/runs", paste0(".", run_id))
create_immutable_dir(out_stage)
create_immutable_dir(run_stage)
cleanup_stages <- function() {
  if (dir.exists(out_stage)) { Sys.chmod(out_stage, "0755"); unlink(out_stage, recursive = TRUE) }
  if (dir.exists(run_stage)) { Sys.chmod(run_stage, "0755"); unlink(run_stage, recursive = TRUE) }
}

results <- list()
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

emit <- function(id, type, subtitle, caption, rows, latest, fields) {
  path <- file.path(out_stage, "charts", id)
  dir.create(path, recursive = TRUE)
  spec <- c(list(schema = 1L, id = id, type = type, title = registry[[id]]$title_neutral,
                 subtitle = subtitle, caption = caption), fields)
  write_json_pretty(spec, file.path(path, "spec.json"))
  write_csv(rows, file.path(path, "data.csv"))
  write_json_pretty(list(id = id, latest_observation = as.character(latest)), file.path(path, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = list(latest_observation = as.character(latest)))
}

tryCatch({
epop_official_df <- read_in("fig2_prime_epop_native_official.csv")
latest_month <- max(epop_official_df$date[!is.na(epop_official_df$prime_epop_nat)])
ipums_ref <- ipums_src$manifest$reference_month
# Guard against BLS running ahead of IPUMS
if (format(latest_month, "%Y-%m") != ipums_ref) {
  stop("Official BLS native EPOP latest month (", format(latest_month, "%Y-%m"),
       ") != IPUMS reference month (", ipums_ref, ")")
}

# Show the most recent 4 calendar years (oldest to newest in gray, gold, orange, teal) so 2027+ stays readable.
cur_year <- year(latest_month)
first_year <- max(2023L, cur_year - 3L)
display_years <- seq(first_year, cur_year)
palette_4 <- c("#8b95a0", "#e0a81e", "#d55e00", "#0f5c66")
yr_colors <- tail(palette_4, length(display_years))
cur_key <- paste0("y", cur_year)
yr_series <- map2(display_years, yr_colors, \(y, col) list(key = paste0("y", y), label = as.character(y), color = col))

# 1. Native-born prime-age EPOP (overall BLS + men IPUMS), tabbed month_lines
epop_all_raw <- epop_official_df |>
  mutate(yr = year(date), month = month(date), val = round(100 * prime_epop_nat, 2)) |>
  filter(yr >= first_year, yr <= cur_year)
epop_all_wide <- epop_all_raw |>
  select(month, yr, val) |>
  pivot_wider(names_from = yr, values_from = val, names_prefix = "y") |>
  complete(month = 1:12) |>
  arrange(month)

epop_men_raw <- read_in("prime_sex.csv") |>
  filter(sex == "Men", yr >= first_year, yr <= cur_year) |>
  transmute(month = mo, yr, val = round(100 * epop, 2))
epop_men_wide <- epop_men_raw |>
  pivot_wider(names_from = yr, values_from = val, names_prefix = "y") |>
  complete(month = 1:12) |>
  arrange(month)

epop_csv <- bind_rows(
  mutate(epop_all_wide, group = "All native-born (25-54)", .before = 1),
  mutate(epop_men_wide, group = "Native-born men (25-54)", .before = 1)
)
emit(
  "dep-native-prime-epop", "month_lines",
  "Employment-to-population ratio for native-born adults ages 25–54, percent.",
  "BLS published CPS (overall) and IPUMS CPS (men), not seasonally adjusted. Oct 2025 missing. Mike Konczal.",
  epop_csv, latest_month,
  list(
    series = yr_series,
    y = list(suffix = "%", decimals = 1L, tip_decimals = 2L),
    no_windows = TRUE,
    label_keys = list(cur_key),
    data = epop_all_wide,
    views = list(
      list(
        label = "All native-born (25–54)",
        subtitle = "Employment-to-population ratio for native-born adults ages 25–54, percent.",
        series = yr_series,
        label_keys = list(cur_key),
        data = epop_all_wide
      ),
      list(
        label = "Native-born men (25–54)",
        subtitle = "Employment-to-population ratio for native-born men ages 25–54, percent.",
        series = yr_series,
        label_keys = list(cur_key),
        data = epop_men_wide
      )
    )
  )
)

# 2. Native-born prime-age unemployment by education (3-month MA), tabbed month_lines
educ_raw <- read_in("dep_educ3_unrate.csv") |>
  filter(year >= first_year, year <= cur_year) |>
  mutate(val = round(100 * unrate_3m, 2))
educ_levels <- c("Less than high school", "High school diploma", "Some college or associate")
educ_wide_list <- map(educ_levels, function(lvl) {
  educ_raw |>
    filter(educ3 == lvl) |>
    select(month, year, val) |>
    pivot_wider(names_from = year, values_from = val, names_prefix = "y") |>
    complete(month = 1:12) |>
    arrange(month)
})
names(educ_wide_list) <- educ_levels
educ_csv <- imap_dfr(educ_wide_list, ~mutate(.x, education = .y, .before = 1))

emit(
  "dep-education-unrate", "month_lines",
  "Three-month moving average unemployment rate for native-born adults ages 25–54, percent.",
  "IPUMS CPS, not seasonally adjusted. October 2025 missing from CPS. Mike Konczal.",
  educ_csv, latest_month,
  list(
    series = yr_series,
    y = list(suffix = "%", decimals = 1L, tip_decimals = 2L),
    no_windows = TRUE,
    label_keys = list(cur_key),
    data = educ_wide_list[["Less than high school"]],
    views = map(educ_levels, function(lvl) {
      list(
        label = lvl,
        subtitle = paste0("Three-month moving average unemployment rate (", tolower(lvl), ", ages 25–54), percent."),
        series = yr_series,
        label_keys = list(cur_key),
        data = educ_wide_list[[lvl]]
      )
    })
  )
)

# 3. State exposure scatter: change in noncitizen employment share vs. change in native-born EPOP
st_raw <- read_in("dep_state_exposure.csv") |>
  drop_na(d_nc, d_nat_epop, d_nat_menoba)
post_lbl <- if (all(c("post_start", "post_end") %in% names(st_raw))) {
  sprintf("%s–%s", format(as.Date(st_raw$post_start[1L]), "%b %Y"),
          format(as.Date(st_raw$post_end[1L]), "%b %Y"))
} else {
  "latest 12 months"
}
st_all <- st_raw |> transmute(
  name = state_name,
  x = round(d_nc, 2),
  y = round(d_nat_epop, 2),
  tip = sprintf("%s (%s)\nNoncitizen emp/pop change: %+.2f pp\nNative prime-age EPOP change: %+.2f pp",
                state_name, abb, d_nc, d_nat_epop)
)
st_men <- st_raw |> transmute(
  name = state_name,
  x = round(d_nc, 2),
  y = round(d_nat_menoba, 2),
  tip = sprintf("%s (%s)\nNoncitizen emp/pop change: %+.2f pp\nNative non-BA men EPOP change: %+.2f pp",
                state_name, abb, d_nc, d_nat_menoba)
)

emit(
  "dep-state-exposure", "scatter",
  "Percentage-point change from calendar 2024 to the latest 12 months across 50 states.",
  sprintf("IPUMS CPS, prime-age adults (25–54), 2024 vs. %s. Unweighted OLS fit. Mike Konczal.", post_lbl),
  st_raw |> select(state_name, abb, d_nc, d_nat_epop, d_nat_menoba), latest_month,
  list(
    x = list(label = "Change in noncitizen employment share of prime-age pop (pp)", decimals = 1L, suffix = " pp", signed = TRUE),
    y = list(label = "Change in native-born prime-age EPOP (pp)", decimals = 1L, suffix = " pp", signed = TRUE),
    color = "#0f5c66",
    fit = TRUE,
    fit_ci = TRUE,
    data = st_all,
    views = list(
      list(
        label = "All native-born (25–54)",
        subtitle = "State change in noncitizen employment share vs. native-born prime-age EPOP, percentage points.",
        data = st_all
      ),
      list(
        label = "Native non-BA men",
        subtitle = "State change in noncitizen employment share vs. native-born non-BA men’s EPOP, percentage points.",
        data = st_men
      )
    )
  )
)

# 4. Nominal hourly wage growth for native-born workers across percentiles (12-month rolling window)
wages_raw <- read_in("wage_nominal.csv") |>
  filter(window == 12, date >= as.Date("2023-01-01")) |>
  transmute(date, pctile, yoy = round(100 * yoy, 2)) |>
  pivot_wider(names_from = pctile, values_from = yoy) |>
  arrange(date)

emit(
  "dep-wage-percentiles", "line",
  "Twelve-month percent change in nominal hourly wages for native-born workers (12-month rolling sample).",
  "IPUMS CPS Outgoing Rotation Groups, not seasonally adjusted. Mike Konczal.",
  wages_raw, max(wages_raw$date),
  list(
    data = wages_raw,
    show_latest = TRUE,
    y = list(suffix = "%", decimals = 1L),
    series = list(
      list(key = "p10", label = "10th percentile", color = "#0f5c66"),
      list(key = "p20", label = "20th percentile", color = "#d55e00"),
      list(key = "p40", label = "40th percentile", color = "#e0a81e"),
      list(key = "p50", label = "Median (50th)", color = "#2f7eb2")
    ),
    windows = list(list(id = "all", label = "Since 2023", start = "2023-01-01")),
    default_window = "all"
  )
)

# 5. Job-finding rate (UE) for unemployed native-born prime-age workers (trailing 12-calendar-month average)
# Sep & Oct 2025 origin months are both absent (Oct 2025 CPS missing), so allow >= 10 observed months in a 12-calendar-month window.
cal_ma12_flows <- function(dates, vals, min_obs = 10L) {
  n <- length(dates)
  out <- rep(NA_real_, n)
  for (k in seq_len(n)) {
    lo <- seq(dates[k], by = "-11 months", length.out = 2L)[2L]
    idx <- which(dates >= lo & dates <= dates[k])
    if (length(idx) >= min_obs && dates[1L] <= lo) out[k] <- mean(vals[idx], na.rm = TRUE)
  }
  out
}

flows_raw <- read_in("flows.csv") |>
  filter(grp %in% c("Native prime-age", "Native prime, no BA")) |>
  arrange(grp, date) |>
  group_by(grp) |>
  mutate(ue_12m = round(100 * cal_ma12_flows(date, UE, min_obs = 10L), 2)) |>
  ungroup() |>
  filter(date >= as.Date("2016-01-01"), !is.na(ue_12m)) |>
  mutate(key = if_else(grp == "Native prime-age", "all_native", "noba_native")) |>
  select(date, key, ue_12m) |>
  pivot_wider(names_from = key, values_from = ue_12m) |>
  arrange(date)

emit(
  "dep-job-finding", "line",
  "Monthly unemployment-to-employment transition rate, trailing 12-calendar-month average, percent.",
  "IPUMS CPS linked monthly microdata, native-born adults ages 25–54. Sep–Oct 2025 origins missing. Mike Konczal.",
  flows_raw, max(flows_raw$date),
  list(
    data = flows_raw,
    show_latest = TRUE,
    y = list(suffix = "%", decimals = 1L),
    series = list(
      list(key = "all_native", label = "All native-born (25–54)", color = "#0f5c66"),
      list(key = "noba_native", label = "Native-born, no BA (25–54)", color = "#d55e00")
    ),
    windows = list(
      list(id = "2019", label = "Since 2019", start = "2019-01-01"),
      list(id = "2016", label = "Since 2016", start = "2016-01-01")
    ),
    default_window = "2019"
  )
)

# Manifests, checksums, and atomic install
retrieved <- ipums_src$manifest$retrieved_utc %||% ipums_src$manifest$imported_utc %||% stamp
reference_month <- format(latest_month, "%Y-%m")
meta <- list(
  status = "complete",
  reference_month = reference_month,
  rehearsal = is_rehearsal,
  retrieved_utc = retrieved,
  upstream_ipums_run = ipums_src$run_id
)
write_json_pretty(meta, file.path(run_stage, "manifest.json"))
stopifnot(setequal(names(results), names(registry)))
write_json_pretty(
  c(meta, list(build_id = build_id, run_id = run_id, built_at = stamp, run_status = "complete", results = results)),
  file.path(out_stage, "manifest.json")
)
out_files <- sort(list.files(out_stage, recursive = TRUE))
writeLines(paste(vapply(file.path(out_stage, out_files), sha256_file, ""), out_files), file.path(out_stage, "SHA256SUMS"))
if (!file.rename(run_stage, run_dir)) stop("Failed to install run: ", run_dir)
if (!file.rename(out_stage, out)) stop("Failed to install build: ", out)
lock_dir(out)

print(tail(wages_raw, 2))
print(tail(flows_raw, 2))
cat("State OLS all slope:", round(coef(lm(y ~ x, data = st_all))[2], 3),
    "| non-BA men slope:", round(coef(lm(y ~ x, data = st_men))[2], 3), "\n")
cat(sprintf("Build: %s (ref %s%s)\n", build_id, reference_month, if (is_rehearsal) " [REHEARSAL]" else ""))
}, error = function(e) {
  cleanup_stages()
  stop(conditionMessage(e), call. = FALSE)
})
