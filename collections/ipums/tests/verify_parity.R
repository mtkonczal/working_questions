#!/usr/bin/env Rscript
# Strict September/August/October parity check of collections/ipums/R/collapse.R
# against the saved pilot run (run-20261123T013938Z-ae5f), deportations/inputs, and ai_occupations.json.
# Usage: Rscript collections/ipums/tests/verify_parity.R [--cache-dir DIR]

suppressPackageStartupMessages({
  library(data.table)
  library(jsonlite)
})

args <- commandArgs(trailingOnly = TRUE)
idx <- which(args == "--cache-dir")
cache_dir <- if (length(idx) > 0L && length(args) >= idx[1L] + 1L) {
  args[idx[1L] + 1L]
} else {
  "collections/ipums/work/extract_cache/2026-11"
}

source("collections/_shared/R/utils.R")
source("collections/ipums/R/collapse.R")

ddi_a <- list.files(file.path(cache_dir, "extract_a"), pattern = "\\.xml$", full.names = TRUE)[1L]
ddi_b <- list.files(file.path(cache_dir, "extract_b"), pattern = "\\.xml$", full.names = TRUE)[1L]
cpi_nsa <- read.csv(file.path(cache_dir, "cpi_nsa.csv"), stringsAsFactors = FALSE)
epop_new <- data.table::fread(file.path(cache_dir, "fig2_prime_epop_native_official.csv"))

cat("Running strict parity collapse (old rules) on Extract A and Extract B...\n")
pa <- collapse_extract_a(ddi_a, "2026-11", mode = "parity")
pb <- collapse_extract_b(ddi_b, "2026-11", cpi_nsa = cpi_nsa,
                         support_dir = "collections/ipums/support", mode = "parity")
got <- c(pa, pb)

run_ref <- "collections/ipums/data/runs/run-20261123T013938Z-ae5f"
dep_ref <- "collections/deportations/inputs"

compare_tables <- function(name, new_dt, ref_path, keys, filter_fn = NULL, ignore_cols = character()) {
  ref_dt <- data.table::fread(ref_path)
  new_dt <- data.table::as.data.table(new_dt)
  if (!is.null(filter_fn)) {
    ref_dt <- filter_fn(ref_dt)
    new_dt <- filter_fn(new_dt)
  }
  for (col in names(ref_dt)) {
    if (inherits(ref_dt[[col]], "IDate") || inherits(ref_dt[[col]], "Date")) ref_dt[, (col) := format(get(col), "%Y-%m-%d")]
  }
  for (col in names(new_dt)) {
    if (inherits(new_dt[[col]], "IDate") || inherits(new_dt[[col]], "Date")) new_dt[, (col) := format(get(col), "%Y-%m-%d")]
  }
  check_cols <- setdiff(names(ref_dt), ignore_cols)
  missing_cols <- setdiff(check_cols, names(new_dt))
  if (length(missing_cols)) {
    cat(sprintf("FAIL %-24s missing cols: %s\n", name, paste(missing_cols, collapse = ", ")))
    return(FALSE)
  }
  if (nrow(ref_dt) != nrow(new_dt)) {
    cat(sprintf("FAIL %-24s row count mismatch: new=%d vs ref=%d\n", name, nrow(new_dt), nrow(ref_dt)))
    return(FALSE)
  }
  m <- merge(new_dt[, ..check_cols], ref_dt[, ..check_cols], by = keys, suffixes = c("_new", "_ref"))
  if (nrow(m) != nrow(ref_dt)) {
    cat(sprintf("FAIL %-24s key match count %d != %d\n", name, nrow(m), nrow(ref_dt)))
    return(FALSE)
  }
  val_cols <- setdiff(check_cols, keys)
  max_err <- 0; max_abs <- 0; worst_col <- ""
  int_diff <- 0L; na_mismatch <- 0L
  for (vc in val_cols) {
    a <- m[[paste0(vc, "_new")]]; b <- m[[paste0(vc, "_ref")]]
    if (is.numeric(a) && is.numeric(b)) {
      na_mismatch <- na_mismatch + sum(is.na(a) != is.na(b))
      ok <- !is.na(a) & !is.na(b)
      if (!any(ok)) next
      # Integer count columns must match exactly
      is_count <- grepl("^(n$|n_|months|year$|yr$|mo$|month$)", vc)
      if (is_count) {
        d <- max(abs(a[ok] - b[ok]))
        if (d > 0) {
          int_diff <- int_diff + sum(a[ok] != b[ok])
          if (d > max_err) { max_err <- d; max_abs <- d; worst_col <- vc }
        }
      } else {
        ad <- max(abs(a[ok] - b[ok]))
        # Relative error for magnitudes >= 1, absolute error for rates/shares/small values
        sc <- pmax(abs(b[ok]), 1)
        err <- max(abs(a[ok] - b[ok]) / sc)
        if (err > max_err) { max_err <- err; max_abs <- ad; worst_col <- vc }
      }
    } else {
      a_c <- as.character(a); b_c <- as.character(b)
      if (!identical(a_c, b_c)) {
        cat(sprintf("FAIL %-24s non-numeric mismatch in %s\n", name, vc))
        return(FALSE)
      }
    }
  }
  ok_flag <- (na_mismatch == 0L) && (int_diff == 0L) && (max_err <= 1e-8)
  status <- if (ok_flag) "PASS" else "DIFF"
  cat(sprintf("%s %-24s rows=%7d  max_err=%.3e  max_abs=%.3e (%s)  int_diff=%d  na_diff=%d\n",
              status, name, nrow(m), max_err, max_abs, worst_col, int_diff, na_mismatch))
  ok_flag
}

