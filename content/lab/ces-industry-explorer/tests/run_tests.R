#!/usr/bin/env Rscript
# content/lab/ces-industry-explorer/tests/run_tests.R
# Verification tests for CES Industry Explorer universe, 95%-coverage leaf partition,
# OEWS multi-metric crosswalk, plot_most_exposed.R CLI, and JSON integrity.
#
# Pass --release (used by collections/jobs/scripts/release_flatfiles.sh) to enforce
# all structural invariants without failing on legitimate BLS vintage count changes.

suppressPackageStartupMessages({
  library(jsonlite)
  library(readr)
  library(dplyr)
})

args <- commandArgs(trailingOnly = TRUE)
release_mode <- "--release" %in% args
eh_idx <- which(args == "--expected-headline")
expected_headline <- if (length(eh_idx) > 0L && length(args) >= eh_idx[1L] + 1L) args[eh_idx[1L] + 1L] else NULL

assert_true <- function(cond, msg) {
  if (!isTRUE(cond)) stop("FAIL: ", msg, call. = FALSE)
  cat("PASS:", msg, "\n")
}

lab_dir <- normalizePath("content/lab/ces-industry-explorer", mustWork = TRUE)
source(file.path(lab_dir, "scripts/universe.R"))

csv_path  <- file.path(lab_dir, "data/ces_ai_exposure.csv")
json_path <- file.path(lab_dir, "data/ces_explorer.json")

exp_df <- readr::read_csv(
  csv_path,
  col_types = readr::cols(.default = readr::col_guess(), code = readr::col_character(), own_code = readr::col_character()),
  show_col_types = FALSE
)
payload <- jsonlite::fromJSON(json_path, simplifyDataFrame = TRUE)
items <- payload$items
n_dates <- length(payload$dates)

# 1. Universe counts & key bug regressions
assert_true(sum(items$lvl == 2L) == 10L, sprintf("Supersectors = 10 (got %d)", sum(items$lvl == 2L)))
if (!release_mode) {
  assert_true(nrow(items) == 546L, sprintf("Total wage-bearing items (Pick universe) = 546 (got %d)", nrow(items)))
  assert_true(sum(items$in_3d) == 70L, sprintf("3-digit (in_3d) = 70 (got %d)", sum(items$in_3d)))
  assert_true(sum(items$in_diff) == 198L, sprintf("4-digit/Diffusion = 198 (got %d)", sum(items$in_diff)))
  assert_true(sum(items$in_leaf) == 322L, sprintf("Most detailed (guarded 75%% rule in_leaf) = 322 (got %d)", sum(items$in_leaf)))
} else {
  assert_true(nrow(items) >= 500L, sprintf("Total wage-bearing items >= 500 (got %d)", nrow(items)))
  assert_true(sum(items$in_3d) >= 65L, sprintf("3-digit >= 65 (got %d)", sum(items$in_3d)))
  assert_true(sum(items$in_diff) >= 180L, sprintf("4-digit/Diffusion >= 180 (got %d)", sum(items$in_diff)))
  assert_true(sum(items$in_leaf) >= 280L, sprintf("Most detailed >= 280 (got %d)", sum(items$in_leaf)))
}

# Freshness check: detailed wages lag headline by exactly 1 month; optional --expected-headline check
hl_dt <- as.Date(paste0(payload$meta$headline_date, "-01"))
dt_dt <- as.Date(paste0(payload$meta$detail_date, "-01"))
exp_dt <- seq.Date(hl_dt, by = "-1 month", length.out = 2L)[2L]
assert_true(dt_dt == exp_dt, sprintf("detail_date (%s) == headline_date (%s) - 1 month", payload$meta$detail_date, payload$meta$headline_date))
if (!is.null(expected_headline)) {
  assert_true(payload$meta$headline_date == expected_headline,
              sprintf("headline_date (%s) matches expected release month (%s)", payload$meta$headline_date, expected_headline))
}

# TTU (s2 == "40") sub-industries present across all views
ttu_3d   <- sum(items$s2 == "40" & items$in_3d)
ttu_diff <- sum(items$s2 == "40" & items$in_diff)
ttu_leaf <- sum(items$s2 == "40" & items$in_leaf)
assert_true(ttu_3d >= 18L, sprintf("TTU 3-digit >= 18 (got %d)", ttu_3d))
assert_true(ttu_diff >= 50L, sprintf("TTU 4-digit/Diffusion >= 50 (got %d)", ttu_diff))
assert_true(ttu_leaf >= 80L, sprintf("TTU Most detailed >= 80 (got %d)", ttu_leaf))

