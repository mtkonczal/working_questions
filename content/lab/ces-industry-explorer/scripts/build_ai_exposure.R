#!/usr/bin/env Rscript
# content/lab/ces-industry-explorer/scripts/build_ai_exposure.R
# Bridges five AI exposure benchmarks (Consensus 4-measure PCA, Anthropic AEI,
# Eloundou GPT beta, Microsoft Copilot, Felten LM-AIOE) plus OpenAI's 4-archetype
# transition tier shares to BLS CES private industries using the May 2025 BLS OEWS
# national industry-by-occupation employment matrix.
#
# Usage:
#   Rscript content/lab/ces-industry-explorer/scripts/build_ai_exposure.R \
#     [--ces-rds /path/to/ces.rds] \
#     [--oews-dir /path/to/oesm25in4] \
#     [--ref-dir content/lab/ai-occupations/scripts/ref] \
#     [--out content/lab/ces-industry-explorer/data/ces_ai_exposure.csv]
#
# Methodology:
# - Reuses the exact PC1 standardization (center, scale, rotation, min/max) fit on
#   complete 2018 Census OCCs in content/lab/ai-occupations/scripts/build_data.R so
#   the 0-100 Consensus PCA index carries identical meaning across occupations and
#   industries. Do not refit PCA across industries.
# - Single-metric AEI (`s_aei`) uses strict native 6-digit SOC matches only and
#   reports `aei_cov` so low-coverage industries (<75%, e.g. home health) are flagged.
# - Consensus PCA (`s_pca`) resolves OEWS hybrid/grouped SOC codes (ending in 0) via
#   component SOC averages, then bridges any remaining <2-measure OEWS SOCs to their
#   matched 2018 Census OCC cell score (recording `pca_fallback_share`), then projects
#   PC1 from >=2 available components.
# - Parses BLS OEWS combined 4-digit NAICS codes (e.g. 5220A1 for 5221 & 5223) from
#   NAICS_TITLE and matches unpadded 2-digit sector codes (e.g. NAICS 54, 55, 22)
#   before falling back to parent NAICS levels.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(readxl)
  library(stringr)
  library(purrr)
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

