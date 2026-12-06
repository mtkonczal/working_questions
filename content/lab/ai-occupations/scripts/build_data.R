#!/usr/bin/env Rscript
# content/lab/ai-occupations/scripts/build_data.R
# Builds the CPS Occupation Employment x AEI Observed AI Exposure dataset
# for the Working Questions "Can We See the Effects of AI?" embedded Lab piece.
#
# Usage:
#   Rscript content/lab/ai-occupations/scripts/build_data.R \
#     --cps-xml /path/to/cps_00094.xml
#
# Methodology:
# - Universe: Civilian population ages 16+ in IPUMS CPS Basic Monthly (Jan 2020 - latest,
#   using native 2018 Census OCC codes; military 55-xxxx excluded).
# - Employment: EMPSTAT %in% c(10, 12), weighted by WTFINL (thousands).
# - Unemployment: EMPSTAT %in% c(20, 21, 22), weighted by WTFINL (thousands).
# - Smoothing: Trailing 12-calendar-month average over observed months (so windows
#   spanning the missing October 2025 CPS survey divide by 11 instead of 12).
# - AI exposure: Anthropic Economic Index (AEI) Observed Exposure (6-digit SOC)
#   matched directly to 2018 Census OCC via the official Census 2018 crosswalk;
#   multi-SOC Census codes use May 2025 BLS OEWS national employment weights;
#   Minor (3-digit) and Major (2-digit) SOC groups use latest 12-month CPS
#   employment weights across matched constituent occupations.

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

