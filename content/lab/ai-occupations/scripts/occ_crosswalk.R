# content/lab/ai-occupations/scripts/occ_crosswalk.R
# 2010-to-2018 Census occupation bridge and the Felten LM-AIOE scores mapped through it.
# Sourced by build_data.R here and by content/lab/ces-industry-explorer/scripts/build_ai_exposure.R,
# so both Lab pieces always score occupations the same way.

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

load_felten <- function(felten_xlsx) {
  readxl::read_excel(felten_xlsx, sheet = "LM AIOE") |>
    dplyr::transmute(soc2010_d = trimws(`SOC Code`), lm_aioe = as.numeric(`Language Modeling AIOE`)) |>
    dplyr::filter(!is.na(lm_aioe))
}

# Felten LM AIOE is published by 2010 SOC. One row per 2018 Census code and 2010 SOC that feeds it, with that SOC's score.
felten_occ_pairs <- function(xwalk_xl, flm_raw) {
  # The crosswalk sheet itself is only used for each 2010 code's SOC: it lists merged codes below their new
  # code, so filling 2010 codes down the sheet would pair a merged occupation with the wrong neighbor.
  soc10 <- readxl::read_excel(xwalk_xl, sheet = "2010 to 2018 Crosswalk ", skip = 3, col_types = "text")
  names(soc10)[1:2] <- c("soc2010", "occ2010")
  soc10 <- soc10 |>
    dplyr::transmute(soc2010 = trimws(soc2010), occ2010 = trimws(occ2010)) |>
    dplyr::filter(grepl("^[0-9]{4}$", occ2010)) |>
    dplyr::mutate(occ2010 = as.integer(occ2010)) |>
    dplyr::distinct()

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

  load_occ_bridge(xwalk_xl) |>
    dplyr::inner_join(soc10, by = "occ2010") |>
    dplyr::mutate(occ2018 = sprintf("%04d", occ2018)) |>
    dplyr::distinct(occ2018, soc2010) |>
    dplyr::mutate(lm_val = vapply(soc2010, match_flm_2010, numeric(1)))
}

# One score per 2018 Census code: the unweighted mean over its 2010 SOCs.
felten_by_occ2018 <- function(pairs) {
  pairs |>
    dplyr::group_by(occ2018) |>
    dplyr::summarise(
      s_felten_lm = if (any(!is.na(lm_val))) round(mean(lm_val, na.rm = TRUE), 2) else NA_real_,
      .groups = "drop"
    )
}
