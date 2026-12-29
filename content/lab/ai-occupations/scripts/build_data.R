#!/usr/bin/env Rscript
# content/lab/ai-occupations/scripts/build_data.R
# Builds the CPS Occupation Employment x AI Exposure & Transition Tiers dataset
# for the Working Questions "Can We See the Effects of AI?" embedded Lab piece.
#
# Usage:
#   Rscript content/lab/ai-occupations/scripts/build_data.R --ipums-run-id RUN_ID
#   Rscript content/lab/ai-occupations/scripts/build_data.R --cps-xml /path/to/cps_ddi.xml [--max-ym YYYY-MM]
#
# Methodology:
# - Universe: Civilian population ages 16+ in IPUMS CPS Basic Monthly (Feb 2016 - latest;
#   military 55-xxxx excluded). January 2020 onward uses native 2018 Census OCC codes.
# - Before 2020 the CPS used 2010 Census codes. These are bridged with the Census "Occ Code Changes" list. A code
#   split across several 2018 codes is allocated by where its workers actually went: people interviewed in both
#   December 2019 and January 2020 with the same employer carry both codes. Splits with under 30 such people
#   fall back to the targets' 2020-21 employment. Shares are held fixed over 2016-2019.
#   A unit's pre-2020 history is kept only when the uncertainty in its splits (90% margin; for fallback splits,
#   the smaller allocated piece) is at most 5% of its 2019 employment and its level shows no abnormal step
#   at January 2020 (|z| <= 2.5 against the same winter step in 2017-2019); otherwise windows touching
#   pre-2020 months are null.
# - Employment: EMPSTAT %in% c(10, 12), weighted by WTFINL (thousands).
# - Unemployment: EMPSTAT %in% c(20, 21, 22), weighted by WTFINL (thousands).
# - Smoothing: Trailing 12-calendar-month average over observed months (so windows
#   spanning the missing October 2025 CPS survey divide by 11 instead of 12).
# - Worker profile (latest 12 months, employed, WTFINL): percent female, percent with a bachelor's degree or more.
# - Wage growth: median hourly wage (hourly rate, else weekly earnings / usual hours; imputed values dropped; EARNWT; averaged over the
#   48th-52nd percentiles, as in collections/ipums), latest 12 months vs prior 12. Null unless both windows
#   have at least 1,000 wage earners. 90% margin from a seeded person-level bootstrap.
# - AI exposure (5 measures mapped onto 2018 Census OCCs):
#   1. Consensus (4-measure PCA): 1st principal component of Eloundou mean beta,
#      Felten LM-AIOE, Microsoft Copilot Applicability, and Anthropic AEI Observed
#      (0-100 scale; missing components imputed via available-component projection
#      when >= 2 measures are present).
#   2. Anthropic Observed (AEI): Anthropic Economic Index observed_exposure (0-100%).
#   3. Eloundou et al. (GPT beta): mean of human_rating_beta and dv_rating_beta (0-100%).
#   4. Microsoft Copilot: ai_applicability_score (0-100%).
#   5. Felten et al. (LM AIOE): 2010 SOC Language Modeling AIOE bridged to 2018 Census
#      OCCs via the Census "Occ Code Changes" list (standardized score).
# - OpenAI AI Jobs Transition Framework: 4 archetypes (auto, reorg, grow, less)
#   collapsed from O*NET-SOC to 6-digit 2018 SOC by 2024 employment and matched
#   to 2018 Census OCCs (with OEWS modal weighting for wildcard/grouped codes).

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(readxl)
  library(stringr)
  library(jsonlite)
  library(ipumsr)
  library(fixest)
})

get_script_dir <- function() {
  cmd_args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", cmd_args, value = TRUE)
  if (length(file_arg) > 0) {
    return(dirname(normalizePath(sub("^--file=", "", file_arg[1]))))
  }
  normalizePath("content/lab/ai-occupations/scripts", mustWork = FALSE)
}

resolve_extract_b_xml <- function(ipums_run_id = NULL) {
  root <- normalizePath(file.path(get_script_dir(), "../../../.."), mustWork = TRUE)
  if (is.null(ipums_run_id) || !nzchar(ipums_run_id)) {
    latest_txt <- file.path(root, "collections/ipums/work/latest.txt")
    if (!file.exists(latest_txt)) stop("No --cps-xml or --ipums-run-id supplied and collections/ipums/work/latest.txt not found.")
    txt <- paste(readLines(latest_txt, warn = FALSE), collapse = "\n")
    m <- regmatches(txt, regexpr("run=run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}", txt))
    if (length(m) != 1L || !nzchar(m)) stop("Could not parse run=... from collections/ipums/work/latest.txt")
    ipums_run_id <- sub("^run=", "", m)
  }
  rdir <- file.path(root, "collections/ipums/data/runs", ipums_run_id)
  mp <- file.path(rdir, "manifest.json")
  if (!file.exists(mp)) stop("IPUMS run manifest not found: ", mp)
  man <- jsonlite::read_json(mp)
  rel <- man$raw$extract_b_ddi
  if (is.null(rel) || !nzchar(rel)) stop("IPUMS run manifest lacks raw.extract_b_ddi: ", mp)
  ddi_path <- file.path(rdir, rel)
  if (!file.exists(ddi_path)) stop("Extract B DDI not found: ", ddi_path)
  ddi_path
}

# 2010 -> 2018 Census occupation codes from the "Occ Code Changes" list. Codes the list omits kept their number.
load_occ_bridge <- function(xwalk_xl) {
  is_code <- function(v) grepl("^[0-9]{4}$", v)
  chg <- suppressMessages(readxl::read_excel(xwalk_xl, sheet = "Occ Code Changes", col_types = "text", col_names = FALSE))
  names(chg)[c(1, 3)] <- c("a", "b")
  # A blank cell repeats the one above it: blank 2010 = another target of a split, blank 2018 = another source of a merge.
  chg <- chg |>
    dplyr::transmute(a = trimws(a), b = trimws(b)) |>
    dplyr::filter(is_code(a) | is_code(b)) |>
    tidyr::fill(a, b) |>
    dplyr::distinct()
  xw <- readxl::read_excel(xwalk_xl, sheet = "2010 to 2018 Crosswalk ", skip = 3, col_types = "text")
  codes10 <- unique(trimws(xw[[2]])); codes10 <- codes10[is_code(codes10)]
  codes18 <- unique(trimws(xw[[5]])); codes18 <- codes18[is_code(codes18)]
  same <- setdiff(intersect(codes10, codes18), chg$a)
  out <- dplyr::bind_rows(chg, tibble::tibble(a = same, b = same))
  missing <- c(setdiff(codes10, out$a), setdiff(out$b, codes18))
  if (length(missing)) stop("Occupation bridge is incomplete: ", paste(missing, collapse = ", "))
  dplyr::transmute(out, occ2010 = as.integer(a), occ2018 = as.integer(b))
}

