#!/usr/bin/env Rscript
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) %in% 1:2)
archive <- args[[1]]
stamp_text <- str_match(basename(archive), "^fred-([0-9]{8}T[0-9]{4}Z)[.]zip$")[,2]
retrieved_utc <- format(strptime(stamp_text, "%Y%m%dT%H%MZ", tz="UTC"), "%Y-%m-%dT%H:%M:%SZ", tz="UTC")
stopifnot(!is.na(retrieved_utc))
registry <- load_registry(getwd(), "rates")
read_snapshot <- function(file) {
  read_csv(unz(archive, file), show_col_types = FALSE) |>
    rename(date = observation_date) |>
    filter(between(date, as.Date("2022-01-01"), as.Date(retrieved_utc))) |>
    arrange(date)
}
daily <- read_snapshot("daily.csv")
curve <- daily |> drop_na()
weekly <- read_snapshot("weekly,_ending_thursday.csv") |> drop_na()
stopifnot(!anyDuplicated(daily$date), !anyDuplicated(weekly$date))
# Match the survey window, accounting for early publication on holidays.
weekly <- weekly |> rowwise() |> mutate(
  thursday = date + (4L - as.POSIXlt(date)$wday),
  benchmark = mean(daily$DGS10[daily$date >= thursday - 7 & daily$date < min(date, thursday)], na.rm = TRUE),
  spread = 100 * (MORTGAGE30US - benchmark)
) |> ungroup() |> filter(is.finite(spread))
run_id <- new_id("run")
build_id <- new_id("build")
run_dir <- file.path("collections/rates/data/runs", run_id)
build_dir <- file.path("collections/rates/work/builds", build_id)
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
reference_month <- format(max(curve$date), "%Y-%m")
macro_bundle <- Sys.getenv("RATES_MACRO_BUNDLE", file.path(dirname(archive), "macro-20261118.zip"))
input_paths <- c(args, macro_bundle)
run <- list(status = "complete", reference_month = reference_month, retrieved_utc = retrieved_utc,
            inputs_sha256 = as.list(setNames(vapply(input_paths, sha256_file, ""), basename(input_paths))))
create_immutable_dir(build_dir)
pct <- list(decimals = 1, suffix = "%")
results <- list()

