#!/usr/bin/env Rscript
# scripts/build_data.R
# Self-contained monthly data builder for the Working Questions CES Industry Explorer Lab.
#
# Usage (from any working directory):
#   Rscript content/lab/ces-industry-explorer/scripts/build_data.R --ces-rds path/to/ces.rds
#   Rscript content/lab/ces-industry-explorer/scripts/build_data.R --refresh
#
# When --refresh is passed, pulls fresh BLS CES flat files via tidyusmacro::getBLSFiles("ces")
# using Sys.getenv("BLS_CONTACT_EMAIL"). Otherwise reads --ces-rds (defaulting to
# data/ces_2018_latest.rds if present). Joins the frozen AEI Observed Exposure CSV in
# <lab-dir>/data/ces_ai_exposure.csv and writes <lab-dir>/data/ces_explorer.json.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(lubridate)
  library(readr)
  library(jsonlite)
  library(tidyusmacro)
})

get_script_dir <- function() {
  cmd_args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", cmd_args, value = TRUE)
  if (length(file_arg) > 0) {
    return(dirname(normalizePath(sub("^--file=", "", file_arg[1]))))
  }
  normalizePath("content/lab/ces-industry-explorer/scripts", mustWork = FALSE)
}

build_ces_explorer_data <- function(
  rds_path = "data/ces_2018_latest.rds",
  refresh = FALSE,
  lab_dir = normalizePath(file.path(get_script_dir(), ".."), mustWork = FALSE),
  start_date = as.Date("2019-01-01")
) {
  ai_csv   <- file.path(lab_dir, "data", "ces_ai_exposure.csv")
  json_out <- file.path(lab_dir, "data", "ces_explorer.json")

  if (refresh) {
    email <- Sys.getenv("BLS_CONTACT_EMAIL")
    if (!nzchar(email)) stop("BLS_CONTACT_EMAIL is not set in ~/.Renviron.")
    message("Pulling fresh BLS CES flat files via tidyusmacro::getBLSFiles('ces')...")
    ces <- tidyusmacro::getBLSFiles("ces", email = email, include_averages = FALSE) |>
      dplyr::filter(year >= 2018L)
  } else {
    if (!file.exists(rds_path)) {
      stop("CES RDS file not found at: ", rds_path, "\nPass --ces-rds <path> or --refresh.")
    }
    ces <- readRDS(rds_path)
  }

  emp_sa    <- ces |> dplyr::filter(data_type_code == "01", seasonal == "S", supersector_code != "90")
  ahe_sa    <- ces |> dplyr::filter(data_type_code == "03", seasonal == "S")
  ahe_pn_sa <- ces |> dplyr::filter(data_type_code == "08", seasonal == "S")

  latest_headline <- emp_sa |>
    dplyr::filter(industry_code == "05000000") |>
    dplyr::summarise(d = max(date, na.rm = TRUE)) |>
    dplyr::pull(d)

  latest_detail <- emp_sa |>
    dplyr::count(date) |>
    dplyr::filter(n >= 400L) |>
    dplyr::summarise(d = max(date, na.rm = TRUE)) |>
    dplyr::pull(d)

  diff_codes <- tidyusmacro::cesDiffusionIndex$industry_code

  ahe_latest_codes <- ahe_sa |>
    dplyr::filter(date == latest_detail, !is.na(value)) |>
    dplyr::pull(industry_code) |>
    unique()

  items <- emp_sa |>
    dplyr::filter(date == latest_detail, !is.na(value)) |>
    dplyr::mutate(
      in_diff = industry_code %in% diff_codes,
      s2 = dplyr::case_when(
        supersector_code %in% c("30", "31", "32") ~ "30",
        TRUE ~ supersector_code
      ),
      s2_name = dplyr::case_when(
        s2 == "10" ~ "Mining & logging",
        s2 == "20" ~ "Construction",
        s2 == "30" ~ "Manufacturing",
        s2 == "40" ~ "Trade, trans. & utilities",
        s2 == "50" ~ "Information",
        s2 == "55" ~ "Financial activities",
        s2 == "60" ~ "Prof. & business services",
        s2 == "65" ~ "Education & health",
        s2 == "70" ~ "Leisure & hospitality",
        s2 == "80" ~ "Other services",
        TRUE ~ supersector_name
      ),
      broad = dplyr::case_when(
        s2 %in% c("10", "20", "30") ~ "Goods-producing",
        s2 %in% c("50", "55", "60") ~ "White-collar services",
        TRUE ~ "Consumer & care services"
      )
    ) |>
    dplyr::filter(
      s2 %in% c("10", "20", "30", "40", "50", "55", "60", "65", "70", "80"),
      (industry_display_level %in% c(2L, 4L, 6L) | in_diff),
      industry_code %in% ahe_latest_codes
    ) |>
    dplyr::arrange(industry_display_level, s2, desc(value)) |>
    dplyr::select(
      code = industry_code,
      name = industry_name,
      lvl = industry_display_level,
      in_diff,
      s2,
      s2_name,
      broad
    )

  if (file.exists(ai_csv)) {
    ai_tbl <- readr::read_csv(
      ai_csv,
      col_types = readr::cols(.default = readr::col_guess(), code = readr::col_character()),
      show_col_types = FALSE
    ) |>
      dplyr::select(code, ai_exp, ai_high25, ai_match = match_level)
    items <- items |> dplyr::left_join(ai_tbl, by = "code")
  } else {
    warning("AEI exposure CSV not found at ", ai_csv, "; writing NAs for ai_exp.")
    items <- items |> dplyr::mutate(ai_exp = NA_real_, ai_high25 = NA_real_, ai_match = NA_character_)
  }

  dates_seq   <- seq(start_date, latest_detail, by = "month")
  date_labels <- format(dates_seq, "%Y-%m")
  keep_codes  <- unique(c("05000000", items$code))

  to_vec_map <- function(df, digits = 1) {
    sub <- df |>
      dplyr::filter(industry_code %in% keep_codes, date >= start_date, date <= latest_detail) |>
      dplyr::mutate(d = format(date, "%Y-%m"), v = round(value, digits)) |>
      dplyr::select(industry_code, d, v)
    sp <- split(sub, sub$industry_code)
    lapply(sp, function(x) {
      idx <- match(date_labels, x$d)
      unname(x$v[idx])
    })
  }

  payload <- list(
    meta = list(
      generated_at = format(Sys.time(), "%Y-%m-%d %H:%M %Z"),
      headline_date = format(latest_headline, "%Y-%m"),
      headline_label = format(latest_headline, "%B %Y"),
      detail_date = format(latest_detail, "%Y-%m"),
      detail_label = format(latest_detail, "%B %Y"),
      detail_short = format(latest_detail, "%b %Y")
    ),
    dates = date_labels,
    sectors = list(
      list(code = "all", name = "All private"),
      list(code = "10", name = "Mining & logging"),
      list(code = "20", name = "Construction"),
      list(code = "30", name = "Manufacturing"),
      list(code = "40", name = "Trade, trans. & utilities"),
      list(code = "50", name = "Information"),
      list(code = "55", name = "Financial activities"),
      list(code = "60", name = "Prof. & business services"),
      list(code = "65", name = "Education & health"),
      list(code = "70", name = "Leisure & hospitality"),
      list(code = "80", name = "Other services")
    ),
    items = items,
    ts = list(
      emp = to_vec_map(emp_sa, digits = 1),
      ahe = to_vec_map(ahe_sa, digits = 2),
      pn  = to_vec_map(ahe_pn_sa, digits = 2)
    )
  )

  dir.create(dirname(json_out), recursive = TRUE, showWarnings = FALSE)
  jsonlite::write_json(payload, json_out, auto_unbox = TRUE, na = "null", pretty = FALSE)
  message(
    "Built ", json_out, ": ", nrow(items), " industries x ", length(date_labels),
    " months (", round(file.size(json_out) / 1024, 1), " KB)"
  )
  invisible(payload)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  refresh <- "--refresh" %in% args
  rds_idx <- which(args == "--ces-rds")
  rds_path <- if (length(rds_idx) > 0 && length(args) >= rds_idx[1] + 1) {
    args[rds_idx[1] + 1]
  } else {
    "data/ces_2018_latest.rds"
  }
  build_ces_explorer_data(rds_path = rds_path, refresh = refresh)
}
