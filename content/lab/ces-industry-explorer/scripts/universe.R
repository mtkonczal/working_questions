# content/lab/ces-industry-explorer/scripts/universe.R
# Shared CES private-industry universe and 95%-coverage NAICS leaf partition
# used by both build_ai_exposure.R and build_data.R.
#
# Adapts the non-overlapping NAICS leaf-partition method of Jason Furman / Econvitals
# (https://econvitals.org/posts/2026-12-10-ai-and-jobs-so-far/) to wage-reporting CES
# series using a guarded 75% coverage rule: a parent industry (level 3+) splits into
# finer wage-reporting descendants if direct children cover >= 95% of employment, or
# if >= 2 children cover >= 75% cumulatively back to the un-split parent.

expand_ces_naics <- function(raw) {
  if (is.na(raw) || !nzchar(raw) || raw == "-" || grepl("part", raw, ignore.case = TRUE)) {
    return(character(0))
  }
  parts <- trimws(strsplit(raw, ",")[[1]])
  base <- gsub("[^0-9]", "", parts[1])
  if (!nzchar(base)) return(character(0))
  out <- character(0)
  for (p in parts) {
    if (grepl("-", p)) {
      rng <- strsplit(p, "-")[[1]]
      a <- gsub("[^0-9]", "", rng[1])
      b <- gsub("[^0-9]", "", rng[2])
      if (nzchar(a) && nzchar(b)) {
        pa <- if (nchar(a) < nchar(base)) paste0(substr(base, 1, nchar(base) - nchar(a)), a) else a
        pb <- if (nchar(b) < nchar(base)) paste0(substr(base, 1, nchar(base) - nchar(b)), b) else b
        out <- c(out, sprintf(paste0("%0", nchar(pa), "d"), seq(as.integer(pa), as.integer(pb))))
      }
    } else {
      d <- gsub("[^0-9]", "", p)
      if (nzchar(d)) {
        full <- if (nchar(d) < nchar(base)) paste0(substr(base, 1, nchar(base) - nchar(d)), d) else d
        out <- c(out, full)
      }
    }
  }
  unique(out)
}

