# Offline build: Rscript collections/deportations/scripts/build.R
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")

root <- "collections/deportations"
inputs <- file.path(root, "inputs")
read_in <- function(f) read_csv(file.path(inputs, f), show_col_types = FALSE)
registry <- load_registry(getwd(), "deportations")

run_id <- new_id("run")
build_id <- new_id("build")
out <- file.path(root, "work/builds", build_id)
run <- file.path(root, "data/runs", run_id)
create_immutable_dir(out)
create_immutable_dir(run)
results <- list()
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

emit <- function(id, type, subtitle, caption, rows, latest, fields) {
  path <- file.path(out, "charts", id)
  dir.create(path, recursive = TRUE)
  spec <- c(list(schema = 1L, id = id, type = type, title = registry[[id]]$title_neutral,
                 subtitle = subtitle, caption = caption), fields)
  write_json_pretty(spec, file.path(path, "spec.json"))
  write_csv(rows, file.path(path, "data.csv"))
  write_json_pretty(list(id = id, latest_observation = as.character(latest)), file.path(path, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = list(latest_observation = as.character(latest)))
}

provenance_retrieved <- function(dir) {   # newest retrieved_utc in inputs/PROVENANCE.json (the input vintage, kept with the inputs)
  pv <- jsonlite::fromJSON(file.path(dir, "PROVENANCE.json"), simplifyVector = FALSE)$files
  stopifnot(length(pv) > 0, all(setdiff(list.files(dir), "PROVENANCE.json") %in% names(pv)))
  max(vapply(pv, \(x) x$retrieved_utc, ""))
}
# Latest month of the analysis exports (the official native-born EPOP series): drives every chart's latest observation and the manifests.
latest_month <- max(read_in("fig2_prime_epop_native_official.csv")$date)
# Year lines: 2023 through the latest year, oldest to newest in gray, gold, orange, teal (the newest year is the labeled one).
cur_year <- year(latest_month); stopifnot(cur_year - 2023 + 1 == 4)   # four lines, four colors: a new year needs a palette decision
cur_key <- paste0("y", cur_year)
yr_series <- map2(2023:cur_year, c("#8b95a0", "#e0a81e", "#d55e00", "#0f5c66"), \(y, col) list(key = paste0("y", y), label = as.character(y), color = col))

# 1. Native-born prime-age EPOP (overall BLS + men IPUMS), tabbed month_lines
epop_all_raw <- read_in("fig2_prime_epop_native_official.csv") |>
  mutate(yr = year(date), month = month(date), val = round(100 * prime_epop_nat, 2)) |>
  filter(yr >= 2023)
epop_all_wide <- epop_all_raw |>
  select(month, yr, val) |>
  pivot_wider(names_from = yr, values_from = val, names_prefix = "y") |>
  complete(month = 1:12) |>
  arrange(month)

epop_men_raw <- read_in("h3_native_prime_epop_by_sex_monthly.csv") |>
  filter(sex == "Men", yr >= 2023) |>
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
educ_raw <- read_in("h5_native_unrate_educ3_monthly.csv") |>
  filter(year >= 2023) |>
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
st_raw <- read_in("h11_state_exposure_panel.csv") |>
  drop_na(d_nc, d_nat_epop, d_nat_menoba)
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
  "Percentage-point change from 2024 to 2025–2026 across 50 states.",
  "IPUMS CPS, prime-age adults (25–54). Line shows unweighted OLS fit. Mike Konczal.",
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
wages_raw <- read_in("h5_native_nominal_wage_percentiles_monthly.csv") |>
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

# 5. Job-finding rate (UE) for unemployed native-born prime-age workers (12-month rolling average)
flows_raw <- read_in("h7_flows_monthly.csv") |>
  filter(grp %in% c("Native prime-age", "Native prime, no BA")) |>
  arrange(grp, date) |>
  group_by(grp) |>
  mutate(ue_12m = round(100 * zoo::rollapplyr(UE, 12, mean, na.rm = TRUE, fill = NA), 2)) |>
  ungroup() |>
  filter(date >= as.Date("2016-01-01")) |>
  mutate(key = if_else(grp == "Native prime-age", "all_native", "noba_native")) |>
  select(date, key, ue_12m) |>
  pivot_wider(names_from = key, values_from = ue_12m) |>
  arrange(date)

emit(
  "dep-job-finding", "line",
  "Monthly unemployment-to-employment transition rate, 12-month rolling average, percent.",
  "IPUMS CPS linked monthly microdata, native-born adults ages 25–54. Mike Konczal.",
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

# Manifests and checksums
in_files <- list.files(inputs, full.names = TRUE)
stopifnot(all(file.copy(in_files, run)))
retrieved <- provenance_retrieved(inputs)
reference_month <- format(latest_month, "%Y-%m")
write_json_pretty(
  list(status = "complete", reference_month = reference_month, retrieved_utc = retrieved,
       inputs_sha256 = as.list(setNames(vapply(file.path(run, basename(in_files)), sha256_file, ""), basename(in_files)))),
  file.path(run, "manifest.json")
)
stopifnot(setequal(names(results), names(registry)))
write_json_pretty(
  list(build_id = build_id, run_id = run_id, reference_month = reference_month,
       built_at = stamp, retrieved_utc = retrieved, run_status = "complete", results = results),
  file.path(out, "manifest.json")
)
out_files <- list.files(out, recursive = TRUE)
writeLines(paste(vapply(file.path(out, out_files), sha256_file, ""), out_files), file.path(out, "SHA256SUMS"))
print(tail(wages_raw, 2))
print(tail(flows_raw, 2))
cat("State OLS all slope:", round(coef(lm(y ~ x, data = st_all))[2], 3),
    "| non-BA men slope:", round(coef(lm(y ~ x, data = st_men))[2], 3), "\n")
message(build_id)