# Level-3 sectors 54, 55, 22 included in 3-digit; Health care aggregate 65620001 excluded from structured tabs
assert_true(all(c("60540000", "60550000", "44220000") %in% items$code[items$in_3d]),
            "NAICS 54, 55, and 22 present in 3-digit view")
hc_row <- items |> dplyr::filter(code == "65620001")
assert_true(nrow(hc_row) == 1L && !hc_row$in_3d && !hc_row$in_diff && !hc_row$in_leaf,
            "Health care aggregate 65620001 excluded from 3d/diff/leaf (available in Pick mode only)")
assert_true(all(c("60541430", "60541610", "42000000", "43000000") %in% items$code),
            "Off-tab Pick industries (Graphic design 54143, Mgmt consulting 54161, Retail, Transp) present in JSON")
assert_true(all(lengths(items$ntoks) > 0L),
            sprintf("All %d items have non-empty NAICS overlap tokens (ntoks)", nrow(items)))

# 2. Pairwise NAICS non-overlap checks across 3-digit, 4-digit/diffusion, and Most detailed
count_overlaps <- function(sub_df) {
  toks <- lapply(sub_df$naics_code, expand_ces_naics)
  ov <- 0L
  for (a in seq_len(nrow(sub_df) - 1L)) {
    if (length(toks[[a]]) == 0L) next
    for (b in (a + 1L):nrow(sub_df)) {
      if (sub_df$s2[a] != sub_df$s2[b] || length(toks[[b]]) == 0L) next
      if (any(outer(toks[[a]], toks[[b]], function(x, y) startsWith(x, y) | startsWith(y, x)))) ov <- ov + 1L
    }
  }
  ov
}

assert_true(count_overlaps(items |> dplyr::filter(in_3d)) == 0L,
            "Zero pairwise NAICS overlaps in 3-digit")
assert_true(count_overlaps(items |> dplyr::filter(in_diff)) == 0L,
            "Zero pairwise NAICS overlaps in 4-digit (BLS diffusion)")
leaves <- items |> dplyr::filter(in_leaf)
assert_true(count_overlaps(leaves) == 0L,
            "Zero pairwise NAICS overlaps in Most detailed")

tp_end <- payload$ts$emp[["05000000"]][n_dates]
leaf_emp_sum <- sum(vapply(leaves$code, function(k) payload$ts$emp[[k]][n_dates], numeric(1)))
leaf_cov_pct <- 100 * leaf_emp_sum / tp_end
assert_true(leaf_cov_pct >= 94.0, sprintf("Most detailed covers >=94%% of Total Private jobs (got %.2f%%)", leaf_cov_pct))

comp_leaves <- c("60541511", "60541512", "60541519", "50513200", "50518000", "50519000")
assert_true(all(comp_leaves %in% leaves$code),
            "Computer & software industries (541511/12/19, 5132, 518, 519) all present in Most detailed")
assert_true(!("60541500" %in% leaves$code),
            "Parent 5415 not double-counted alongside its 6-digit children in Most detailed")

# Guarded 75% split assertions: 5614 splits (Document prep + Call centers visible); 5416 & 7211 stay whole
assert_true(all(c("60561410", "60561420") %in% leaves$code) && !("60561400" %in% leaves$code),
            "Business support splits into Document prep (60561410) and Call centers (60561420)")
assert_true("60541600" %in% leaves$code && !("60541611" %in% leaves$code),
            "Consulting (5416) stays whole (cumulative guard prevents 71.5% split)")
assert_true("70721100" %in% leaves$code,
            "Traveler accommodation (7211) stays whole (>=2 children guard prevents single-child swap)")

# 3. Crosswalk completeness & specific fixed matches
assert_true(sum(is.na(items$s_pca)) == 0L, sprintf("Zero missing s_pca (got %d)", sum(is.na(items$s_pca))))
assert_true(sum(is.na(items$s_aei)) == 0L, sprintf("Zero missing s_aei (got %d)", sum(is.na(items$s_aei))))
assert_true(sum(is.na(items$s_eloundou)) == 0L, sprintf("Zero missing s_eloundou (got %d)", sum(is.na(items$s_eloundou))))
assert_true(sum(is.na(items$s_msft)) == 0L, sprintf("Zero missing s_msft (got %d)", sum(is.na(items$s_msft))))
assert_true(sum(is.na(items$s_felten_lm)) == 0L, sprintf("Zero missing s_felten_lm (got %d)", sum(is.na(items$s_felten_lm))))
assert_true(sum(items$ai_match == "unmatched") == 0L, "Zero unmatched OEWS industries")
assert_true(sum(items$ai_match == "fallback_2d") == 0L, "Zero fallback_2d industries")