build_ces_ai_exposure <- function(
  ces_rds  = "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/ces_2018_latest.rds",
  oews_dir = "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/external/oesm25in4",
  ref_dir  = NULL,
  out_csv  = NULL
) {
  lab_dir <- normalizePath(file.path(get_script_dir(), ".."), mustWork = FALSE)
  root    <- normalizePath(file.path(lab_dir, "../../.."), mustWork = TRUE)
  if (is.null(ref_dir) || !nzchar(ref_dir)) {
    ref_dir <- file.path(root, "content/lab/ai-occupations/scripts/ref")
  }
  if (is.null(out_csv) || !nzchar(out_csv)) {
    out_csv <- file.path(lab_dir, "data/ces_ai_exposure.csv")
  }

  xwalk_xl     <- file.path(ref_dir, "census_2018_occ_soc.xlsx")
  aei_csv      <- file.path(ref_dir, "aei_job_exposure.csv")
  eloundou_csv <- file.path(ref_dir, "eloundou_occ_level.csv")
  msft_csv     <- file.path(ref_dir, "msft_applicability.csv")
  felten_xlsx  <- file.path(ref_dir, "felten_lm_aioe.xlsx")
  openai_csv   <- file.path(ref_dir, "openai_transition_archetypes.csv")
  soc_csv      <- file.path(ref_dir, "soc_titles_weights.csv")

  for (p in c(ces_rds, xwalk_xl, aei_csv, eloundou_csv, msft_csv, felten_xlsx, openai_csv, soc_csv)) {
    if (!file.exists(p)) stop("Required input not found: ", p)
  }

  # ---------------------------------------------------------------------------
  # 1. Replicate ai-occupations PC1 fit on 2018 Census OCCs (identical parameters)
  # ---------------------------------------------------------------------------
  soc_ref <- readr::read_csv(soc_csv, show_col_types = FALSE)
  det_weights <- soc_ref |>
    dplyr::filter(o_group == "detailed") |>
    dplyr::select(soc_code, oews_emp)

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

  match_soc2018_occ <- function(df_soc, val_col, scale_mult = 1, digits = 2L) {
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

  aei_df <- readr::read_csv(aei_csv, show_col_types = FALSE) |>
    dplyr::transmute(soc_code = trimws(as.character(occ_code)), val = as.numeric(observed_exposure)) |>
    dplyr::filter(!is.na(val))

  el_df <- readr::read_csv(eloundou_csv, show_col_types = FALSE) |>
    dplyr::mutate(soc_code = substr(trimws(`O*NET-SOC Code`), 1, 7)) |>
    dplyr::group_by(soc_code) |>
    dplyr::summarise(val = mean((dv_rating_beta + human_rating_beta) / 2, na.rm = TRUE), .groups = "drop") |>
    dplyr::filter(!is.na(val))

  msft_df <- readr::read_csv(msft_csv, show_col_types = FALSE) |>
    dplyr::transmute(soc_code = trimws(`SOC Code`), val = as.numeric(ai_applicability_score)) |>
    dplyr::filter(!is.na(val))

  cw$s_aei      <- match_soc2018_occ(aei_df,  "val", scale_mult = 100, digits = 2L)
  cw$s_eloundou <- match_soc2018_occ(el_df,   "val", scale_mult = 100, digits = 2L)
  cw$s_msft     <- match_soc2018_occ(msft_df, "val", scale_mult = 100, digits = 2L)

  # Felten LM AIOE bridged via official Census 2010-to-2018 crosswalk
  xw10_18 <- readxl::read_excel(xwalk_xl, sheet = "2010 to 2018 Crosswalk ", skip = 3, col_types = "text")
  names(xw10_18) <- c("soc2010", "occ2010", "title2010", "soc2018", "occ2018", "title2018")
  xw10_18 <- xw10_18 |>
    dplyr::mutate(dplyr::across(dplyr::everything(), trimws)) |>
    tidyr::fill(soc2010, occ2010, title2010, .direction = "down") |>
    dplyr::filter(grepl("^[0-9]{4}$", occ2018)) |>
    dplyr::mutate(occ2018 = sprintf("%04d", as.integer(occ2018)))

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

  xw_flm <- xw10_18 |>
    dplyr::distinct(occ2018, soc2010) |>
    dplyr::mutate(lm_val = vapply(soc2010, match_flm_2010, numeric(1))) |>
    dplyr::group_by(occ2018) |>
    dplyr::summarise(
      s_felten_lm = if (any(!is.na(lm_val))) round(mean(lm_val, na.rm = TRUE), 2) else NA_real_,
      .groups = "drop"
    )
  cw <- cw |> dplyr::left_join(xw_flm, by = c("occ_code" = "occ2018"))

  pca_cols <- c("s_eloundou", "s_felten_lm", "s_msft", "s_aei")
  pca_ok <- stats::complete.cases(cw[, pca_cols])
  pca_fit <- stats::prcomp(cw[pca_ok, pca_cols], center = TRUE, scale. = TRUE)
  rot <- pca_fit$rotation[, 1]
  if (rot["s_eloundou"] < 0) rot <- -rot
  pca_var_exp <- round(100 * summary(pca_fit)$importance[2, 1], 1)

  project_pc1 <- function(mat) {
    z_mat <- scale(mat, center = pca_fit$center, scale = pca_fit$scale)
    out <- rep(NA_real_, nrow(z_mat))
    for (i in seq_len(nrow(z_mat))) {
      avail <- !is.na(z_mat[i, ])
      if (sum(avail) >= 2L) {
        w_av <- rot[avail]
        out[i] <- sum(w_av * z_mat[i, avail]) / sum(w_av^2)
      }
    }
    out
  }

  cw_pc1_raw <- project_pc1(as.matrix(cw[, pca_cols]))
  pc1_min <- min(cw_pc1_raw, na.rm = TRUE)
  pc1_max <- max(cw_pc1_raw, na.rm = TRUE)
  cw$s_pca <- ifelse(!is.na(cw_pc1_raw), round(100 * (cw_pc1_raw - pc1_min) / (pc1_max - pc1_min), 1), NA_real_)

  message(sprintf(
    "Replicated ai-occupations PC1: %.1f%% variance explained (%d complete OCCs); loadings: eloundou=%.3f, felten_lm=%.3f, msft=%.3f, aei=%.3f",
    pca_var_exp, sum(pca_ok), rot["s_eloundou"], rot["s_felten_lm"], rot["s_msft"], rot["s_aei"]
  ))

  # OpenAI 4-archetype transition tiers (6-digit 2018 SOC modal by 2024 employment)
  tier_map <- c(
    "Jobs at higher automation risk"  = "auto",
    "Jobs that will reorganize"       = "reorg",
    "Jobs that grow with AI"          = "grow",
    "Jobs with less immediate change" = "less"
  )
  oa_soc <- readr::read_csv(openai_csv, show_col_types = FALSE) |>
    dplyr::mutate(
      soc_code = substr(trimws(occupation_code), 1, 7),
      emp_2024 = suppressWarnings(as.numeric(gsub(",", "", estimated_2024_employment))),
      tier_key = unname(tier_map[trimws(archetype)])
    ) |>
    dplyr::filter(!is.na(tier_key), nzchar(soc_code)) |>
    dplyr::group_by(soc_code, tier_key) |>
    dplyr::summarise(emp_a = sum(dplyr::coalesce(emp_2024, 1)), n_a = dplyr::n(), .groups = "drop") |>
    dplyr::arrange(soc_code, desc(emp_a), desc(n_a)) |>
    dplyr::group_by(soc_code) |>
    dplyr::slice(1L) |>
    dplyr::ungroup() |>
    dplyr::left_join(det_weights, by = "soc_code") |>
    dplyr::mutate(oews_emp = dplyr::coalesce(oews_emp, 1))

  oa_exact <- stats::setNames(oa_soc$tier_key, oa_soc$soc_code)

  # Map Census OCC modal OpenAI tier for fallback
  match_oa_occ <- function(s) {
    ex <- oa_exact[s]
    if (!is.na(ex)) return(unname(ex))
    if (grepl("X", s) || endsWith(s, "0")) {
      pat <- gsub("X", "[0-9]", s)
      if (endsWith(pat, "0")) pat <- sub("0+$", "[0-9]+", pat)
      m <- oa_soc |> dplyr::filter(grepl(paste0("^", pat, "$"), soc_code))
      if (nrow(m) > 0 && sum(m$oews_emp) > 0) {
        agg <- m |> dplyr::group_by(tier_key) |> dplyr::summarise(w = sum(oews_emp), .groups = "drop") |> dplyr::arrange(desc(w))
        return(agg$tier_key[1])
      }
    }
    NA_character_
  }
  cw$openai_tier <- vapply(cw$soc_clean, match_oa_occ, character(1))

  # ---------------------------------------------------------------------------
  # 2. Read May 2025 BLS OEWS national industry-by-occupation employment matrix
  # ---------------------------------------------------------------------------
  read_oews <- function(fname, src_tag) {
    readxl::read_excel(file.path(oews_dir, fname), col_types = "text") |>
      dplyr::filter(O_GROUP == "detailed") |>
      dplyr::transmute(
        src = src_tag,
        naics_raw = trimws(as.character(NAICS)),
        naics_title = trimws(as.character(NAICS_TITLE)),
        own_code = trimws(as.character(OWN_CODE)),
        occ_code = trimws(as.character(OCC_CODE)),
        tot_emp = suppressWarnings(as.numeric(TOT_EMP))
      ) |>
      dplyr::filter(!is.na(tot_emp), tot_emp > 0)
  }

  message("Reading May 2025 BLS OEWS national industry files from ", oews_dir, " ...")
  # Prefer more specific files on dedup: 5d6d -> 4d -> 3d -> sector
  oews_all <- dplyr::bind_rows(
    read_oews("nat5d_6d_M2025_dl.xlsx", "5d6d"),
    read_oews("nat4d_M2025_dl.xlsx", "4d"),
    read_oews("nat3d_M2025_dl.xlsx", "3d"),
    read_oews("natsector_M2025_dl.xlsx", "sector")
  )

  # Prefer private ownership (OWN_CODE == "5") when available for a NAICS; else keep available
  oews_pref <- oews_all |>
    dplyr::group_by(naics_raw) |>
    dplyr::mutate(has_priv = any(own_code == "5")) |>
    dplyr::filter((has_priv & own_code == "5") | (!has_priv)) |>
    dplyr::ungroup() |>
    dplyr::distinct(naics_raw, occ_code, .keep_all = TRUE)

  # ---------------------------------------------------------------------------
  # 3. Score every OEWS 6-digit SOC (hybrid expansion + Census OCC fallback)
  # ---------------------------------------------------------------------------
  all_oews_socs <- sort(unique(oews_pref$occ_code))

  # Helper: native exact match, plus component-SOC expansion for OEWS hybrid codes ending in "0"
  lookup_soc_val <- function(df_soc, scale_mult = 1, allow_hybrid = FALSE) {
    d <- df_soc |>
      dplyr::left_join(det_weights, by = "soc_code") |>
      dplyr::mutate(oews_emp = dplyr::coalesce(oews_emp, 1))
    ex_map <- stats::setNames(d$val, d$soc_code)

    vapply(all_oews_socs, function(s) {
      ex <- ex_map[s]
      if (!is.na(ex)) return(scale_mult * unname(ex))
      if (allow_hybrid && endsWith(s, "0")) {
        pat <- sub("0+$", "[0-9]+", s)
        idx <- which(grepl(paste0("^", pat, "$"), d$soc_code))
        if (length(idx) > 0 && sum(d$oews_emp[idx]) > 0) {
          return(scale_mult * sum(d$val[idx] * d$oews_emp[idx]) / sum(d$oews_emp[idx]))
        }
      }
      NA_real_
    }, numeric(1))
  }

  # Bridge 2018 SOC -> 2010 SOC for Felten LM-AIOE via Census 2010-2018 crosswalk
  # First exact 2010 SOC code if unchanged, else crosswalk match on soc2018 (exact or wildcard)
  xw_soc_flm <- xw10_18 |>
    dplyr::mutate(lm_val = vapply(soc2010, match_flm_2010, numeric(1))) |>
    dplyr::filter(!is.na(lm_val))

  lookup_felten_soc <- function(s, allow_hybrid = FALSE) {
    ex <- flm_exact[s]
    if (!is.na(ex)) return(unname(ex))
    hit <- xw_soc_flm$lm_val[xw_soc_flm$soc2018 == s]
    if (length(hit) > 0) return(mean(hit))
    if (allow_hybrid && endsWith(s, "0")) {
      pat <- sub("0+$", "[0-9]+", s)
      idx <- which(grepl(paste0("^", pat, "$"), flm_raw$soc2010_d))
      if (length(idx) > 0) return(mean(flm_raw$lm_aioe[idx]))
    }
    NA_real_
  }

  # Match an OEWS 6-digit SOC to its parent Census 2018 OCC cell in `cw`
  cw_pats <- vapply(cw$soc_clean, function(s) {
    p <- gsub("X", "[0-9]", s)
    if (endsWith(p, "0")) p <- sub("0+$", "[0-9]+", p)
    paste0("^", p, "$")
  }, character(1))
  cw_exact_idx <- stats::setNames(seq_len(nrow(cw)), cw$soc_clean)

  find_cw_idx <- function(s) {
    i <- cw_exact_idx[s]
    if (!is.na(i)) return(unname(i))
    hits <- which(vapply(cw_pats, function(p) grepl(p, s), logical(1)))
    if (length(hits) > 0) {
      # Prefer the most specific pattern (fewest wildcards)
      spec <- nchar(gsub("[X0]", "", cw$soc_clean[hits]))
      return(hits[which.max(spec)])
    }
    # If OEWS SOC itself ends in 0 (e.g. 31-1120), check if any cw$soc_clean falls inside it
    if (endsWith(s, "0")) {
      pat <- paste0("^", sub("0+$", "[0-9X]+", s), "$")
      hits2 <- which(grepl(pat, cw$soc_clean))
      if (length(hits2) > 0) return(hits2[1])
    }
    NA_integer_
  }

  soc_tbl <- tibble::tibble(occ_code = all_oews_socs) |>
    dplyr::mutate(
      # Strict native AEI (no hybrid/Census borrowing, so aei_cov stays completely transparent)
      s_aei_native = lookup_soc_val(aei_df, scale_mult = 100, allow_hybrid = FALSE),
      # Hybrid-expanded benchmark scores for 6-digit SOCs (used for other 4 metrics & PCA input)
      s_aei_hyb      = lookup_soc_val(aei_df, scale_mult = 100, allow_hybrid = TRUE),
      s_eloundou     = lookup_soc_val(el_df,  scale_mult = 100, allow_hybrid = TRUE),
      s_msft         = lookup_soc_val(msft_df, scale_mult = 100, allow_hybrid = TRUE),
      s_felten_lm    = vapply(occ_code, lookup_felten_soc, numeric(1), allow_hybrid = TRUE),
      cw_idx         = vapply(occ_code, find_cw_idx, integer(1))
    )

  # Compute PC1 directly from SOC-level measures when >=2 are present
  soc_pc1_raw <- project_pc1(as.matrix(soc_tbl[, c("s_eloundou", "s_felten_lm", "s_msft", "s_aei_hyb")]))
  soc_pca_direct <- ifelse(!is.na(soc_pc1_raw), pmin(100, pmax(0, 100 * (soc_pc1_raw - pc1_min) / (pc1_max - pc1_min))), NA_real_)

  # Census 2018 OCC cell fallback for remaining OEWS hybrid/renumbered SOCs (e.g. 25-9045, 53-1047)
  cw_pca_vec  <- ifelse(!is.na(soc_tbl$cw_idx), cw$s_pca[soc_tbl$cw_idx], NA_real_)
  cw_el_vec   <- ifelse(!is.na(soc_tbl$cw_idx), cw$s_eloundou[soc_tbl$cw_idx], NA_real_)
  cw_ms_vec   <- ifelse(!is.na(soc_tbl$cw_idx), cw$s_msft[soc_tbl$cw_idx], NA_real_)
  cw_fl_vec   <- ifelse(!is.na(soc_tbl$cw_idx), cw$s_felten_lm[soc_tbl$cw_idx], NA_real_)
  cw_tier_vec <- ifelse(!is.na(soc_tbl$cw_idx), cw$openai_tier[soc_tbl$cw_idx], NA_character_)

  # OpenAI tier: exact 6-digit SOC -> hybrid expansion -> Census OCC modal tier
  lookup_oa_soc <- function(s, fallback_tier) {
    ex <- oa_exact[s]
    if (!is.na(ex)) return(unname(ex))
    if (endsWith(s, "0")) {
      pat <- sub("0+$", "[0-9]+", s)
      m <- oa_soc |> dplyr::filter(grepl(paste0("^", pat, "$"), soc_code))
      if (nrow(m) > 0 && sum(m$oews_emp) > 0) {
        agg <- m |> dplyr::group_by(tier_key) |> dplyr::summarise(w = sum(oews_emp), .groups = "drop") |> dplyr::arrange(desc(w))
        return(agg$tier_key[1])
      }
    }
    fallback_tier
  }

  soc_tbl <- soc_tbl |>
    dplyr::mutate(
      pca_used_fallback = is.na(soc_pca_direct) & !is.na(cw_pca_vec),
      s_pca       = dplyr::coalesce(soc_pca_direct, cw_pca_vec),
      s_aei       = s_aei_native,
      s_eloundou  = dplyr::coalesce(s_eloundou, cw_el_vec),
      s_msft      = dplyr::coalesce(s_msft, cw_ms_vec),
      s_felten_lm = dplyr::coalesce(s_felten_lm, cw_fl_vec),
      openai_tier = mapply(lookup_oa_soc, occ_code, cw_tier_vec, USE.NAMES = FALSE)
    )

  n_soc_pca <- sum(!is.na(soc_tbl$s_pca))
  n_soc_fb  <- sum(soc_tbl$pca_used_fallback)
  n_soc_aei <- sum(!is.na(soc_tbl$s_aei))
  message(sprintf(
    "Scored %d OEWS detailed SOCs: PCA=%d (%d via Census OCC fallback), native AEI=%d, Eloundou=%d, MSFT=%d, Felten=%d, OpenAI tier=%d",
    nrow(soc_tbl), n_soc_pca, n_soc_fb, n_soc_aei,
    sum(!is.na(soc_tbl$s_eloundou)), sum(!is.na(soc_tbl$s_msft)),
    sum(!is.na(soc_tbl$s_felten_lm)), sum(!is.na(soc_tbl$openai_tier))
  ))

  # ---------------------------------------------------------------------------
  # 4. Aggregate SOC metrics onto every OEWS NAICS cell
  # ---------------------------------------------------------------------------
  oews_scored <- oews_pref |>
    dplyr::left_join(
      soc_tbl |> dplyr::select(occ_code, s_pca, s_aei, s_eloundou, s_msft, s_felten_lm, openai_tier, pca_used_fallback),
      by = "occ_code"
    )

  wmean_na <- function(x, w) {
    ok <- !is.na(x) & !is.na(w) & w > 0
    if (any(ok)) sum(x[ok] * w[ok]) / sum(w[ok]) else NA_real_
  }

  naics_exp <- oews_scored |>
    dplyr::group_by(naics_raw) |>
    dplyr::summarise(
      naics_title = dplyr::first(naics_title),
      own_codes   = paste(sort(unique(own_code)), collapse = ","),
      oews_emp    = sum(tot_emp, na.rm = TRUE),
      pca_emp     = sum(tot_emp[!is.na(s_pca)], na.rm = TRUE),
      aei_emp     = sum(tot_emp[!is.na(s_aei)], na.rm = TRUE),
      el_emp      = sum(tot_emp[!is.na(s_eloundou)], na.rm = TRUE),
      ms_emp      = sum(tot_emp[!is.na(s_msft)], na.rm = TRUE),
      fl_emp      = sum(tot_emp[!is.na(s_felten_lm)], na.rm = TRUE),
      oa_emp      = sum(tot_emp[!is.na(openai_tier)], na.rm = TRUE),
      fb_emp      = sum(tot_emp[pca_used_fallback], na.rm = TRUE),
      s_pca       = wmean_na(s_pca, tot_emp),
      s_aei       = wmean_na(s_aei, tot_emp),
      s_eloundou  = wmean_na(s_eloundou, tot_emp),
      s_msft      = wmean_na(s_msft, tot_emp),
      s_felten_lm = wmean_na(s_felten_lm, tot_emp),
      t_grow_emp  = sum(tot_emp[openai_tier == "grow"], na.rm = TRUE),
      t_reorg_emp = sum(tot_emp[openai_tier == "reorg"], na.rm = TRUE),
      t_auto_emp  = sum(tot_emp[openai_tier == "auto"], na.rm = TRUE),
      t_less_emp  = sum(tot_emp[openai_tier == "less"], na.rm = TRUE),
      .groups = "drop"
    )

  # Parse BLS OEWS combined 4-digit codes (e.g. "5220A1": "... (5221 and 5223 only)")
  comb_rows <- naics_exp |>
    dplyr::filter(grepl("[A-Za-z]", naics_raw), grepl("\\([0-9, and]+ only\\)", naics_title))
  comb_map <- list()
  for (i in seq_len(nrow(comb_rows))) {
    paren <- stringr::str_extract(comb_rows$naics_title[i], "\\([^()]*only\\)")
    nums  <- stringr::str_extract_all(paren, "[0-9]{4}")[[1]]
    for (n4 in nums) comb_map[[n4]] <- comb_rows$naics_raw[i]
  }
  message("Parsed ", length(comb_map), " 4-digit NAICS codes mapped to ", nrow(comb_rows), " OEWS combined A-codes.")

  # ---------------------------------------------------------------------------
  # 5. Match all CES universe industries to OEWS NAICS cells
  # ---------------------------------------------------------------------------
  pad6 <- function(code) {
    s <- gsub("[^0-9]", "", code)
    if (!nzchar(s)) return(NA_character_)
    if (nchar(s) < 6) paste0(s, strrep("0", 6 - nchar(s))) else substr(s, 1, 6)
  }

  # Private Transportation & Warehousing 3-digit OEWS cells (excludes NAICS 491
  # Postal Service, which OEWS includes in 48-49 but CES classifies as government).
  priv_transp_keys <- c("481000", "482000", "483000", "484000", "485000", "486000", "487000", "488000", "492000", "493000")

  supersector_map <- list(
    "10" = c("113300", "21"),
    "20" = c("23"),
    "30" = c("31-33"),
    "40" = c("42", "44-45", priv_transp_keys, "22"),
    "50" = c("51"),
    "55" = c("52", "53"),
    "60" = c("54", "55", "56"),
    "65" = c("61", "62"),
    "70" = c("71", "72"),
    "80" = c("81")
  )

  # Level-3 CES aggregates whose naics_code is "-"
  lvl3_agg_map <- list(
    "31000000" = list(keys = paste0(c("321", "327", "331", "332", "333", "334", "335", "336", "337", "339"), "000"), ml = "exact_combined"),
    "32000000" = list(keys = paste0(c("311", "312", "313", "314", "315", "316", "322", "323", "324", "325", "326"), "000"), ml = "exact_combined"),
    "42000000" = list(keys = c("44-45"), ml = "exact_2d"),
    "43000000" = list(keys = priv_transp_keys, ml = "exact_combined")
  )

  agg_keys <- function(keys, require_all = FALSE) {
    keys <- unique(keys[!is.na(keys) & nzchar(keys)])
    if (length(keys) == 0) return(NULL)
    sub <- naics_exp |> dplyr::filter(naics_raw %in% keys, !is.na(s_pca))
    if (nrow(sub) == 0) return(NULL)
    if (require_all && !all(keys %in% sub$naics_raw)) return(NULL)
    tot_o <- sum(sub$oews_emp)
    w_agg <- function(val_col, emp_col, digits = 2L) {
      ok <- !is.na(sub[[val_col]]) & sub[[emp_col]] > 0
      if (any(ok)) round(sum(sub[[val_col]][ok] * sub[[emp_col]][ok]) / sum(sub[[emp_col]][ok]), digits) else NA_real_
    }
    tot_oa <- sum(sub$oa_emp)
    owns   <- unique(unlist(strsplit(sub$own_codes, ",")))
    own_str <- if (length(owns) == 1L && owns == "5") "5" else paste(sort(owns), collapse = ",")

    list(
      s_pca       = w_agg("s_pca", "pca_emp", 1L),
      s_aei       = w_agg("s_aei", "aei_emp", 2L),
      s_eloundou  = w_agg("s_eloundou", "el_emp", 2L),
      s_msft      = w_agg("s_msft", "ms_emp", 2L),
      s_felten_lm = w_agg("s_felten_lm", "fl_emp", 2L),
      t_grow      = if (tot_oa > 0) round(100 * sum(sub$t_grow_emp) / tot_oa, 1) else NA_real_,
      t_reorg     = if (tot_oa > 0) round(100 * sum(sub$t_reorg_emp) / tot_oa, 1) else NA_real_,
      t_auto      = if (tot_oa > 0) round(100 * sum(sub$t_auto_emp) / tot_oa, 1) else NA_real_,
      t_less      = if (tot_oa > 0) round(100 * sum(sub$t_less_emp) / tot_oa, 1) else NA_real_,
      t_cov       = round(100 * tot_oa / tot_o, 1),
      pca_cov     = round(100 * sum(sub$pca_emp) / tot_o, 1),
      aei_cov     = round(100 * sum(sub$aei_emp) / tot_o, 1),
      pca_fallback_share = round(100 * sum(sub$fb_emp) / tot_o, 1),
      own_code    = own_str
    )
  }

  ces <- readRDS(ces_rds)
  targets <- select_all_private_ces(ces)

  match_one <- function(code, lvl, s2, naics_code) {
    if (lvl == 2L && s2 %in% names(supersector_map)) {
      res <- agg_keys(supersector_map[[s2]], require_all = TRUE)
      if (!is.null(res)) return(c(res, list(match_level = "sector_2d")))
    }

    if (code %in% names(lvl3_agg_map)) {
      spec <- lvl3_agg_map[[code]]
      res <- agg_keys(spec$keys, require_all = TRUE)
      if (!is.null(res)) return(c(res, list(match_level = spec$ml)))
    }

    expanded <- expand_ces_naics(naics_code)
    if (length(expanded) > 0) {
      # 1. Exact unpadded 2-digit sector match (e.g. NAICS "54", "55", "22", "61")
      if (all(nchar(expanded) == 2L)) {
        res <- agg_keys(expanded, require_all = TRUE)
        if (!is.null(res)) return(c(res, list(match_level = "exact_2d")))
      }
      # 2. Exact padded 6-digit match (require EVERY expanded component so combined
      #    CES codes like 5239,50 never silently score from a 5% partial slice)
      cand6 <- unique(vapply(expanded, pad6, character(1)))
      res <- agg_keys(cand6, require_all = TRUE)
      if (!is.null(res)) {
        ml <- if (length(expanded) > 1) "exact_combined" else paste0("exact_", nchar(expanded[1]), "d")
        return(c(res, list(match_level = ml)))
      }
      # 3. Exact 4-digit match via BLS OEWS combined A-codes (e.g. 5221 -> 5220A1, 3323 -> 3320A2)
      if (all(nchar(expanded) == 4L)) {
        c_comb <- unique(unlist(lapply(expanded, function(x) {
          if (!is.null(comb_map[[x]])) comb_map[[x]] else pad6(x)
        })))
        res <- agg_keys(c_comb, require_all = TRUE)
        if (!is.null(res)) return(c(res, list(match_level = "exact_4d_comb")))
      }
      # 4. Parent 5-digit fallback (require all components present)
      cand5 <- unique(vapply(expanded, function(x) if (nchar(x) >= 5) paste0(substr(x, 1, 5), "0") else NA_character_, character(1)))
      if (length(cand5) == length(expanded) && all(!is.na(cand5))) {
        res <- agg_keys(cand5, require_all = TRUE)
        if (!is.null(res)) return(c(res, list(match_level = "parent_5d")))
      }
      # 5. Parent 4-digit fallback (including OEWS combined A-codes; require all components present)
      cand4_raw <- unique(vapply(expanded, function(x) if (nchar(x) >= 4) substr(x, 1, 4) else NA_character_, character(1)))
      if (all(!is.na(cand4_raw)) && length(cand4_raw) > 0) {
        cand4_keys <- unique(unlist(lapply(cand4_raw, function(x) {
          k6 <- paste0(x, "00")
          if (k6 %in% naics_exp$naics_raw) k6 else if (!is.null(comb_map[[x]])) comb_map[[x]] else k6
        })))
        res <- agg_keys(cand4_keys, require_all = TRUE)
        if (!is.null(res)) return(c(res, list(match_level = "parent_4d")))
      }
      # 6. Parent 3-digit fallback (require all components present)
      cand3 <- unique(vapply(expanded, function(x) if (nchar(x) >= 3) paste0(substr(x, 1, 3), "000") else NA_character_, character(1)))
      if (all(!is.na(cand3)) && length(cand3) > 0) {
        res <- agg_keys(cand3, require_all = TRUE)
        if (!is.null(res)) return(c(res, list(match_level = "parent_3d")))
      }
    }

    if (s2 %in% names(supersector_map)) {
      res <- agg_keys(supersector_map[[s2]], require_all = TRUE)
      if (!is.null(res)) return(c(res, list(match_level = "fallback_2d")))
    }
    list(
      s_pca = NA_real_, s_aei = NA_real_, s_eloundou = NA_real_, s_msft = NA_real_, s_felten_lm = NA_real_,
      t_grow = NA_real_, t_reorg = NA_real_, t_auto = NA_real_, t_less = NA_real_, t_cov = NA_real_,
      pca_cov = NA_real_, aei_cov = NA_real_, pca_fallback_share = NA_real_,
      own_code = NA_character_, match_level = "unmatched"
    )
  }

  matched_rows <- purrr::pmap_dfr(
    targets |> dplyr::select(code, lvl, s2, naics_code),
    function(code, lvl, s2, naics_code) {
      r <- match_one(code, lvl, s2, naics_code)
      tibble::tibble(
        code = code,
        ai_exp = r$s_pca,
        s_pca = r$s_pca,
        s_aei = r$s_aei,
        s_eloundou = r$s_eloundou,
        s_msft = r$s_msft,
        s_felten_lm = r$s_felten_lm,
        t_grow = r$t_grow,
        t_reorg = r$t_reorg,
        t_auto = r$t_auto,
        t_less = r$t_less,
        t_cov = r$t_cov,
        pca_cov = r$pca_cov,
        aei_cov = r$aei_cov,
        pca_fallback_share = r$pca_fallback_share,
        own_code = r$own_code,
        match_level = r$match_level
      )
    }
  )

  out <- tibble::as_tibble(targets) |>
    dplyr::left_join(matched_rows, by = "code")

  dir.create(dirname(out_csv), recursive = TRUE, showWarnings = FALSE)
  readr::write_csv(out, out_csv)
  message("Saved ", out_csv, " (", nrow(out), " CES industries)")

  cat("\n=== MATCH LEVEL SUMMARY ===\n")
  print(out |> dplyr::count(lvl, match_level) |> tidyr::pivot_wider(names_from = match_level, values_from = n, values_fill = 0))

  cat("\n=== OWNERSHIP SUMMARY ===\n")
  print(out |> dplyr::count(own_code))

  cat("\n=== LOW AEI COVERAGE (<75%) INDUSTRIES ===\n")
  print(out |> dplyr::filter(aei_cov < 75) |> dplyr::select(code, lvl, name, s_pca, s_aei, pca_cov, aei_cov) |> dplyr::arrange(aei_cov), n = 30, width = 140)

  cat("\n=== TOP 15 4-DIGIT / DIFFUSION INDUSTRIES BY CONSENSUS PCA ===\n")
  print(
    out |> dplyr::filter(in_diff) |> dplyr::arrange(desc(s_pca)) |>
      dplyr::select(code, naics_code, name, s_pca, s_aei, t_grow, t_auto, aei_cov, match_level) |>
      head(15),
    n = 15, width = 150
  )

  invisible(out)
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  get_opt <- function(flag) {
    idx <- which(args == flag)
    if (length(idx) > 0L && length(args) >= idx[1L] + 1L) args[idx[1L] + 1L] else NULL
  }
  build_ces_ai_exposure(
    ces_rds  = dplyr::coalesce(get_opt("--ces-rds"), "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/ces_2018_latest.rds"),
    oews_dir = dplyr::coalesce(get_opt("--oews-dir"), "/Users/mtkonczal/Documents/command_line_AI_projects/ces_some_ai_exploration/data/external/oesm25in4"),
    ref_dir  = get_opt("--ref-dir"),
    out_csv  = get_opt("--out")
  )
}
