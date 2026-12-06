#!/usr/bin/env Rscript
# lab/ces-industry-explorer/scripts/build_ai_exposure.R
# Bridges Anthropic Economic Index (AEI) Observed Exposure (6-digit SOC) to
# BLS CES industries (Levels 2, 4, Diffusion/4-digit, and 6) using the official
# May 2025 BLS OEWS national industry-by-occupation employment matrix.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
  library(readxl)
  library(stringr)
  library(jsonlite)
})

build_ces_ai_exposure <- function(
  aei_path = "data/external/aei_job_exposure.csv",
  oews_dir = "data/external/oesm25in4",
  ces_rds  = "data/ces_2018_latest.rds",
  explorer_json = "lab/ces-industry-explorer/data/ces_explorer.json",
  out_csv = "lab/ces-industry-explorer/data/ces_ai_exposure.csv"
) {
  aei <- readr::read_csv(aei_path, show_col_types = FALSE) |>
    dplyr::select(occ_code, observed_exposure) |>
    dplyr::mutate(observed_exposure = as.numeric(observed_exposure))

  read_oews <- function(fname, src_tag) {
    readxl::read_excel(file.path(oews_dir, fname), col_types = "text") |>
      dplyr::filter(O_GROUP == "detailed") |>
      dplyr::transmute(
        src = src_tag,
        naics_raw = as.character(NAICS),
        own_code = as.character(OWN_CODE),
        occ_code = as.character(OCC_CODE),
        tot_emp = suppressWarnings(as.numeric(TOT_EMP))
      ) |>
      dplyr::filter(!is.na(tot_emp), tot_emp > 0)
  }

  message("Reading May 2025 BLS OEWS national industry files...")
  oews_all <- dplyr::bind_rows(
    read_oews("natsector_M2025_dl.xlsx", "sector"),
    read_oews("nat3d_M2025_dl.xlsx", "3d"),
    read_oews("nat4d_M2025_dl.xlsx", "4d"),
    read_oews("nat5d_6d_M2025_dl.xlsx", "5d6d")
  )

  # Prefer private ownership (OWN_CODE == "5") when available for a NAICS; else keep available
  oews_pref <- oews_all |>
    dplyr::group_by(naics_raw) |>
    dplyr::mutate(has_priv = any(own_code == "5")) |>
    dplyr::filter((has_priv & own_code == "5") | (!has_priv)) |>
    dplyr::ungroup() |>
    # Deduplicate if a NAICS appears in two files (prefer more specific file)
    dplyr::distinct(naics_raw, occ_code, .keep_all = TRUE) |>
    dplyr::left_join(aei, by = "occ_code")

  # Compute OEWS NAICS-level exposure metrics
  # Note: employment-weighted mean over matched detailed SOCs (plus coverage share)
  naics_exp <- oews_pref |>
    dplyr::group_by(naics_raw) |>
    dplyr::summarise(
      oews_emp = sum(tot_emp, na.rm = TRUE),
      matched_emp = sum(tot_emp[!is.na(observed_exposure)], na.rm = TRUE),
      soc_cov = round(100 * matched_emp / oews_emp, 1),
      ai_exp = if (matched_emp > 0) {
        round(100 * sum(tot_emp * observed_exposure, na.rm = TRUE) / matched_emp, 2)
      } else NA_real_,
      ai_high25 = if (matched_emp > 0) {
        round(100 * sum(tot_emp[observed_exposure >= 0.25], na.rm = TRUE) / matched_emp, 1)
      } else NA_real_,
      .groups = "drop"
    )

  # Helper: normalize a numeric NAICS code to OEWS 6-char zero-padded format
  pad6 <- function(code) {
    s <- gsub("[^0-9]", "", code)
    if (!nzchar(s)) return(NA_character_)
    if (nchar(s) < 6) paste0(s, strrep("0", 6 - nchar(s))) else substr(s, 1, 6)
  }

  # Expand CES combined NAICS strings like "21221,3,9" or "4411,2" into vector of codes
  expand_ces_naics <- function(raw) {
    if (is.na(raw) || !nzchar(raw) || raw == "-") return(character(0))
    parts <- strsplit(raw, ",")[[1]]
    parts <- trimws(parts)
    if (length(parts) == 1) return(parts)
    base <- parts[1]
    out <- base
    for (p in parts[-1]) {
      if (nchar(p) < nchar(base)) {
        prefix <- substr(base, 1, nchar(base) - nchar(p))
        out <- c(out, paste0(prefix, p))
      } else {
        out <- c(out, p)
      }
    }
    unique(out)
  }

  # Supersector-to-OEWS NAICS sector mapping for Level 2 CES supersectors
  supersector_map <- list(
    "10" = c("113300", "21"),
    "20" = c("23"),
    "30" = c("31-33"),
    "40" = c("42", "44-45", "48-49", "22"),
    "50" = c("51"),
    "55" = c("52", "53"),
    "60" = c("54", "55", "56"),
    "65" = c("61", "62"),
    "70" = c("71", "72"),
    "80" = c("81")
  )

  # Weighted average across a set of OEWS NAICS keys
  agg_keys <- function(keys) {
    sub <- naics_exp |> dplyr::filter(naics_raw %in% keys, !is.na(ai_exp))
    if (nrow(sub) == 0) return(NULL)
    tot_m <- sum(sub$matched_emp)
    tot_o <- sum(sub$oews_emp)
    list(
      ai_exp = round(sum(sub$ai_exp * sub$matched_emp) / tot_m, 2),
      ai_high25 = round(sum(sub$ai_high25 * sub$matched_emp) / tot_m, 1),
      soc_cov = round(100 * tot_m / tot_o, 1)
    )
  }

  # Load the 340 CES explorer industries + their NAICS codes from ces_2018_latest.rds
  explorer <- jsonlite::fromJSON(explorer_json, simplifyDataFrame = TRUE)
  ces <- readRDS(ces_rds)
  ces_naics <- ces |>
    dplyr::distinct(industry_code, naics_code)

  targets <- explorer$items |>
    dplyr::left_join(ces_naics, by = c("code" = "industry_code"))

  # Match each CES industry cleanly
  match_one <- function(code, lvl, s2, naics_code) {
    # Level 2 supersectors
    if (lvl == 2L && s2 %in% names(supersector_map)) {
      res <- agg_keys(supersector_map[[s2]])
      if (!is.null(res)) return(c(res, list(match_level = "sector_2d")))
    }

    expanded <- expand_ces_naics(naics_code)
    if (length(expanded) > 0) {
      # 1. Exact padded 6-digit match (or exact 2/3-digit in OEWS)
      cand6 <- unique(vapply(expanded, pad6, character(1)))
      res <- agg_keys(cand6)
      if (!is.null(res)) {
        ml <- if (length(expanded) > 1) "exact_combined" else paste0("exact_", nchar(expanded[1]), "d")
        return(c(res, list(match_level = ml)))
      }
      # 2. Parent 5-digit fallback
      cand5 <- unique(vapply(expanded, function(x) if (nchar(x) >= 5) paste0(substr(x, 1, 5), "0") else NA_character_, character(1)))
      cand5 <- cand5[!is.na(cand5)]
      res <- agg_keys(cand5)
      if (!is.null(res)) return(c(res, list(match_level = "parent_5d")))
      # 3. Parent 4-digit fallback
      cand4 <- unique(vapply(expanded, function(x) if (nchar(x) >= 4) paste0(substr(x, 1, 4), "00") else NA_character_, character(1)))
      cand4 <- cand4[!is.na(cand4)]
      res <- agg_keys(cand4)
      if (!is.null(res)) return(c(res, list(match_level = "parent_4d")))
      # 4. Parent 3-digit fallback
      cand3 <- unique(vapply(expanded, function(x) if (nchar(x) >= 3) paste0(substr(x, 1, 3), "000") else NA_character_, character(1)))
      cand3 <- cand3[!is.na(cand3)]
      res <- agg_keys(cand3)
      if (!is.null(res)) return(c(res, list(match_level = "parent_3d")))
    }

    # Final fallback: 2-digit supersector
    if (s2 %in% names(supersector_map)) {
      res <- agg_keys(supersector_map[[s2]])
      if (!is.null(res)) return(c(res, list(match_level = "fallback_2d")))
    }
    list(ai_exp = NA_real_, ai_high25 = NA_real_, soc_cov = NA_real_, match_level = "unmatched")
  }

  matched_rows <- purrr::pmap_dfr(
    targets |> dplyr::select(code, lvl, s2, naics_code),
    function(code, lvl, s2, naics_code) {
      r <- match_one(code, lvl, s2, naics_code)
      tibble::tibble(
        code = code,
        ai_exp = r$ai_exp,
        ai_high25 = r$ai_high25,
        soc_cov = r$soc_cov,
        match_level = r$match_level
      )
    }
  )

  out <- tibble::as_tibble(targets) |>
    dplyr::left_join(matched_rows, by = "code")

  readr::write_csv(out, out_csv)
  message("Saved ", out_csv, " (", nrow(out), " CES industries)")

  # Verification summary
  cat("\n=== MATCH LEVEL SUMMARY (340 CES INDUSTRIES) ===\n")
  print(out |> dplyr::count(lvl, match_level) |> tidyr::pivot_wider(names_from = match_level, values_from = n, values_fill = 0))

  cat("\n=== LEVEL 2 SUPERSECTORS (SORTED BY AEI OBSERVED EXPOSURE %) ===\n")
  out |> dplyr::filter(lvl == 2L) |> dplyr::arrange(desc(ai_exp)) |>
    dplyr::select(code, name, ai_exp, ai_high25, soc_cov) |> print(n = 15, width = 120)

  cat("\n=== LEVEL 4 (3-DIGIT) TOP 10 & BOTTOM 5 ===\n")
  l4 <- out |> dplyr::filter(lvl == 4L) |> dplyr::arrange(desc(ai_exp)) |>
    dplyr::select(code, naics_code, name, ai_exp, ai_high25, match_level)
  print(head(l4, 10), n = 10, width = 140)
  cat("--- Bottom 5 ---\n")
  print(tail(l4, 5), n = 5, width = 140)

  cat("\n=== LEVEL 6 (5-DIGIT) TOP 12 & BOTTOM 5 ===\n")
  l6 <- out |> dplyr::filter(lvl == 6L) |> dplyr::arrange(desc(ai_exp)) |>
    dplyr::select(code, naics_code, name, ai_exp, ai_high25, match_level)
  print(head(l6, 12), n = 12, width = 140)
  cat("--- Bottom 5 ---\n")
  print(tail(l6, 5), n = 5, width = 140)

  invisible(out)
}

if (sys.nframe() == 0) {
  build_ces_ai_exposure()
}