emit <- function(id, type, subtitle, fields, data, caption, observation = max(data$date)) {
  id <- paste0("rates-", id)
  title <- registry[[id]]$title_neutral
  stopifnot(length(title) == 1L, nchar(subtitle) <= 120L)
  spec <- c(list(schema = 1L, id = id, type = type, title = title, subtitle = subtitle,
                 caption = caption), fields)
  dir <- file.path(build_dir, "charts", id)
  dir.create(dir, recursive = TRUE)
  write_json_pretty(spec, file.path(dir, "spec.json"))
  write_csv(data, file.path(dir, "data.csv"))
  write_json_pretty(list(id = id, latest_observation = observation), file.path(dir, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = list(latest_observation = as.character(observation)))
}

treasury <- "Federal Reserve Board via FRED, daily. Mike Konczal."
mortgage <- "Freddie Mac and Federal Reserve Board via FRED, weekly. Mike Konczal."
line <- function(id, rows, labels, subtitle, suffix, caption) {
  stopifnot(nrow(rows) > 1, all(is.finite(as.matrix(rows[-1]))))
  series <- map2(seq_along(labels), labels, function(i, label) {
    list(key = names(rows)[i+1], label = label, color = c("#1F5A7A", "#A54848")[i])
  })
  emit(id, "line", subtitle, list(data = rows, series = series,
       y = list(decimals = if (suffix == "%") 2 else 0, suffix = suffix)), rows, caption)
}
tryCatch({
  maturities <- c(DGS3MO="3 mo", DGS1="1 yr", DGS2="2 yr", DGS5="5 yr", DGS10="10 yr", DGS30="30 yr")
  rows <- select(curve, date, all_of(names(maturities)))
  stopifnot(nrow(rows) > 1L, nrow(weekly) > 1L)
  emit("curve", "yield_curve", "Constant-maturity yields, percent, or their change in basis points.",
       list(data = rows, maturities = tibble(key=names(maturities), label=unname(maturities))), rows, treasury)
  line("components", transmute(curve, date, real=DFII10, breakeven=DGS10-DFII10),
       c("Real yield","Inflation compensation"), "Ten-year yields, percent.", "%", treasury)
  line("slope", transmute(curve, date, slope=100*(DGS10-DGS2)), "10-year minus 2-year",
       "Difference between Treasury yields, basis points.", " bp", treasury)
  line("mortgage", select(weekly, date, MORTGAGE30US, benchmark), c("30-year mortgage","10-year Treasury"),
       "National conforming purchase mortgage rate and survey-window Treasury yield, percent.", "%", mortgage)
  line("spread", select(weekly, date, spread), "Mortgage spread",
       "Mortgage rate less the survey-window Treasury yield, basis points.", " bp", mortgage)
  # Fannie Mae, "What Determines the Rate on a 30-Year Mortgage?" (Dec. 2024).
  # October 2023's secondary spread is published. The other leg uses rounded rates.
  breakdown <- tibble(period = "October 2023 (monthly)", borrower = 7.8, treasury = 4.8,
                      current_coupon = treasury + 1.73)
  survey <- tail(weekly, 1)
  coupon <- NA_real_
  if (length(args) == 2L) {
    marks <- read_csv(args[2], col_types = cols(date = col_date(), current_coupon = col_double()))
    days <- daily |> filter(date >= survey$thursday - 7, date < min(survey$date, survey$thursday),
                            is.finite(DGS10)) |> pull(date)
    stopifnot(length(days) > 0, !anyDuplicated(marks$date))
    aligned <- marks$current_coupon[match(days, marks$date)]
    if (any(!is.finite(aligned))) stop("Missing current-coupon yield on a benchmark trading day")
    coupon <- mean(aligned)
  }
  breakdown <- bind_rows(breakdown, tibble(period = paste("Week of", survey$date),
    borrower = survey$MORTGAGE30US, treasury = survey$benchmark, current_coupon = coupon)) |>
    mutate(primary = 100*(borrower-current_coupon), secondary = 100*(current_coupon-treasury),
           total = 100*(borrower-treasury))
  complete <- drop_na(breakdown)
  stopifnot(all(abs(complete$primary + complete$secondary - complete$total) < 1e-7))
  columns <- map2(c("primary","secondary","total"),
    c("Borrower over MBS","MBS over Treasury","Total"),
    function(key,label) list(key=key,label=label,decimals=0))
  emit("mortgage-components", "table", "Spread between rates, basis points.",
       list(row_key="period",row_header="Period",columns=columns,rows=breakdown),
       breakdown,"Fannie Mae, Freddie Mac and Federal Reserve Board. Mike Konczal.",survey$date)
  payment <- weekly |> transmute(date, payment=100000*(MORTGAGE30US/1200)/(-expm1(-360*log1p(MORTGAGE30US/1200))))
  line("payment",payment,"Monthly payment","Monthly principal and interest in dollars per $100,000 borrowed.","",
       "Freddie Mac via FRED. Fixed rate and 360 monthly payments. Mike Konczal.")
  source("collections/rates/scripts/macro-charts.R")
  build_macro_charts(macro_bundle, as.Date(retrieved_utc))
  stopifnot(setequal(names(results), names(registry)))
  write_json_pretty(list(build_id = build_id, run_id = run_id, reference_month = reference_month,
                         built_at = stamp, run_status = "complete", retrieved_utc = retrieved_utc,
                         results = results), file.path(build_dir, "manifest.json"))
  files <- list.files(build_dir, recursive = TRUE)
  writeLines(paste(vapply(file.path(build_dir, files), sha256_file, ""), files), file.path(build_dir, "SHA256SUMS"))
  create_immutable_dir(run_dir)
  write_json_pretty(run, file.path(run_dir, "manifest.json"))
}, error = function(e) {
  unlink(c(build_dir, run_dir), recursive = TRUE)
  stop(conditionMessage(e), call. = FALSE)
})
cat(build_id, "\n")