checks <- list(
  list("age_unemployment", got$age_unemployment, file.path(run_ref, "age_unemployment.csv"), c("date","age","educ"), NULL, character()),
  list("age_residuals", got$age_residuals, file.path(run_ref, "age_residuals.csv"), c("edu_group","center_age","date"), NULL, "year_lab"),
  list("age_employment", got$age_employment, file.path(run_ref, "age_employment.csv"), c("date","age","educ"), NULL, character()),
  list("graduates", got$graduates, file.path(run_ref, "graduates.csv"), c("sample","date"), NULL, character()),
  list("graduates_matched", got$graduates_matched, file.path(run_ref, "graduates_matched.csv"), c("sample","year","window"),
       function(d) d[window == "January-September"], character()),
  list("mothers", got$mothers, file.path(run_ref, "mothers.csv"), c("date","sex","age_band","children","education"), NULL, character()),
  list("mothers_native", got$mothers_native, file.path(run_ref, "mothers_native.csv"), c("window_months","date","kid5"), NULL, character()),
  list("age_profiles", got$age_profiles, file.path(run_ref, "age_profiles.csv"), c("scope","population","year","group"), NULL, character()),
  list("age_distribution", got$age_distribution, file.path(run_ref, "age_distribution.csv"), c("population","group","year","age_band"), NULL, character()),
  list("wage_nominal", got$wage_nominal, file.path(run_ref, "wage_nominal.csv"), c("window","pctile","date"), NULL, character()),
  list("wage_real", got$wage_real, file.path(run_ref, "wage_real.csv"), c("window","pctile","date"), NULL, character()),
  list("wage_linked", got$wage_linked, file.path(run_ref, "wage_linked.csv"), c("date"), NULL, character()),
  list("flows", got$flows, file.path(run_ref, "flows.csv"), c("grp","date"), NULL, character()),
  list("duration", got$duration, file.path(run_ref, "duration.csv"), c("grp","yr"), NULL, character()),
  list("prime_sex", got$prime_sex, file.path(run_ref, "prime_sex.csv"), c("sex","yr","mo"), NULL, character()),
  list("nativity", got$nativity, file.path(run_ref, "nativity.csv"), c("yr","mo"), NULL, character()),
  list("construction", got$construction, file.path(run_ref, "construction.csv"), c("yr"), NULL, character()),
  list("switching", got$switching, file.path(run_ref, "switching.csv"), c("date"), NULL, character()),
  list("dep_educ3_unrate", got$dep_educ3_unrate, file.path(dep_ref, "h5_native_unrate_educ3_monthly.csv"), c("educ3","year","month"), NULL, character()),
  list("dep_state_exposure", got$dep_state_exposure, file.path(dep_ref, "h11_state_exposure_panel.csv"), c("state_name"), NULL, character()),
  list("fig2_epop_official", epop_new[as.Date(date) <= as.Date("2026-08-01")],
       file.path(dep_ref, "fig2_prime_epop_native_official.csv"), c("date"), NULL, character())
)

ok_all <- vapply(checks, function(c) do.call(compare_tables, c), logical(1L))
cat(sprintf("\nParity summary: %d / %d tables passed (<= 1e-8).\n", sum(ok_all), length(ok_all)))

tmp_json <- tempfile(fileext = ".json")
rc <- system2("Rscript", c("content/lab/ai-occupations/scripts/build_data.R",
                           "--cps-xml", ddi_b, "--max-ym", "2026-10", "--out", tmp_json))
stopifnot(rc == 0L)
j_new <- jsonlite::fromJSON(tmp_json, simplifyVector = FALSE)
j_old <- jsonlite::fromJSON("content/lab/ai-occupations/data/ai_occupations.json", simplifyVector = FALSE)
j_new$meta$generated_at <- NULL; j_old$meta$generated_at <- NULL
j_new$meta$cps_extract <- NULL; j_old$meta$cps_extract <- NULL
same_occ <- identical(j_new, j_old)
cat(sprintf("ai-occupations (through 2026-10) exact JSON parity: %s\n", if (same_occ) "PASS" else "DIFF"))
if (!same_occ) {
  for (k in names(j_old)) {
    if (!identical(j_new[[k]], j_old[[k]])) cat("  diff in top-level key:", k, "\n")
  }
}

if (!all(ok_all) || !same_occ) quit(save = "no", status = 1L)