row_55 <- items |> dplyr::filter(code == "60550000")
assert_true(row_55$ai_match == "exact_2d" && row_55$s_aei > 24,
            sprintf("NAICS 55 matched as exact_2d with AEI > 24%% (got %s, %.2f%%)", row_55$ai_match, row_55$s_aei))

row_5221 <- items |> dplyr::filter(code == "55522100")
assert_true(row_5221$ai_match == "exact_4d_comb",
            sprintf("NAICS 5221 matched via OEWS combined 4d code (got %s)", row_5221$ai_match))

row_5239 <- items |> dplyr::filter(code == "55523900")
assert_true(row_5239$ai_match == "parent_3d" && row_5239$s_pca > 68,
            sprintf("Funds/trusts 55523900 resolved cleanly without partial-slice bug (got %s, PCA %.1f)", row_5239$ai_match, row_5239$s_pca))

# OpenAI tier shares sum to ~100%
tier_sums <- items$t_grow + items$t_reorg + items$t_auto + items$t_less
assert_true(all(!is.na(tier_sums) & abs(tier_sums - 100) <= 0.4),
            sprintf("OpenAI tier shares sum to 100%% (+/-0.4) across all items (range %.1f-%.1f)", min(tier_sums), max(tier_sums)))

# 4. Time-series completeness (latest + Since Nov 2022)
assert_true("05000000" %in% names(payload$ts$emp) && "05000000" %in% names(payload$ts$ahe),
            "Total private 05000000 benchmark series present")
assert_true(all(items$code %in% names(payload$ts$emp)) && all(items$code %in% names(payload$ts$ahe)),
            "Every item has emp and ahe time series")
end_emp_ok <- vapply(items$code, function(k) !is.na(payload$ts$emp[[k]][n_dates]), logical(1))
end_ahe_ok <- vapply(items$code, function(k) !is.na(payload$ts$ahe[[k]][n_dates]), logical(1))
assert_true(all(end_emp_ok) && all(end_ahe_ok), sprintf("All %d items have non-NA latest emp and ahe", nrow(items)))

nov22_i <- match("2022-11", payload$dates)
assert_true(!is.na(nov22_i), "2022-11 index present for Since Nov 2022 window")
diff_nov22_ok <- vapply(items$code[items$in_diff], function(k) !is.na(payload$ts$emp[[k]][nov22_i]) && !is.na(payload$ts$ahe[[k]][nov22_i]), logical(1))
leaf_nov22_ok <- vapply(items$code[items$in_leaf], function(k) !is.na(payload$ts$emp[[k]][nov22_i]) && !is.na(payload$ts$ahe[[k]][nov22_i]), logical(1))
assert_true(all(diff_nov22_ok) && all(leaf_nov22_ok), "All 4-digit/diffusion and Most detailed industries have non-NA Nov 2022 jobs and wages")

# 5. Companion plot_most_exposed.R CLI validation (non-release check)
if (!release_mode) {
  plot_script <- file.path(lab_dir, "scripts/plot_most_exposed.R")
  rc_bad_lvl <- suppressWarnings(system2("Rscript", c(plot_script, "--level", "9"), stdout = FALSE, stderr = FALSE))
  assert_true(rc_bad_lvl != 0L, "plot_most_exposed.R rejects invalid --level 9")
  rc_bad_code <- suppressWarnings(system2("Rscript", c(plot_script, "--codes", "99999999"), stdout = FALSE, stderr = FALSE))
  assert_true(rc_bad_code != 0L, "plot_most_exposed.R rejects unknown --codes")
  tmp_png <- tempfile(fileext = ".png")
  rc_24 <- system2("Rscript", c(plot_script, "--window", "24", "--out", tmp_png), stdout = FALSE, stderr = FALSE)
  assert_true(rc_24 == 0L && file.exists(tmp_png) && file.size(tmp_png) > 10000L,
              "plot_most_exposed.R renders 24-month window cleanly")
  unlink(tmp_png)
}

cat("\nALL CES INDUSTRY EXPLORER TESTS PASSED.\n")
