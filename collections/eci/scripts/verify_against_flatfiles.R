#!/usr/bin/env Rscript
# NETWORK, ONE-TIME CHECK (first refresh). Downloads the BLS ci flat files into a SCRATCH folder that is never committed and compares
# every ECI value this collection uses (pulled through the BLS API) with the flat files, and confirms each series' BLS title and the
# union / nonunion labelling from ci.series and ci.subcell. The contact address is read from BLS_CONTACT_EMAIL and is never printed or saved.
# Usage: Rscript collections/eci/scripts/verify_against_flatfiles.R --run-id <run-id> --scratch <empty dir outside the repo> [--cpi-run <path to a CPI run dir>]
# --cpi-run (optional, read-only) compares the API's CPI-U (CUSR0000SA0) with the same series in a saved CPI flat-file run, once.
suppressPackageStartupMessages({ library(dplyr); library(readr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); for (f in c("bls_api", "snapshot", "checks")) source(file.path(root, "collections/eci/R", paste0(f, ".R")))
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
run_id <- getarg("--run-id") %||% stop("--run-id is required"); scratch <- getarg("--scratch") %||% stop("--scratch <dir> is required (outside the repository)")
if (startsWith(normalizePath(scratch, mustWork = FALSE), root)) stop("--scratch must be outside the repository: flat files are never committed.")
dir.create(scratch, recursive = TRUE, showWarnings = FALSE); if (length(list.files(scratch))) stop("--scratch must be empty.")
email <- Sys.getenv("BLS_CONTACT_EMAIL"); if (!nzchar(email)) stop("BLS_CONTACT_EMAIL is not set (environment or ~/.Renviron). Nothing downloaded.")
cfg <- yaml::read_yaml(file.path(root, "collections/eci/config.yml")); run <- load_run(root, run_id)
s <- all_series(cfg); eci <- s[s$family == "eci", ]
for (f in c("ci.data.1.AllData", "ci.series", "ci.subcell", "ci.estimate", "ci.periodicity", "ci.seasonal")) {
  dest <- file.path(scratch, f); tidyusmacro:::bls_get(paste0("https://download.bls.gov/pub/time.series/ci/", f), email, dest = dest)
  cat(sprintf("downloaded %s (%.1f MB)\n", f, file.size(dest) / 1e6)) }
flat <- read_tsv(file.path(scratch, "ci.data.1.AllData"), col_types = cols(.default = "c"), progress = FALSE); names(flat) <- trimws(names(flat))
flat <- flat |> mutate(series_id = trimws(series_id), value = suppressWarnings(as.numeric(trimws(value)))) |> filter(series_id %in% eci$id, grepl("^Q0[1-4]$", period))
flat$date <- as.Date(sprintf("%s-%02d-01", flat$year, 3L * as.integer(substr(flat$period, 3, 3))))
api <- run$long[run$long$series_id %in% eci$id, ]
cat("\n== ECI values, BLS API (run ", run_id, ") against the ci flat file\n", sep = "")
res <- lapply(eci$id, function(id) { x <- api[api$series_id == id, c("date", "value")]; y <- flat[flat$series_id == id, c("date", "value")]
  m <- merge(x, y, by = "date", all = TRUE, suffixes = c("_api", "_flat")); both <- !is.na(m$value_api) & !is.na(m$value_flat)
  data.frame(series_id = id, key = eci$key[eci$id == id], api_rows = sum(!is.na(x$value)), flat_rows = sum(!is.na(y$value)), compared = sum(both),
    only_api = sum(!is.na(m$value_api) & is.na(m$value_flat)), only_flat = sum(is.na(m$value_api) & !is.na(m$value_flat)), max_abs_diff = if (any(both)) max(abs(m$value_api[both] - m$value_flat[both])) else NA_real_,
    first = format(min(m$date[both]), "%Y-%m"), last = format(max(m$date[both]), "%Y-%m")) })
res <- dplyr::bind_rows(res); print(res, row.names = FALSE)
cat(sprintf("\nTOTAL: %d values compared across %d series; max absolute difference %g; values only in the API %d; only in the flat file %d.\n",
  sum(res$compared), nrow(res), max(res$max_abs_diff), sum(res$only_api), sum(res$only_flat)))
sr <- read_tsv(file.path(scratch, "ci.series"), col_types = cols(.default = "c"), progress = FALSE); names(sr) <- trimws(names(sr)); sr$series_id <- trimws(sr$series_id)
sub <- read_tsv(file.path(scratch, "ci.subcell"), col_types = cols(.default = "c"), progress = FALSE); names(sub) <- trimws(names(sub))
cat("\n== Series titles and codes (ci.series), with the subcell text (ci.subcell)\n")
tt <- sr[sr$series_id %in% eci$id, c("series_id", "seasonal", "owner_code", "estimate_code", "subcell_code", "periodicity_code", "series_title", "begin_year", "begin_period", "end_year", "end_period")]
tt$subcell_text <- sub$subcell_text[match(trimws(tt$subcell_code), trimws(sub$subcell_code))]; tt <- tt[match(eci$id, tt$series_id), ]; print(as.data.frame(tt), right = FALSE, row.names = FALSE)
missing <- setdiff(eci$id, sr$series_id); cat(if (length(missing)) paste("NOT IN ci.series:", paste(missing, collapse = ", ")) else "All pinned ECI series IDs exist in ci.series.", "\n")
cat("\n== Union / nonunion\n"); for (k in c("union_12m_nsa", "nonunion_12m_nsa")) { id <- cfg$series$eci[[k]]$id; r <- tt[tt$series_id == id, ]
  cat(sprintf("%s = %s: subcell %s = '%s'; BLS title: %s\n", k, id, trimws(r$subcell_code), r$subcell_text, r$series_title)) }
cat("\n== First observation (X-13 dating condition)\n"); for (id in eci$id[eci$key == "wages_excl_incentive_nsa"]) { r <- tt[tt$series_id == id, ]; cat(sprintf("%s begins %s %s in ci.series\n", id, r$begin_year, r$begin_period)) }
if (!is.null(getarg("--cpi-run"))) {
  cp <- read_csv(file.path(getarg("--cpi-run"), "cpi_weighted.csv.gz"), col_types = cols(.default = "c"), progress = FALSE)
  cp <- cp[cp$series_id == cfg$series$cpi$cpi_u_sa$id, c("date", "value")]; cp$date <- as.Date(cp$date); cp$value <- as.numeric(cp$value)
  x <- run$long[run$long$series_id == cfg$series$cpi$cpi_u_sa$id, c("date", "value")]; m <- merge(x, cp, by = "date", suffixes = c("_api", "_flat")); both <- !is.na(m$value_api) & !is.na(m$value_flat)
  cat(sprintf("\n== CPI-U (CUSR0000SA0), API against the CPI collection's flat-file run: %d values compared, max absolute difference %g, first %s, last %s\n", sum(both), max(abs(m$value_api[both] - m$value_flat[both])), format(min(m$date[both]), "%Y-%m"), format(max(m$date[both]), "%Y-%m")))
  cat(sprintf("months only in the API: %d; only in the flat file: %d\n", sum(!is.na(m$value_api) & is.na(m$value_flat)), sum(is.na(m$value_api) & !is.na(m$value_flat)))) }