build_ai_occupations_data <- function(
  cps_xml = NULL,
  ipums_run_id = NULL,
  max_ym = NULL,
  out_json = NULL,
  oews_xlsx = "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/external/oesm25in4/natsector_M2025_dl.xlsx",
  lab_dir = normalizePath(file.path(get_script_dir(), ".."), mustWork = FALSE),
  min_minor_emp_k = 150,
  min_detail_emp_k = 150,
  min_wage_n = 1000L,
  max_split_share = 0.05,
  max_seam_z = 2.5
) {
  if (is.null(cps_xml) || !nzchar(cps_xml)) cps_xml <- resolve_extract_b_xml(ipums_run_id)
  ref_dir     <- file.path(lab_dir, "scripts", "ref")
  xwalk_xl    <- file.path(ref_dir, "census_2018_occ_soc.xlsx")
  aei_csv     <- file.path(ref_dir, "aei_job_exposure.csv")
  eloundou_csv <- file.path(ref_dir, "eloundou_occ_level.csv")
  msft_csv    <- file.path(ref_dir, "msft_applicability.csv")
  felten_xlsx <- file.path(ref_dir, "felten_lm_aioe.xlsx")
  openai_csv  <- file.path(ref_dir, "openai_transition_archetypes.csv")
  soc_csv     <- file.path(ref_dir, "soc_titles_weights.csv")
  json_out    <- if (!is.null(out_json) && nzchar(out_json)) out_json else file.path(lab_dir, "data", "ai_occupations.json")

  # 1. Load or refresh frozen SOC titles & OEWS national employment weights
  if (!file.exists(soc_csv)) {
    if (!file.exists(oews_xlsx)) stop("Missing both ", soc_csv, " and ", oews_xlsx)
    message("Extracting SOC titles and national weights from May 2025 OEWS...")
    oews_raw <- readxl::read_excel(oews_xlsx, col_types = "text") |>
      dplyr::filter(O_GROUP %in% c("major", "minor", "detailed")) |>
      dplyr::mutate(tot_emp = suppressWarnings(as.numeric(TOT_EMP))) |>
      dplyr::group_by(O_GROUP, OCC_CODE, OCC_TITLE) |>
      dplyr::summarise(oews_emp = sum(tot_emp, na.rm = TRUE), .groups = "drop") |>
      dplyr::rename(o_group = O_GROUP, soc_code = OCC_CODE, soc_title = OCC_TITLE)
    readr::write_csv(oews_raw, soc_csv)
  }
  soc_ref <- readr::read_csv(soc_csv, show_col_types = FALSE)

  major_titles <- soc_ref |>
    dplyr::filter(o_group == "major") |>
    dplyr::transmute(major_code = substr(soc_code, 1, 2), major_name = sub(" Occupations$", "", soc_title))

  minor_ref <- soc_ref |>
    dplyr::filter(o_group == "minor") |>
    dplyr::transmute(
      minor_code = soc_code,
      minor_prefix = sub("0+$", "", soc_code),
      minor_name = soc_title
    ) |>
    # Sort longest prefix first so 15-12 matches before 15-1
    dplyr::arrange(desc(nchar(minor_prefix)))

  det_weights <- soc_ref |>
    dplyr::filter(o_group == "detailed") |>
    dplyr::select(soc_code, oews_emp)

  # 2. Load Census 2018 OCC -> 2018 SOC crosswalk (565 civilian codes)
  cw <- readxl::read_excel(xwalk_xl, sheet = "Summary of 2018 Changes", skip = 2, col_types = "text")
  names(cw)[1:3] <- c("soc_code", "occ_code", "occ_title")
  cw <- cw |>
    dplyr::filter(grepl("^[0-9]{4}$", occ_code)) |>
    dplyr::mutate(
      occ_code = sprintf("%04d", as.integer(occ_code)),
      occ_int = as.integer(occ_code),
      soc_clean = trimws(soc_code),
      major_code = substr(soc_clean, 1, 2)
    ) |>
    dplyr::filter(grepl("^[0-9]{2}$", major_code), major_code != "55") |>
    dplyr::distinct(occ_int, .keep_all = TRUE)

  match_minor <- function(s) {
    for (k in seq_len(nrow(minor_ref))) {
      if (startsWith(s, minor_ref$minor_prefix[k])) return(minor_ref$minor_code[k])
    }
    paste0(substr(s, 1, 4), "000")
  }
  cw$minor_code <- vapply(cw$soc_clean, match_minor, character(1))

  # Exact 6-digit SOC match, or OEWS-weighted wildcard/0-suffix expansion ONLY for grouped Census codes
  # (Explicitly avoids indiscriminate prefix6 fallback that falsely merges unrelated 6-digit codes like 13-1082 -> 13-1081.)
  match_soc2018 <- function(df_soc, val_col, scale_mult = 1, digits = 2L) {
    d <- df_soc |>
      dplyr::transmute(soc_code = trimws(as.character(soc_code)), val = as.numeric(.data[[val_col]])) |>
      dplyr::filter(!is.na(val)) |>
      dplyr::left_join(det_weights, by = "soc_code") |>
      dplyr::mutate(oews_emp = dplyr::coalesce(oews_emp, 1))
    exact_map <- stats::setNames(d$val, d$soc_code)

    vapply(cw$soc_clean, function(s) {
      ex <- exact_map[s]
      if (!is.na(ex)) return(round(scale_mult * unname(ex), digits))
      if (grepl("X", s) || endsWith(s, "0")) {
        pat <- gsub("X", "[0-9]", s)
        if (endsWith(pat, "0")) pat <- sub("0+$", "[0-9]+", pat)
        idx <- which(grepl(paste0("^", pat, "$"), d$soc_code))
        if (length(idx) > 0 && sum(d$oews_emp[idx]) > 0) {
          wval <- sum(d$val[idx] * d$oews_emp[idx]) / sum(d$oews_emp[idx])
          return(round(scale_mult * wval, digits))
        }
      }
      NA_real_
    }, numeric(1))
  }

  # 3. Load and map 2018-SOC continuous exposure datasets
  aei_df <- readr::read_csv(aei_csv, show_col_types = FALSE) |>
    dplyr::transmute(soc_code = as.character(occ_code), val = as.numeric(observed_exposure))

  el_df <- readr::read_csv(eloundou_csv, show_col_types = FALSE) |>
    dplyr::mutate(soc_code = substr(`O*NET-SOC Code`, 1, 7)) |>
    dplyr::group_by(soc_code) |>
    dplyr::summarise(val = mean((dv_rating_beta + human_rating_beta) / 2, na.rm = TRUE), .groups = "drop")

  msft_df <- readr::read_csv(msft_csv, show_col_types = FALSE) |>
    dplyr::transmute(soc_code = trimws(`SOC Code`), val = as.numeric(ai_applicability_score))

  cw$s_aei      <- match_soc2018(aei_df,  "val", scale_mult = 100, digits = 2L)
  cw$s_eloundou <- match_soc2018(el_df,   "val", scale_mult = 100, digits = 2L)
  cw$s_msft     <- match_soc2018(msft_df, "val", scale_mult = 100, digits = 2L)

  # 4. Load 2010-SOC Felten LM AIOE and bridge via the Census occupation code change list.
  # The crosswalk sheet itself is only used for each 2010 code's SOC: it lists merged codes below their new
  # code, so filling 2010 codes down the sheet would pair a merged occupation with the wrong neighbor.
  soc10 <- readxl::read_excel(xwalk_xl, sheet = "2010 to 2018 Crosswalk ", skip = 3, col_types = "text")
  names(soc10)[1:2] <- c("soc2010", "occ2010")
  soc10 <- soc10 |>
    dplyr::transmute(soc2010 = trimws(soc2010), occ2010 = trimws(occ2010)) |>
    dplyr::filter(grepl("^[0-9]{4}$", occ2010)) |>
    dplyr::mutate(occ2010 = as.integer(occ2010)) |>
    dplyr::distinct()

  flm_raw <- readxl::read_excel(felten_xlsx, sheet = "LM AIOE") |>
    dplyr::transmute(soc2010_d = trimws(`SOC Code`), lm_aioe = as.numeric(`Language Modeling AIOE`)) |>
    dplyr::filter(!is.na(lm_aioe))
  flm_exact <- stats::setNames(flm_raw$lm_aioe, flm_raw$soc2010_d)

  match_flm_2010 <- function(s) {
    if (is.na(s)) return(NA_real_)
    ex <- flm_exact[s]
    if (!is.na(ex)) return(unname(ex))
    if (grepl("X", s) || endsWith(s, "0")) {
      pat <- gsub("X", "[0-9]", s)
      if (endsWith(pat, "0")) pat <- sub("0+$", "[0-9]+", pat)
      idx <- which(grepl(paste0("^", pat, "$"), flm_raw$soc2010_d))
      if (length(idx) > 0) return(mean(flm_raw$lm_aioe[idx]))
    }
    NA_real_
  }

  xw_flm <- load_occ_bridge(xwalk_xl) |>
    dplyr::inner_join(soc10, by = "occ2010") |>
    dplyr::mutate(occ2018 = sprintf("%04d", occ2018)) |>
    dplyr::distinct(occ2018, soc2010) |>
    dplyr::mutate(lm_val = vapply(soc2010, match_flm_2010, numeric(1))) |>
    dplyr::group_by(occ2018) |>
    dplyr::summarise(
      s_felten_lm = if (any(!is.na(lm_val))) round(mean(lm_val, na.rm = TRUE), 2) else NA_real_,
      .groups = "drop"
    )
  cw <- cw |> dplyr::left_join(xw_flm, by = c("occ_code" = "occ2018"))

  # 5. Consensus 4-Measure PCA (Eloundou + Felten LM + Microsoft + AEI) on 2018 Census OCCs
  pca_cols <- c("s_eloundou", "s_felten_lm", "s_msft", "s_aei")
  pca_ok <- stats::complete.cases(cw[, pca_cols])
  pca_fit <- stats::prcomp(cw[pca_ok, pca_cols], center = TRUE, scale. = TRUE)
  rot <- pca_fit$rotation[, 1]
  if (rot["s_eloundou"] < 0) rot <- -rot
  pca_var_exp <- round(100 * summary(pca_fit)$importance[2, 1], 1)

  # Project all OCCs with >= 2 non-missing measures onto PC1 using complete-case centers/scales
  z_mat <- scale(as.matrix(cw[, pca_cols]), center = pca_fit$center, scale = pca_fit$scale)
  pc1_raw <- rep(NA_real_, nrow(cw))
  for (i in seq_len(nrow(cw))) {
    avail <- !is.na(z_mat[i, ])
    if (sum(avail) >= 2L) {
      w_av <- rot[avail]
      pc1_raw[i] <- sum(w_av * z_mat[i, avail]) / sum(w_av^2)
    }
  }
  pc1_min <- min(pc1_raw, na.rm = TRUE)
  pc1_max <- max(pc1_raw, na.rm = TRUE)
  cw$s_pca <- ifelse(!is.na(pc1_raw), round(100 * (pc1_raw - pc1_min) / (pc1_max - pc1_min), 1), NA_real_)
  cw$ai_exp <- cw$s_pca

  # 6. Map OpenAI 4-Archetype AI Jobs Transition Framework (O*NET-SOC -> 6-digit SOC -> Census 2018 OCC)
  tier_map <- c(
    "Jobs at higher automation risk"  = "auto",
    "Jobs that will reorganize"       = "reorg",
    "Jobs that grow with AI"          = "grow",
    "Jobs with less immediate change" = "less"
  )
  oa_raw <- readr::read_csv(openai_csv, show_col_types = FALSE) |>
    dplyr::mutate(
      soc_code = substr(trimws(occupation_code), 1, 7),
      emp_2024 = suppressWarnings(as.numeric(gsub(",", "", estimated_2024_employment))),
      tier_key = unname(tier_map[trimws(archetype)])
    ) |>
    dplyr::filter(!is.na(tier_key), nzchar(soc_code))

  oa_soc <- oa_raw |>
    dplyr::group_by(soc_code, tier_key) |>
    dplyr::summarise(emp_a = sum(dplyr::coalesce(emp_2024, 1)), n_a = dplyr::n(), .groups = "drop") |>
    dplyr::arrange(soc_code, desc(emp_a), desc(n_a)) |>
    dplyr::group_by(soc_code) |>
    dplyr::slice(1L) |>
    dplyr::ungroup() |>
    dplyr::left_join(det_weights, by = "soc_code") |>
    dplyr::mutate(oews_emp = dplyr::coalesce(oews_emp, 1))

  oa_exact <- stats::setNames(oa_soc$tier_key, oa_soc$soc_code)
  match_oa_occ <- function(s) {
    ex <- oa_exact[s]
    if (!is.na(ex)) return(list(tier = unname(ex), share = 100.0))
    if (grepl("X", s) || endsWith(s, "0")) {
      pat <- gsub("X", "[0-9]", s)
      if (endsWith(pat, "0")) pat <- sub("0+$", "[0-9]+", pat)
      m <- oa_soc |> dplyr::filter(grepl(paste0("^", pat, "$"), soc_code))
      if (nrow(m) > 0 && sum(m$oews_emp) > 0) {
        agg <- m |> dplyr::group_by(tier_key) |> dplyr::summarise(w = sum(oews_emp), .groups = "drop") |> dplyr::arrange(desc(w))
        return(list(tier = agg$tier_key[1], share = round(100 * agg$w[1] / sum(agg$w), 1)))
      }
    }
    list(tier = NA_character_, share = NA_real_)
  }
  oa_res <- lapply(cw$soc_clean, match_oa_occ)
  cw$openai_tier <- vapply(oa_res, `[[`, character(1), "tier")
  cw$tier_share  <- vapply(oa_res, `[[`, numeric(1),   "share")

  cw <- cw |>
    dplyr::left_join(major_titles, by = "major_code") |>
    dplyr::left_join(minor_ref |> dplyr::select(minor_code, minor_name), by = "minor_code")

  # 7. Read IPUMS CPS microdata in chunks (Feb 2016 onward, civilian ages 16+)
  if (!file.exists(cps_xml)) stop("IPUMS CPS DDI not found at: ", cps_xml)
  message("Reading IPUMS CPS microdata (chunked) from ", cps_xml, " ...")
  ddi <- ipumsr::read_ipums_ddi(cps_xml)
  chunk_acc <- list()
  wage_acc <- list()
  link_acc <- list()
  chunk_i <- 0L
  cb_occ <- function(x, pos) {
    chunk_i <<- chunk_i + 1L
    sub <- x |>
      dplyr::transmute(
        YEAR = as.integer(YEAR),
        MONTH = as.integer(MONTH),
        AGE = as.integer(AGE),
        EMPSTAT = as.integer(EMPSTAT),
        OCC = as.integer(OCC),
        WTFINL = as.numeric(WTFINL),
        SEX = as.integer(SEX),
        EDUC = as.integer(EDUC),
        EARNWT = as.numeric(EARNWT),
        EARNWEEK2 = as.numeric(EARNWEEK2),
        HOURWAGE2 = as.numeric(HOURWAGE2),
        CPSIDP = as.numeric(CPSIDP),
        EMPSAME = as.integer(EMPSAME),
        UHRSWORKORG = as.numeric(UHRSWORKORG),
        UHRSWORKT = as.numeric(UHRSWORKT),
        imputed = (!is.na(QEARNWEE) & QEARNWEE > 0) | (!is.na(QHOURWAG) & QHOURWAG > 0)
      ) |>
      dplyr::filter(YEAR >= 2016L, AGE >= 16L, EMPSTAT %in% c(10L, 12L, 20L, 21L, 22L), !is.na(WTFINL))
    if (!nrow(sub)) return(invisible(NULL))
    sub <- sub |>
      dplyr::mutate(
        ym = sprintf("%04d-%02d", YEAR, MONTH),
        is_emp = EMPSTAT %in% c(10L, 12L),
        is_unemp = EMPSTAT %in% c(20L, 21L, 22L)
      ) |>
      # The first published window ends January 2017, so history starts eleven months earlier.
      dplyr::filter(ym >= "2016-02")
    if (!is.null(max_ym) && nzchar(max_ym)) sub <- dplyr::filter(sub, ym <= max_ym)
    if (!nrow(sub)) return(invisible(NULL))
    chunk_acc[[chunk_i]] <<- sub |>
      dplyr::group_by(ym, OCC) |>
      dplyr::summarise(
        emp_k = sum(WTFINL[is_emp]) / 1000,
        unemp_k = sum(WTFINL[is_unemp]) / 1000,
        n_emp = sum(is_emp),
        female_k = sum(WTFINL[is_emp & SEX == 2L]) / 1000,
        ba_k = sum(WTFINL[is_emp & EDUC >= 111L & EDUC <= 125L]) / 1000,
        .groups = "drop"
      )
    link_acc[[chunk_i]] <<- sub |>
      dplyr::filter(ym %in% c("2019-12", "2020-01"), is_emp, CPSIDP > 0) |>
      dplyr::select(ym, CPSIDP, OCC, WTFINL, EMPSAME)
    # Same wage definition as collections/ipums: imputed earnings dropped, because the Census imputation
    # does not match on detailed occupation and would pull every occupation toward the average.
    wage_acc[[chunk_i]] <<- sub |>
      dplyr::filter(YEAR >= 2020L, is_emp, !is.na(EARNWT), EARNWT > 0, !imputed) |>
      dplyr::mutate(
        hourly = ifelse(HOURWAGE2 > 0 & HOURWAGE2 < 999, HOURWAGE2, NA_real_),
        weekly = ifelse(EARNWEEK2 > 0 & EARNWEEK2 < 999999, EARNWEEK2, NA_real_),
        hours = dplyr::coalesce(
          ifelse(UHRSWORKORG > 0 & UHRSWORKORG < 997, UHRSWORKORG, NA_real_),
          ifelse(UHRSWORKT >= 1 & UHRSWORKT < 997, UHRSWORKT, NA_real_)
        ),
        wage = dplyr::coalesce(hourly, weekly / hours)
      ) |>
      dplyr::filter(!is.na(wage), wage >= 2, wage < 500) |>
      dplyr::select(ym, OCC, wage, EARNWT)
    invisible(NULL)
  }
  ipumsr::read_ipums_micro_chunked(
    ddi,
    callback = ipumsr::IpumsSideEffectCallback$new(cb_occ),
    vars = c("YEAR", "MONTH", "AGE", "EMPSTAT", "OCC", "WTFINL", "SEX", "EDUC",
             "EARNWT", "EARNWEEK2", "HOURWAGE2", "UHRSWORKORG", "UHRSWORKT", "QEARNWEE", "QHOURWAG",
             "CPSIDP", "EMPSAME"),
    chunk_size = 500000L,
    verbose = FALSE
  )
  sum_cols <- c("emp_k", "unemp_k", "n_emp", "female_k", "ba_k")
  cps_monthly <- dplyr::bind_rows(chunk_acc) |>
    dplyr::group_by(ym, OCC) |>
    dplyr::summarise(dplyr::across(dplyr::all_of(sum_cols), sum), .groups = "drop")
  wage_micro <- dplyr::bind_rows(wage_acc)
  links <- dplyr::bind_rows(link_acc)
  rm(chunk_acc, wage_acc, link_acc); invisible(gc())

  # Bridge pre-2020 months from 2010 to 2018 Census codes; see the header for how splits are allocated
  observed <- dplyr::inner_join(
    links |> dplyr::filter(ym == "2019-12") |> dplyr::select(CPSIDP, occ2010 = OCC, w = WTFINL),
    links |> dplyr::filter(ym == "2020-01", EMPSAME == 2L) |> dplyr::select(CPSIDP, occ2018 = OCC),
    by = "CPSIDP"
  ) |>
    dplyr::group_by(occ2010, occ2018) |>
    dplyr::summarise(link_n = dplyr::n(), link_w = sum(w), .groups = "drop")
  targets <- cps_monthly |>
    dplyr::filter(ym >= "2020-01", ym <= "2021-12") |>
    dplyr::group_by(occ2018 = OCC) |>
    dplyr::summarise(target_k = sum(emp_k), .groups = "drop")
  bridge <- load_occ_bridge(xwalk_xl) |>
    dplyr::left_join(observed, by = c("occ2010", "occ2018")) |>
    dplyr::left_join(targets, by = "occ2018") |>
    dplyr::mutate(dplyr::across(c(link_n, link_w, target_k), \(v) dplyr::coalesce(as.numeric(v), 0))) |>
    dplyr::group_by(occ2010) |>
    dplyr::mutate(
      links = sum(link_n),
      basis = if (sum(link_n) >= 30) link_w else target_k,
      share = if (sum(basis) > 0) basis / sum(basis) else 1 / dplyr::n()
    ) |>
    dplyr::ungroup()
  pre <- cps_monthly |> dplyr::filter(ym < "2020-01", OCC > 0L, OCC < 9800L)
  unmapped <- setdiff(pre$OCC, bridge$occ2010)
  if (length(unmapped)) stop("2010 Census codes missing from the bridge: ", paste(unmapped, collapse = ", "))
  pre_bridged <- pre |>
    dplyr::inner_join(bridge |> dplyr::select(occ2010, occ2018, share, links),
                      by = c("OCC" = "occ2010"), relationship = "many-to-many") |>
    dplyr::mutate(dplyr::across(dplyr::all_of(sum_cols), \(v) v * share))
  cps_monthly <- dplyr::bind_rows(
    pre_bridged |>
      dplyr::group_by(ym, OCC = occ2018) |>
      dplyr::summarise(dplyr::across(dplyr::all_of(sum_cols), sum), .groups = "drop"),
    cps_monthly |> dplyr::filter(ym >= "2020-01")
  ) |>
    dplyr::mutate(n_emp = as.integer(round(n_emp)))

  # Uncertainty from split codes as a share of each unit's 2019 employment
  split_share <- function(unit_col) {
    pre_bridged |>
      dplyr::filter(ym >= "2019-01") |>
      dplyr::inner_join(cw |> dplyr::transmute(occ_int, unit = .data[[unit_col]]), by = c("occ2018" = "occ_int")) |>
      dplyr::group_by(OCC, links, unit) |>
      dplyr::summarise(inside = sum(emp_k), .groups = "drop_last") |>
      dplyr::mutate(
        total = sum(inside),
        # Agresti-Coull center, so an observed share of 0 or 1 still carries sampling error
        p_adj = (inside / total * links + 2) / (links + 4),
        uncertain = dplyr::case_when(
          dplyr::n() == 1L ~ 0,
          links >= 30 ~ 1.645 * sqrt(p_adj * (1 - p_adj) / (links + 4)) * total,
          TRUE ~ pmin(inside, total - inside)
        )
      ) |>
      dplyr::group_by(unit) |>
      dplyr::summarise(split = sqrt(sum(uncertain^2)) / sum(inside), .groups = "drop")
  }
  # The split shares cannot reveal a recoding break, so also test each unit's level step at the code change:
  # January-February against the prior November-December, net of the same step in the other years, scaled by
  # sample size and by the typical (MAD) noise across units.
  seam_z <- function(unit_col, year) {
    steps <- cps_monthly |>
      dplyr::filter(ym < "2020-03", substr(ym, 6, 7) %in% c("11", "12", "01", "02")) |>
      dplyr::inner_join(cw |> dplyr::transmute(occ_int, unit = .data[[unit_col]]), by = c("OCC" = "occ_int")) |>
      dplyr::mutate(
        winter = as.integer(substr(ym, 1, 4)) + (substr(ym, 6, 7) %in% c("11", "12")),
        side = ifelse(substr(ym, 6, 7) %in% c("11", "12"), "before", "after")
      ) |>
      dplyr::filter(winter >= 2017L) |>
      dplyr::group_by(unit, winter, side) |>
      dplyr::summarise(k = sum(emp_k), n = sum(n_emp), .groups = "drop") |>
      tidyr::pivot_wider(names_from = side, values_from = c(k, n)) |>
      dplyr::mutate(step = log(k_after / k_before), n = 1 / (1 / n_before + 1 / n_after))
    steps |>
      dplyr::group_by(unit) |>
      dplyr::summarise(
        excess = step[winter == year][1L] - mean(step[winter != year & winter < 2020L]),
        n = n[winter == year][1L],
        .groups = "drop"
      ) |>
      dplyr::filter(is.finite(excess), n > 0) |>
      dplyr::mutate(z = excess * sqrt(n) / stats::mad(excess * sqrt(n), center = 0))
  }
  keeps_history <- function(unit_col) {
    x <- split_share(unit_col)
    ok <- x$unit[!is.na(x$split) & x$split <= max_split_share]
    seam <- seam_z(unit_col, 2020L)
    setdiff(ok, seam$unit[abs(seam$z) > max_seam_z])
  }

  obs_months <- sort(unique(cps_monthly$ym))
  latest_ym <- max(obs_months)
  latest_date <- as.Date(paste0(latest_ym, "-01"))
  all_cal_dates <- seq(as.Date("2016-02-01"), latest_date, by = "month")
  all_cal_yms <- format(all_cal_dates, "%Y-%m")
  missing_yms <- setdiff(all_cal_yms, obs_months)

  # Rolling 12-calendar-month averages ending in each calendar month from 2017-01 through latest_ym
  roll_yms <- all_cal_yms[seq(12L, length(all_cal_yms))]

  # Drop windows that include any pre-2020 month for units the code change breaks
  blank_history <- function(roll, keep) {
    touches_pre2020 <- roll_yms < "2020-12"
    for (k in setdiff(names(roll$emp12), keep)) {
      roll$emp12[[k]][touches_pre2020] <- NA_real_
      roll$ur12[[k]][touches_pre2020] <- NA_real_
    }
    roll
  }

  compute_rolling <- function(df, id_col) {
    ids <- unique(df[[id_col]])
    grid <- tidyr::expand_grid(id = ids, ym = obs_months) |>
      dplyr::left_join(df |> dplyr::rename(id = !!id_col), by = c("id", "ym")) |>
      dplyr::mutate(
        emp_k = dplyr::coalesce(emp_k, 0),
        unemp_k = dplyr::coalesce(unemp_k, 0),
        n_emp = dplyr::coalesce(n_emp, 0L)
      )
    sp <- split(grid, grid$id)

    out_emp <- list()
    out_ur  <- list()
    latest_stats <- vector("list", length(sp))
    names(latest_stats) <- names(sp)

    for (k in names(sp)) {
      sub <- sp[[k]]
      e_vec <- numeric(length(roll_yms))
      u_vec <- numeric(length(roll_yms))
      n_latest <- 0L
      for (j in seq_along(roll_yms)) {
        end_pos <- j + 11L
        win_yms <- all_cal_yms[seq(end_pos - 11L, end_pos)]
        hit <- sub$ym %in% win_yms
        m_obs <- sum(hit)
        if (m_obs > 0) {
          em <- mean(sub$emp_k[hit])
          um <- mean(sub$unemp_k[hit])
          e_vec[j] <- round(em, 1)
          u_vec[j] <- if ((em + um) > 0) round(100 * um / (em + um), 2) else NA_real_
          if (j == length(roll_yms)) n_latest <- sum(sub$n_emp[hit])
        } else {
          e_vec[j] <- NA_real_
          u_vec[j] <- NA_real_
        }
      }
      out_emp[[k]] <- e_vec
      out_ur[[k]]  <- u_vec
      latest_stats[[k]] <- list(emp_latest = e_vec[length(e_vec)], ur_latest = u_vec[length(u_vec)], n_emp_12m = n_latest)
    }
    list(emp12 = out_emp, ur12 = out_ur, latest = latest_stats)
  }

  # Total civilian employed (all OCC > 0, civilian)
  tot_m <- cps_monthly |>
    dplyr::filter(OCC > 0L, OCC < 9800L) |>
    dplyr::group_by(ym) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop") |>
    dplyr::mutate(code = "0000")
  tot_roll <- compute_rolling(tot_m, "code")

  # Join CPS monthly to Census 2018 crosswalk
  cps_cw <- cps_monthly |>
    dplyr::inner_join(
      cw |> dplyr::select(occ_int, occ_code, occ_title, soc_clean, major_code, major_name, minor_code, minor_name),
      by = c("OCC" = "occ_int")
    )

  # Level 4: Detailed 2018 Census OCC
  det_m <- cps_cw |>
    dplyr::group_by(ym, occ_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  det_roll <- compute_rolling(det_m, "occ_code") |> blank_history(keeps_history("occ_code"))

  # Latest 12m employment for every detailed OCC (used to weight Minor & Major scores and modal OpenAI tier)
  det_emp_latest <- tibble::tibble(
    occ_code = names(det_roll$latest),
    emp_latest = vapply(det_roll$latest, \(x) x$emp_latest, numeric(1)),
    n_emp_12m  = vapply(det_roll$latest, \(x) x$n_emp_12m, integer(1))
  )

  cw_w <- cw |>
    dplyr::left_join(det_emp_latest, by = "occ_code") |>
    dplyr::mutate(emp_latest = dplyr::coalesce(emp_latest, 0))

  wtd_mean_na <- function(x, w, digits = 2L) {
    ok <- !is.na(x) & !is.na(w) & w > 0
    if (sum(w[ok]) > 0) round(sum(x[ok] * w[ok]) / sum(w[ok]), digits) else NA_real_
  }

  modal_tier <- function(tiers, w) {
    ok <- !is.na(tiers) & !is.na(w) & w > 0
    if (!any(ok)) return(list(tier = NA_character_, share = NA_real_))
    agg <- tapply(w[ok], tiers[ok], sum)
    top_i <- which.max(agg)
    list(tier = names(agg)[top_i], share = round(100 * unname(agg[top_i]) / sum(agg), 1))
  }

  agg_group_scores <- function(df, group_vars) {
    df |>
      dplyr::group_by(dplyr::across(dplyr::all_of(group_vars))) |>
      dplyr::reframe({
        mt <- modal_tier(openai_tier, emp_latest)
        p  <- wtd_mean_na(s_pca, emp_latest, 1L)
        tibble::tibble(
          s_pca       = p,
          s_aei       = wtd_mean_na(s_aei, emp_latest, 2L),
          s_eloundou  = wtd_mean_na(s_eloundou, emp_latest, 2L),
          s_msft      = wtd_mean_na(s_msft, emp_latest, 2L),
          s_felten_lm = wtd_mean_na(s_felten_lm, emp_latest, 2L),
          ai_exp      = p,
          openai_tier = mt$tier,
          tier_share  = mt$share
        )
      })
  }

  minor_scores <- agg_group_scores(cw_w, c("minor_code", "minor_name", "major_code", "major_name"))
  major_scores <- agg_group_scores(cw_w, c("major_code", "major_name"))

  # Level 3: Minor groups
  min_m <- cps_cw |>
    dplyr::group_by(ym, minor_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  min_roll <- compute_rolling(min_m, "minor_code") |> blank_history(keeps_history("minor_code"))

  # Level 2: Major groups
  maj_m <- cps_cw |>
    dplyr::group_by(ym, major_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  maj_roll <- compute_rolling(maj_m, "major_code") |> blank_history(keeps_history("major_code"))

  # Assemble items table across levels 2, 3, 4
  items_lvl2 <- major_scores |>
    dplyr::mutate(
      code = paste0("M2_", major_code),
      raw_key = major_code,
      name = major_name,
      lvl = 2L,
      soc = paste0(major_code, "-0000"),
      emp_latest = vapply(raw_key, \(k) if (!is.null(maj_roll$latest[[k]])) maj_roll$latest[[k]]$emp_latest else 0, numeric(1)),
      n_emp_12m  = vapply(raw_key, \(k) if (!is.null(maj_roll$latest[[k]])) maj_roll$latest[[k]]$n_emp_12m else 0L, integer(1))
    ) |>
    dplyr::filter(!is.na(s_pca), emp_latest > 0) |>
    dplyr::arrange(desc(emp_latest))

  items_lvl3 <- minor_scores |>
    dplyr::mutate(
      code = paste0("M3_", minor_code),
      raw_key = minor_code,
      name = minor_name,
      lvl = 3L,
      soc = minor_code,
      emp_latest = vapply(raw_key, \(k) if (!is.null(min_roll$latest[[k]])) min_roll$latest[[k]]$emp_latest else 0, numeric(1)),
      n_emp_12m  = vapply(raw_key, \(k) if (!is.null(min_roll$latest[[k]])) min_roll$latest[[k]]$n_emp_12m else 0L, integer(1))
    ) |>
    dplyr::filter(!is.na(s_pca), emp_latest >= min_minor_emp_k) |>
    dplyr::arrange(desc(emp_latest))

  items_lvl4 <- cw_w |>
    dplyr::mutate(
      code = paste0("D4_", occ_code),
      raw_key = occ_code,
      name = occ_title,
      lvl = 4L,
      soc = soc_clean
    ) |>
    dplyr::filter(!is.na(s_pca), emp_latest >= min_detail_emp_k) |>
    dplyr::arrange(desc(emp_latest))

  # Worker profile and wage growth for one level's units
  latest_yms <- tail(all_cal_yms, 12L)
  prior_yms  <- tail(head(all_cal_yms, -12L), 12L)
  smoothed_median <- function(x, w) {
    o <- order(x); x <- x[o]; cw_ <- cumsum(w[o]) / sum(w)
    mean(vapply(seq(.48, .52, by = .005), \(q) x[which(cw_ >= q)[1L]], numeric(1)))
  }
  wage_change <- function(cur, prv) {
    n <- min(nrow(cur), nrow(prv))
    if (n < min_wage_n) return(tibble::tibble(wage_g = NA_real_, wage_moe = NA_real_, n_wage = n))
    g <- function(a, b) 100 * (smoothed_median(a$wage, a$EARNWT) / smoothed_median(b$wage, b$EARNWT) - 1)
    boot <- replicate(200L, g(cur[sample.int(nrow(cur), replace = TRUE), ], prv[sample.int(nrow(prv), replace = TRUE), ]))
    tibble::tibble(wage_g = round(g(cur, prv), 1), wage_moe = round(1.645 * stats::sd(boot), 1), n_wage = n)
  }
  unit_profile <- function(unit_col) {
    units <- cw |> dplyr::transmute(occ_int, raw_key = .data[[unit_col]])
    prof <- cps_monthly |>
      dplyr::filter(ym %in% latest_yms) |>
      dplyr::inner_join(units, by = c("OCC" = "occ_int")) |>
      dplyr::group_by(raw_key) |>
      dplyr::summarise(
        pct_female = round(100 * sum(female_k) / sum(emp_k), 1),
        pct_ba = round(100 * sum(ba_k) / sum(emp_k), 1),
        .groups = "drop"
      )
    w <- wage_micro |> dplyr::inner_join(units, by = c("OCC" = "occ_int"))
    set.seed(20260101)
    wages <- lapply(sort(unique(w$raw_key)), function(k) {
      u <- w[w$raw_key == k, ]
      dplyr::bind_cols(raw_key = k, wage_change(u[u$ym %in% latest_yms, ], u[u$ym %in% prior_yms, ]))
    }) |> dplyr::bind_rows()
    dplyr::left_join(prof, wages, by = "raw_key")
  }
  items_lvl2 <- items_lvl2 |> dplyr::left_join(unit_profile("major_code"), by = "raw_key")
  items_lvl3 <- items_lvl3 |> dplyr::left_join(unit_profile("minor_code"), by = "raw_key")
  items_lvl4 <- items_lvl4 |> dplyr::left_join(unit_profile("occ_code"), by = "raw_key")

  keep_cols <- c("code", "name", "lvl", "soc", "major", "major_name", "minor_name",
                 "ai_exp", "s_pca", "s_aei", "s_eloundou", "s_msft", "s_felten_lm",
                 "openai_tier", "tier_share", "n_emp_12m",
                 "pct_female", "pct_ba", "wage_g", "wage_moe", "n_wage")

  items <- dplyr::bind_rows(
    items_lvl2 |> dplyr::mutate(minor_name = NA_character_, major = major_code) |> dplyr::select(dplyr::all_of(keep_cols)),
    items_lvl3 |> dplyr::mutate(minor_name = NA_character_, major = major_code) |> dplyr::select(dplyr::all_of(keep_cols)),
    items_lvl4 |> dplyr::mutate(major = major_code) |> dplyr::select(dplyr::all_of(keep_cols))
  )

  # Build time-series maps keyed by item$code plus "0000" (All employed)
  emp12_map <- list("0000" = tot_roll$emp12[["0000"]])
  ur12_map  <- list("0000" = tot_roll$ur12[["0000"]])

  for (i in seq_len(nrow(items_lvl2))) {
    emp12_map[[items_lvl2$code[i]]] <- maj_roll$emp12[[items_lvl2$raw_key[i]]]
    ur12_map[[items_lvl2$code[i]]]  <- maj_roll$ur12[[items_lvl2$raw_key[i]]]
  }
  for (i in seq_len(nrow(items_lvl3))) {
    emp12_map[[items_lvl3$code[i]]] <- min_roll$emp12[[items_lvl3$raw_key[i]]]
    ur12_map[[items_lvl3$code[i]]]  <- min_roll$ur12[[items_lvl3$raw_key[i]]]
  }
  for (i in seq_len(nrow(items_lvl4))) {
    emp12_map[[items_lvl4$code[i]]] <- det_roll$emp12[[items_lvl4$raw_key[i]]]
    ur12_map[[items_lvl4$code[i]]]  <- det_roll$ur12[[items_lvl4$raw_key[i]]]
  }

  majors_list <- c(
    list(list(code = "all", name = "All occupations")),
    lapply(seq_len(nrow(major_titles)), function(i) {
      list(code = major_titles$major_code[i], name = major_titles$major_name[i])
    })
  )

  # 8. Standardized 4-step occupation regression ladder (pp per +1 emp-weighted SD) for all 5 metrics
  i_end   <- length(roll_yms)
  i_12m   <- i_end - 12L
  i_24m   <- i_end - 24L
  i_jan25 <- match("2025-01", roll_yms)
  i_nov22 <- match("2022-11", roll_yms)
  i_dec20 <- match("2020-12", roll_yms)

  compute_reg_ladder <- function(lvl_num, metric_col) {
    sub <- items |>
      dplyr::filter(lvl == lvl_num) |>
      dplyr::rowwise() |>
      dplyr::mutate(
        e_end   = emp12_map[[code]][i_end],
        e_12m   = emp12_map[[code]][i_12m],
        e_jan25 = emp12_map[[code]][i_jan25],
        e_nov22 = emp12_map[[code]][i_nov22],
        e_dec20 = emp12_map[[code]][i_dec20]
      ) |>
      dplyr::ungroup() |>
      dplyr::mutate(x_raw = .data[[metric_col]]) |>
      dplyr::filter(!is.na(e_end), !is.na(e_12m), e_12m > 0, e_dec20 > 0, !is.na(x_raw)) |>
      dplyr::mutate(
        g_12m     = 100 * log(e_end / e_12m),
        pre_20_25 = 100 * log(e_jan25 / e_dec20) * (12 / (i_jan25 - i_dec20)),
        pre_20_22 = 100 * log(e_nov22 / e_dec20) * (12 / (i_nov22 - i_dec20))
      )

    # Standardize by regression base-period employment weights so all 5 metrics share "+1 SD" units
    w_mean <- sum(sub$e_12m * sub$x_raw) / sum(sub$e_12m)
    w_sd   <- sqrt(sum(sub$e_12m * (sub$x_raw - w_mean)^2) / sum(sub$e_12m))
    sub$x_sd <- (sub$x_raw - w_mean) / w_sd

    w0_mean <- sum(sub$e_dec20 * sub$x_raw) / sum(sub$e_dec20)
    w0_sd   <- sqrt(sum(sub$e_dec20 * (sub$x_raw - w0_mean)^2) / sum(sub$e_dec20))
    sub$x_sd0 <- (sub$x_raw - w0_mean) / w0_sd

    extract <- function(m, var_name, label, preferred = FALSE, placebo = FALSE) {
      ct <- fixest::coeftable(m)
      list(
        label = label,
        b = round(unname(ct[var_name, "Estimate"]), 2),
        se = round(unname(ct[var_name, "Std. Error"]), 2),
        p = round(unname(ct[var_name, "Pr(>|t|)"]), 4),
        n = as.integer(stats::nobs(m)),
        r2 = round(unname(fixest::r2(m, "r2")), 2),
        preferred = preferred,
        placebo = placebo
      )
    }
    list(
      extract(fixest::feols(g_12m ~ x_sd, data = sub, weights = ~e_12m, vcov = "HC1"),
              "x_sd", "1. Employment weighted (WLS)"),
      extract(fixest::feols(g_12m ~ x_sd | major, data = sub, weights = ~e_12m, vcov = "HC1"),
              "x_sd", "2. + Major-group fixed effects"),
      extract(fixest::feols(g_12m ~ x_sd + pre_20_25 | major, data = sub, weights = ~e_12m, vcov = "HC1"),
              "x_sd", "3. + Prior trend (Dec 2020–Jan 2025)", preferred = TRUE),
      extract(fixest::feols(pre_20_22 ~ x_sd0 | major, data = sub, weights = ~e_dec20, vcov = "HC1"),
              "x_sd0", "4. Placebo: Pre-ChatGPT (2020–22, Major FE)", placebo = TRUE)
    )
  }

  metric_keys <- list(
    pca       = "s_pca",
    aei       = "s_aei",
    eloundou  = "s_eloundou",
    msft      = "s_msft",
    felten_lm = "s_felten_lm"
  )
  regressions <- lapply(metric_keys, function(col_name) {
    list(
      minor    = compute_reg_ladder(3L, col_name),
      detailed = compute_reg_ladder(4L, col_name)
    )
  })

  # 9. Summary of Detailed (>=150k) CPS employment growth across OpenAI transition archetypes
  det_arch <- items |>
    dplyr::filter(lvl == 4L, !is.na(openai_tier)) |>
    dplyr::rowwise() |>
    dplyr::mutate(
      e_end   = emp12_map[[code]][i_end],
      e_12m   = emp12_map[[code]][i_12m],
      e_24m   = emp12_map[[code]][i_24m],
      e_nov22 = emp12_map[[code]][i_nov22]
    ) |>
    dplyr::ungroup() |>
    dplyr::group_by(openai_tier) |>
    dplyr::summarise(
      n = dplyr::n(),
      emp_latest_k = round(sum(e_end, na.rm = TRUE), 1),
      g_12m_pct     = round(100 * (sum(e_end, na.rm = TRUE) / sum(e_12m, na.rm = TRUE) - 1), 2),
      g_24m_pct     = round(100 * (sum(e_end, na.rm = TRUE) / sum(e_24m, na.rm = TRUE) - 1), 2),
      g_chatgpt_pct = round(100 * (sum(e_end, na.rm = TRUE) / sum(e_nov22, na.rm = TRUE) - 1), 2),
      .groups = "drop"
    ) |>
    dplyr::arrange(match(openai_tier, c("grow", "reorg", "auto", "less")))

  payload <- list(
    meta = list(
      generated_at = format(Sys.time(), "%Y-%m-%d %H:%M %Z"),
      latest_date = latest_ym,
      latest_label = format(latest_date, "%B %Y"),
      latest_short = format(latest_date, "%b %Y"),
      missing_months = I(missing_yms),
      min_minor_emp_k = min_minor_emp_k,
      min_detail_emp_k = min_detail_emp_k,
      min_wage_n = min_wage_n,
      max_split_share = max_split_share,
      max_seam_z = max_seam_z,
      cps_extract = basename(cps_xml),
      pca = list(
        var_explained_pct = pca_var_exp,
        loadings = as.list(round(rot, 3)),
        n_complete = sum(pca_ok),
        n_total_matched = sum(!is.na(cw$s_pca))
      )
    ),
    dates = roll_yms,
    majors = majors_list,
    items = items,
    regressions = regressions,
    archetype_summary = det_arch,
    ts = list(
      emp12 = emp12_map,
      ur12  = ur12_map
    )
  )

  dir.create(dirname(json_out), recursive = TRUE, showWarnings = FALSE)
  jsonlite::write_json(payload, json_out, auto_unbox = TRUE, na = "null", pretty = FALSE)
  message(sprintf(
    "Built %s: %d Major, %d Minor (>= %dk), %d Detailed (>= %dk) x %d rolling months (%.1f KB)",
    json_out, nrow(items_lvl2), nrow(items_lvl3), min_minor_emp_k, nrow(items_lvl4), min_detail_emp_k,
    length(roll_yms), file.size(json_out) / 1024
  ))
  message(sprintf(
    "PCA PC1 variance explained: %.1f%% (%d complete / %d matched of %d Census OCCs); loadings: eloundou=%.3f, felten_lm=%.3f, msft=%.3f, aei=%.3f",
    pca_var_exp, sum(pca_ok), sum(!is.na(cw$s_pca)), nrow(cw),
    rot["s_eloundou"], rot["s_felten_lm"], rot["s_msft"], rot["s_aei"]
  ))
  message("\nOpenAI Transition Archetypes (Detailed >= 150k):")
  print(det_arch)
  message("\nStandardized Regression Ladders (Major FE + Prior Trend, pp per +1 SD):")
  for (mk in names(regressions)) {
    min_r <- regressions[[mk]]$minor
    det_r <- regressions[[mk]]$detailed
    message(sprintf(
      "  %-9s | Minor WLS=%+.2f (p=%.4f), +FE=%+.2f (p=%.4f), +Trend=%+.2f (p=%.4f), Placebo=%+.2f (p=%.4f) | Detail +FE=%+.2f (p=%.4f), +Trend=%+.2f (p=%.4f)",
      mk,
      min_r[[1]]$b, min_r[[1]]$p, min_r[[2]]$b, min_r[[2]]$p, min_r[[3]]$b, min_r[[3]]$p, min_r[[4]]$b, min_r[[4]]$p,
      det_r[[2]]$b, det_r[[2]]$p, det_r[[3]]$b, det_r[[3]]$p
    ))
  }
  invisible(payload)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  get_opt <- function(flag) {
    idx <- which(args == flag)
    if (length(idx) > 0L && length(args) >= idx[1L] + 1L) args[idx[1L] + 1L] else NULL
  }
  build_ai_occupations_data(
    cps_xml = get_opt("--cps-xml"),
    ipums_run_id = get_opt("--ipums-run-id"),
    max_ym = get_opt("--max-ym"),
    out_json = get_opt("--out")
  )
}