build_ai_occupations_data <- function(
  cps_xml = "/Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/economists_cps/data/cps_00094.xml",
  oews_xlsx = "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/external/oesm25in4/natsector_M2025_dl.xlsx",
  lab_dir = normalizePath(file.path(get_script_dir(), ".."), mustWork = FALSE),
  min_minor_emp_k = 150,
  min_detail_emp_k = 250
) {
  ref_dir  <- file.path(lab_dir, "scripts", "ref")
  xwalk_xl <- file.path(ref_dir, "census_2018_occ_soc.xlsx")
  aei_csv  <- file.path(ref_dir, "aei_job_exposure.csv")
  soc_csv  <- file.path(ref_dir, "soc_titles_weights.csv")
  json_out <- file.path(lab_dir, "data", "ai_occupations.json")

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

  # 2. Load AEI Observed Exposure (6-digit SOC)
  aei <- readr::read_csv(aei_csv, show_col_types = FALSE) |>
    dplyr::transmute(soc_code = as.character(occ_code), aei_raw = as.numeric(observed_exposure)) |>
    dplyr::left_join(det_weights, by = "soc_code") |>
    dplyr::mutate(oews_emp = dplyr::coalesce(oews_emp, 1))

  # 3. Load Census 2018 OCC -> 2018 SOC crosswalk
  cw <- readxl::read_excel(xwalk_xl, sheet = "Summary of 2018 Changes", skip = 2, col_types = "text")
  names(cw)[1:3] <- c("soc_code", "occ_code", "occ_title")
  cw <- cw |>
    dplyr::filter(grepl("^[0-9]{4}$", occ_code)) |>
    dplyr::mutate(
      occ_int = as.integer(occ_code),
      soc_clean = trimws(soc_code),
      major_code = substr(soc_clean, 1, 2)
    ) |>
    dplyr::filter(grepl("^[0-9]{2}$", major_code), major_code != "55") |>
    dplyr::distinct(occ_int, .keep_all = TRUE)

  # Map each Census OCC to its official SOC minor group
  match_minor <- function(s) {
    for (k in seq_len(nrow(minor_ref))) {
      if (startsWith(s, minor_ref$minor_prefix[k])) return(minor_ref$minor_code[k])
    }
    paste0(substr(s, 1, 4), "000")
  }
  cw$minor_code <- vapply(cw$soc_clean, match_minor, character(1))

  # Match each Census OCC to AEI Observed Exposure (exact 6-digit or OEWS-weighted prefix for wildcards/0-suffix)
  match_aei <- function(s) {
    exact <- aei$aei_raw[aei$soc_code == s]
    if (length(exact) == 1 && !is.na(exact)) return(round(100 * exact, 2))
    # Wildcard or grouped SOC (e.g. 11-2030, 15-125X, 11-91XX, 29-1210)
    pat <- gsub("X", "[0-9]", s)
    if (endsWith(pat, "0")) pat <- sub("0+$", "[0-9]+", pat)
    m <- aei |> dplyr::filter(grepl(paste0("^", pat, "$"), soc_code), !is.na(aei_raw))
    if (nrow(m) > 0) {
      return(round(100 * sum(m$aei_raw * m$oews_emp) / sum(m$oews_emp), 2))
    }
    # Fallback: 5-char prefix (broad occupation)
    m2 <- aei |> dplyr::filter(startsWith(soc_code, substr(s, 1, 6)), !is.na(aei_raw))
    if (nrow(m2) > 0) {
      return(round(100 * sum(m2$aei_raw * m2$oews_emp) / sum(m2$oews_emp), 2))
    }
    NA_real_
  }
  cw$ai_exp <- vapply(cw$soc_clean, match_aei, numeric(1))

  cw <- cw |>
    dplyr::left_join(major_titles, by = "major_code") |>
    dplyr::left_join(minor_ref |> dplyr::select(minor_code, minor_name), by = "minor_code")

  # 4. Read IPUMS CPS microdata (Jan 2020 onward, civilian ages 16+)
  if (!file.exists(cps_xml)) stop("IPUMS CPS DDI not found at: ", cps_xml)
  message("Reading IPUMS CPS microdata from ", cps_xml, " ...")
  ddi <- ipumsr::read_ipums_ddi(cps_xml)
  cps <- ipumsr::read_ipums_micro(
    ddi,
    vars = c("YEAR", "MONTH", "AGE", "EMPSTAT", "OCC", "WTFINL"),
    verbose = FALSE
  ) |>
    dplyr::mutate(
      YEAR = as.integer(YEAR),
      MONTH = as.integer(MONTH),
      AGE = as.integer(AGE),
      EMPSTAT = as.integer(EMPSTAT),
      OCC = as.integer(OCC),
      WTFINL = as.numeric(WTFINL)
    ) |>
    dplyr::filter(YEAR >= 2020L, AGE >= 16L, EMPSTAT %in% c(10L, 12L, 20L, 21L, 22L), !is.na(WTFINL))

  cps_monthly <- cps |>
    dplyr::mutate(
      ym = sprintf("%04d-%02d", YEAR, MONTH),
      is_emp = EMPSTAT %in% c(10L, 12L),
      is_unemp = EMPSTAT %in% c(20L, 21L, 22L)
    ) |>
    dplyr::group_by(ym, OCC) |>
    dplyr::summarise(
      emp_k = sum(WTFINL[is_emp]) / 1000,
      unemp_k = sum(WTFINL[is_unemp]) / 1000,
      n_emp = sum(is_emp),
      .groups = "drop"
    )
  rm(cps); invisible(gc())

  obs_months <- sort(unique(cps_monthly$ym))
  latest_ym <- max(obs_months)
  latest_date <- as.Date(paste0(latest_ym, "-01"))
  all_cal_dates <- seq(as.Date("2020-01-01"), latest_date, by = "month")
  all_cal_yms <- format(all_cal_dates, "%Y-%m")
  missing_yms <- setdiff(all_cal_yms, obs_months)

  # Rolling 12-calendar-month averages ending in each calendar month from 2020-12 through latest_ym
  roll_yms <- all_cal_yms[seq(12L, length(all_cal_yms))]

  compute_rolling <- function(df, id_col) {
    # df has columns: ym, id, emp_k, unemp_k, n_emp
    ids <- unique(df[[id_col]])
    # Complete observed-month grid so zero-count months inside an observed survey month are 0, while missing survey months (Oct 2025) are omitted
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
      # Map ym -> index in sub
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
    dplyr::inner_join(cw |> dplyr::select(occ_int, occ_code, occ_title, soc_clean, major_code, major_name, minor_code, minor_name, ai_exp),
                      by = c("OCC" = "occ_int"))

  # Level 4: Detailed 2018 Census OCC
  det_m <- cps_cw |>
    dplyr::group_by(ym, occ_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  det_roll <- compute_rolling(det_m, "occ_code")

  # Compute latest 12m employment for every detailed OCC (used to weight Minor & Major AEI scores)
  det_emp_latest <- tibble::tibble(
    occ_code = names(det_roll$latest),
    emp_latest = vapply(det_roll$latest, \(x) x$emp_latest, numeric(1)),
    n_emp_12m  = vapply(det_roll$latest, \(x) x$n_emp_12m, integer(1))
  )

  cw_w <- cw |>
    dplyr::left_join(det_emp_latest, by = "occ_code") |>
    dplyr::mutate(emp_latest = dplyr::coalesce(emp_latest, 0))

  # Minor (3-digit SOC) AEI exposure weighted by latest 12m CPS employment
  minor_aei <- cw_w |>
    dplyr::group_by(minor_code, minor_name, major_code, major_name) |>
    dplyr::summarise(
      ai_exp = if (sum(emp_latest[!is.na(ai_exp)]) > 0) {
        round(sum(ai_exp * emp_latest, na.rm = TRUE) / sum(emp_latest[!is.na(ai_exp)]), 2)
      } else NA_real_,
      .groups = "drop"
    )

  # Major (2-digit SOC) AEI exposure weighted by latest 12m CPS employment
  major_aei <- cw_w |>
    dplyr::group_by(major_code, major_name) |>
    dplyr::summarise(
      ai_exp = if (sum(emp_latest[!is.na(ai_exp)]) > 0) {
        round(sum(ai_exp * emp_latest, na.rm = TRUE) / sum(emp_latest[!is.na(ai_exp)]), 2)
      } else NA_real_,
      .groups = "drop"
    )

  # Level 3: Minor groups
  min_m <- cps_cw |>
    dplyr::group_by(ym, minor_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  min_roll <- compute_rolling(min_m, "minor_code")

  # Level 2: Major groups
  maj_m <- cps_cw |>
    dplyr::group_by(ym, major_code) |>
    dplyr::summarise(emp_k = sum(emp_k), unemp_k = sum(unemp_k), n_emp = sum(n_emp), .groups = "drop")
  maj_roll <- compute_rolling(maj_m, "major_code")

  # Assemble items table across levels 2, 3, 4
  items_lvl2 <- major_aei |>
    dplyr::mutate(
      code = paste0("M2_", major_code),
      raw_key = major_code,
      name = major_name,
      lvl = 2L,
      soc = paste0(major_code, "-0000"),
      emp_latest = vapply(raw_key, \(k) if (!is.null(maj_roll$latest[[k]])) maj_roll$latest[[k]]$emp_latest else 0, numeric(1)),
      n_emp_12m  = vapply(raw_key, \(k) if (!is.null(maj_roll$latest[[k]])) maj_roll$latest[[k]]$n_emp_12m else 0L, integer(1))
    ) |>
    dplyr::filter(!is.na(ai_exp), emp_latest > 0) |>
    dplyr::arrange(desc(emp_latest))

  items_lvl3 <- minor_aei |>
    dplyr::mutate(
      code = paste0("M3_", minor_code),
      raw_key = minor_code,
      name = minor_name,
      lvl = 3L,
      soc = minor_code,
      emp_latest = vapply(raw_key, \(k) if (!is.null(min_roll$latest[[k]])) min_roll$latest[[k]]$emp_latest else 0, numeric(1)),
      n_emp_12m  = vapply(raw_key, \(k) if (!is.null(min_roll$latest[[k]])) min_roll$latest[[k]]$n_emp_12m else 0L, integer(1))
    ) |>
    dplyr::filter(!is.na(ai_exp), emp_latest >= min_minor_emp_k) |>
    dplyr::arrange(desc(emp_latest))

  items_lvl4 <- cw_w |>
    dplyr::mutate(
      code = paste0("D4_", occ_code),
      raw_key = occ_code,
      name = occ_title,
      lvl = 4L,
      soc = soc_clean
    ) |>
    dplyr::filter(!is.na(ai_exp), emp_latest >= min_detail_emp_k) |>
    dplyr::arrange(desc(emp_latest))

  items <- dplyr::bind_rows(
    items_lvl2 |> dplyr::mutate(minor_name = NA_character_) |> dplyr::select(code, name, lvl, soc, major = major_code, major_name, minor_name, ai_exp, n_emp_12m),
    items_lvl3 |> dplyr::mutate(minor_name = NA_character_) |> dplyr::select(code, name, lvl, soc, major = major_code, major_name, minor_name, ai_exp, n_emp_12m),
    items_lvl4 |> dplyr::select(code, name, lvl, soc, major = major_code, major_name, minor_name, ai_exp, n_emp_12m)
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

  # Compute 4-step occupation regression ladder (Oct prev -> Oct latest, HC1 SEs)
  # 1. Weighted WLS -> 2. + Major-group FE -> 3. + Prior trend (Dec20-Jan25) -> 4. Pre-ChatGPT placebo (Dec20-Nov22, Major FE)
  i_end   <- length(roll_yms)
  i_12m   <- i_end - 12L
  i_jan25 <- match("2025-01", roll_yms)
  i_nov22 <- match("2022-11", roll_yms)
  i_dec20 <- match("2020-12", roll_yms)

  compute_reg_ladder <- function(lvl_num) {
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
      dplyr::filter(!is.na(e_end), !is.na(e_12m), e_12m > 0, e_dec20 > 0, !is.na(ai_exp)) |>
      dplyr::mutate(
        g_12m     = 100 * log(e_end / e_12m),
        pre_20_25 = 100 * log(e_jan25 / e_dec20) * (12 / (i_jan25 - i_dec20)),
        pre_20_22 = 100 * log(e_nov22 / e_dec20) * (12 / (i_nov22 - i_dec20)),
        ai10      = ai_exp / 10
      )
    extract <- function(m, label, preferred = FALSE, placebo = FALSE) {
      ct <- fixest::coeftable(m)
      list(
        label = label,
        b = round(unname(ct["ai10", "Estimate"]), 2),
        se = round(unname(ct["ai10", "Std. Error"]), 2),
        p = round(unname(ct["ai10", "Pr(>|t|)"]), 4),
        n = as.integer(stats::nobs(m)),
        r2 = round(unname(fixest::r2(m, "r2")), 2),
        preferred = preferred,
        placebo = placebo
      )
    }
    list(
      extract(fixest::feols(g_12m ~ ai10, data = sub, weights = ~e_12m, vcov = "HC1"),
              "1. Employment weighted (WLS)"),
      extract(fixest::feols(g_12m ~ ai10 | major, data = sub, weights = ~e_12m, vcov = "HC1"),
              "2. + Major-group fixed effects"),
      extract(fixest::feols(g_12m ~ ai10 + pre_20_25 | major, data = sub, weights = ~e_12m, vcov = "HC1"),
              "3. + Prior trend (Dec 2020–Jan 2025)", preferred = TRUE),
      extract(fixest::feols(pre_20_22 ~ ai10 | major, data = sub, weights = ~e_dec20, vcov = "HC1"),
              "4. Placebo: Pre-ChatGPT (2020–22, Major FE)", placebo = TRUE)
    )
  }

  regressions <- list(
    minor = compute_reg_ladder(3L),
    detailed = compute_reg_ladder(4L)
  )

  payload <- list(
    meta = list(
      generated_at = format(Sys.time(), "%Y-%m-%d %H:%M %Z"),
      latest_date = latest_ym,
      latest_label = format(latest_date, "%B %Y"),
      latest_short = format(latest_date, "%b %Y"),
      missing_months = I(missing_yms),
      min_minor_emp_k = min_minor_emp_k,
      min_detail_emp_k = min_detail_emp_k,
      cps_extract = basename(cps_xml)
    ),
    dates = roll_yms,
    majors = majors_list,
    items = items,
    regressions = regressions,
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
  invisible(payload)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  idx <- which(args == "--cps-xml")
  cps_xml <- if (length(idx) > 0 && length(args) >= idx[1] + 1) {
    args[idx[1] + 1]
  } else {
    "/Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/economists_cps/data/cps_00094.xml"
  }
  build_ai_occupations_data(cps_xml = cps_xml)
}