add_ces_sector_fields <- function(df) {
  df |>
    dplyr::mutate(
      s2 = dplyr::case_when(
        supersector_code %in% c("30", "31", "32") ~ "30",
        supersector_code %in% c("40", "41", "42", "43", "44") ~ "40",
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
    )
}

# Build the non-overlapping "Most detailed" partition of wage-reporting private industries.
# Starts at display level >= 3 (always splitting supersectors so Health care splits cleanly
# even though Private Education lacks published AHE). Splits a parent iff:
#   - direct wage-reporting children cover >= `strict_thresh` (0.95), OR
#   - at least 2 wage-reporting children cover >= `thresh` (0.75) cumulatively from final
#     leaves back to the un-split parent (preventing single-child swaps and compounding loss).
compute_detailed_leaves <- function(emp_latest, ahe_codes, thresh = 0.75, strict_thresh = 0.95) {
  cand <- emp_latest |>
    add_ces_sector_fields() |>
    dplyr::filter(
      industry_code %in% ahe_codes,
      s2 %in% c("10", "20", "30", "40", "50", "55", "60", "65", "70", "80"),
      industry_display_level >= 3L,
      !(industry_code %in% c("65620001", "31336001"))
    ) |>
    dplyr::mutate(toks = lapply(naics_code, expand_ces_naics)) |>
    dplyr::filter(lengths(toks) > 0L)

  contains_strict <- function(A, B) {
    if (length(A) == length(B) && all(A %in% B)) return(FALSE)
    for (b in B) {
      if (!any(startsWith(b, A))) return(FALSE)
    }
    TRUE
  }

  n <- nrow(cand)
  parent_idx <- rep(NA_integer_, n)
  for (j in seq_len(n)) {
    same_s2 <- which(cand$s2 == cand$s2[j] & cand$industry_display_level < cand$industry_display_level[j])
    if (length(same_s2) == 0L) next
    anc <- same_s2[vapply(same_s2, function(i) contains_strict(cand$toks[[i]], cand$toks[[j]]), logical(1))]
    if (length(anc) > 0L) {
      max_lvl <- max(cand$industry_display_level[anc])
      anc <- anc[cand$industry_display_level[anc] == max_lvl]
      parent_idx[j] <- anc[which.min(cand$value[anc])]
    }
  }

  can_accept <- function(parent_i, leaf_idxs) {
    cov <- sum(cand$value[leaf_idxs]) / cand$value[parent_i]
    if (cov >= strict_thresh) return(TRUE)
    cov >= thresh && length(leaf_idxs) >= 2L
  }

  pick_nodes <- function(i) {
    ch <- which(parent_idx == i)
    if (length(ch) == 0L) return(i)
    direct_cov <- sum(cand$value[ch]) / cand$value[i]
    if (direct_cov > 1.02) {
      warning(sprintf("Child sum exceeds 102%% of parent %s (%s): %.1f%% — check for overlapping BLS composite",
                      cand$industry_code[i], cand$industry_name[i], 100 * direct_cov))
    }
    if (!can_accept(i, ch)) return(i)
    desc <- unlist(lapply(ch, pick_nodes))
    # Guard 1: verify cumulative coverage from final leaves back to parent i
    if (can_accept(i, desc)) return(desc)
    # If deeper splitting pushed cumulative coverage below threshold, keep direct children
    ch
  }

  roots <- which(is.na(parent_idx))
  picked <- unlist(lapply(roots, pick_nodes))
  cand$industry_code[picked]
}

# Score all private CES industries across display levels 2-7 (even those currently
# lacking published AHE) so ces_ai_exposure.csv stays future-proof on release days.
select_all_private_ces <- function(ces) {
  emp_sa <- ces |> dplyr::filter(data_type_code == "01", seasonal == "S", supersector_code != "90")
  ahe_sa <- ces |> dplyr::filter(data_type_code == "03", seasonal == "S")

  latest_detail <- emp_sa |>
    dplyr::count(date) |>
    dplyr::filter(n >= 400L) |>
    dplyr::summarise(d = max(date, na.rm = TRUE)) |>
    dplyr::pull(d)

  emp_latest <- emp_sa |> dplyr::filter(date == latest_detail, !is.na(value))
  ahe_codes  <- ahe_sa |> dplyr::filter(date == latest_detail, !is.na(value)) |> dplyr::pull(industry_code) |> unique()
  diff_codes <- tidyusmacro::cesDiffusionIndex$industry_code
  leaf_codes <- compute_detailed_leaves(emp_latest, ahe_codes, thresh = 0.75, strict_thresh = 0.95)
  lvl3_in_3d <- c("60540000", "60550000", "44220000")

  emp_latest |>
    add_ces_sector_fields() |>
    dplyr::mutate(
      in_diff = industry_code %in% diff_codes,
      in_3d   = (industry_display_level == 4L & industry_code != "65620001") | (industry_code %in% lvl3_in_3d),
      in_leaf = industry_code %in% leaf_codes
    ) |>
    dplyr::filter(
      s2 %in% c("10", "20", "30", "40", "50", "55", "60", "65", "70", "80"),
      industry_display_level %in% c(2L, 3L, 4L, 5L, 6L, 7L)
    ) |>
    dplyr::arrange(industry_display_level, s2, desc(value)) |>
    dplyr::select(
      code = industry_code,
      name = industry_name,
      lvl = industry_display_level,
      in_3d,
      in_diff,
      in_leaf,
      s2,
      s2_name,
      broad,
      naics_code
    )
}

# Explicit NAICS prefix tokens for CES "-" aggregate rows (Supersectors and
# level-3 groupings like Durable/Nondurable goods, Retail, Transportation).
CES_AGG_TOKENS <- list(
  "10000000" = c("1133", "21"),
  "20000000" = c("23"),
  "30000000" = c("31", "32", "33"),
  "31000000" = c("321", "327", "331", "332", "333", "334", "335", "336", "337", "339"),
  "32000000" = c("311", "312", "313", "314", "315", "316", "322", "323", "324", "325", "326"),
  "40000000" = c("42", "44", "45", "48", "49", "22"),
  "42000000" = c("44", "45"),
  "43000000" = c("48", "49"),
  "50000000" = c("51"),
  "55000000" = c("52", "53"),
  "60000000" = c("54", "55", "56"),
  "65000000" = c("61", "62"),
  "70000000" = c("71", "72"),
  "80000000" = c("81")
)

ces_naics_tokens <- function(code, naics_code) {
  toks <- expand_ces_naics(naics_code)
  if (length(toks) > 0L) return(toks)
  if (code %in% names(CES_AGG_TOKENS)) return(CES_AGG_TOKENS[[code]])
  character(0)
}

# Plotted CES Industry Explorer universe: ALL private industries across display
# levels 2-7 with published SA AHE at latest_detail. The four structured tabs
# (Supersectors, 3-digit, 4-digit/BLS diffusion, Most detailed) use lvl==2 /
# in_3d / in_diff / in_leaf, while Pick industries can search and plot all 546.
select_ces_explorer_universe <- function(ces) {
  emp_sa <- ces |> dplyr::filter(data_type_code == "01", seasonal == "S", supersector_code != "90")
  ahe_sa <- ces |> dplyr::filter(data_type_code == "03", seasonal == "S")

  latest_detail <- emp_sa |>
    dplyr::count(date) |>
    dplyr::filter(n >= 400L) |>
    dplyr::summarise(d = max(date, na.rm = TRUE)) |>
    dplyr::pull(d)

  emp_latest <- emp_sa |> dplyr::filter(date == latest_detail, !is.na(value))
  ahe_codes  <- ahe_sa |> dplyr::filter(date == latest_detail, !is.na(value)) |> dplyr::pull(industry_code) |> unique()
  diff_codes <- tidyusmacro::cesDiffusionIndex$industry_code
  leaf_codes <- compute_detailed_leaves(emp_latest, ahe_codes, thresh = 0.75, strict_thresh = 0.95)
  lvl3_in_3d <- c("60540000", "60550000", "44220000")

  items <- emp_latest |>
    add_ces_sector_fields() |>
    dplyr::mutate(
      in_diff = industry_code %in% diff_codes,
      in_3d   = (industry_display_level == 4L & industry_code != "65620001") | (industry_code %in% lvl3_in_3d),
      in_leaf = industry_code %in% leaf_codes
    ) |>
    dplyr::filter(
      s2 %in% c("10", "20", "30", "40", "50", "55", "60", "65", "70", "80"),
      industry_display_level %in% c(2L, 3L, 4L, 5L, 6L, 7L),
      industry_code %in% ahe_codes
    ) |>
    dplyr::arrange(industry_display_level, s2, desc(value)) |>
    dplyr::mutate(
      ntoks = mapply(function(c, n) I(ces_naics_tokens(c, n)), industry_code, naics_code, SIMPLIFY = FALSE, USE.NAMES = FALSE)
    ) |>
    dplyr::select(
      code = industry_code,
      name = industry_name,
      lvl = industry_display_level,
      in_3d,
      in_diff,
      in_leaf,
      s2,
      s2_name,
      broad,
      naics_code,
      ntoks
    )

  list(items = items, latest_detail = latest_detail)
}
