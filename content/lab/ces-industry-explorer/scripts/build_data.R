#!/usr/bin/env Rscript
# content/lab/ces-industry-explorer/scripts/build_data.R
# Self-contained monthly data builder for the Working Questions CES Industry Explorer Lab.
#
# Usage (from any working directory):
#   Rscript content/lab/ces-industry-explorer/scripts/build_data.R --ces-rds path/to/ces.rds
#   Rscript content/lab/ces-industry-explorer/scripts/build_data.R --refresh
#
# When --refresh is passed, pulls fresh BLS CES flat files via tidyusmacro::getBLSFiles("ces")
# using Sys.getenv("BLS_CONTACT_EMAIL"). Otherwise reads --ces-rds. Joins the frozen
# multi-metric AI exposure CSV in <lab-dir>/data/ces_ai_exposure.csv and writes
# <lab-dir>/data/ces_explorer.json.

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

source(file.path(get_script_dir(), "universe.R"))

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

  uni <- select_ces_explorer_universe(ces)
  items <- uni$items
  latest_detail <- uni$latest_detail

  if (file.exists(ai_csv)) {
    ai_tbl <- readr::read_csv(
      ai_csv,
      col_types = readr::cols(.default = readr::col_guess(), code = readr::col_character(), own_code = readr::col_character()),
      show_col_types = FALSE
    ) |>
      dplyr::select(
        code,
        ai_exp, s_pca, s_aei, s_eloundou, s_msft, s_felten_lm,
        t_grow, t_reorg, t_auto, t_less, t_cov,
        pca_cov, aei_cov, pca_fallback_share,
        ai_own = own_code,
        ai_match = match_level
      )
    items <- items |> dplyr::left_join(ai_tbl, by = "code")
    n_miss_pca <- sum(is.na(items$s_pca))
    if (n_miss_pca > 0L) {
      miss_codes <- paste(items$code[is.na(items$s_pca)], collapse = ", ")
      stop(sprintf("%d plotted CES industries lack AI exposure in %s (re-run build_ai_exposure.R): %s", n_miss_pca, ai_csv, miss_codes))
    }
  } else {
    warning("AI exposure CSV not found at ", ai_csv, "; writing NAs for exposure fields.")
    items <- items |> dplyr::mutate(
      ai_exp = NA_real_, s_pca = NA_real_, s_aei = NA_real_, s_eloundou = NA_real_,
      s_msft = NA_real_, s_felten_lm = NA_real_,
      t_grow = NA_real_, t_reorg = NA_real_, t_auto = NA_real_, t_less = NA_real_, t_cov = NA_real_,
      pca_cov = NA_real_, aei_cov = NA_real_, pca_fallback_share = NA_real_,
      ai_own = NA_character_, ai_match = NA_character_
    )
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
    "Built ", json_out, ": ", nrow(items), " industries (",
    sum(items$lvl == 2L), " supersectors, ", sum(items$in_3d), " 3-digit, ",
    sum(items$in_diff), " 4-digit/diffusion, ", sum(items$in_leaf), " most-detailed leaves) x ",
    length(date_labels), " months (", round(file.size(json_out) / 1024, 1), " KB)"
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
