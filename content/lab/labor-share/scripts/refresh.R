#!/usr/bin/env Rscript
# NETWORK. The only labor-share script that contacts BEA or BLS. Writes a NEW immutable run under content/lab/labor-share/runs/<run-id>/:
#   raw/            BEA annual NIPA flat files (keyless) and BLS API responses, exactly as received
#   components.csv  the extract the build reads (billions of current dollars; CPS thousands of persons; BLS index 2017=100)
#   manifest.json   what was fetched, when, hashes, and the replay check
#   SHA256SUMS
# Usage (repo root):  Rscript content/lab/labor-share/scripts/refresh.R [--note "text"]
# Then:               Rscript content/lab/labor-share/scripts/build.R --run-id <run-id>
# A failed download or a changed series identity writes nothing under runs/.

suppressPackageStartupMessages({ library(dplyr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
piece <- file.path(root, "content/lab/labor-share")
source(file.path(root, "collections/_shared/R/utils.R"))
for (f in c("series", "snapshot")) source(file.path(piece, "R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }

run_id <- new_id("run")
runs <- file.path(piece, "runs"); dir.create(runs, showWarnings = FALSE)
stage <- file.path(runs, paste0(".staging-", run_id)); final <- file.path(runs, run_id)
on.exit(if (dir.exists(stage)) unlink(stage, recursive = TRUE), add = TRUE)
raw_dir <- file.path(stage, "raw")

t0 <- Sys.time()
message("Fetching BEA annual NIPA flat files ...")
bea_log <- fetch_bea_files(raw_dir)
message("Fetching BLS series (CPS class of worker, LPC labor share indexes) ...")
bls_log <- fetch_bls(raw_dir, BLS_SERIES$id)

build_extract <- function(dir) {
  bea <- extract_bea(read_bea_raw(dir)); bls <- extract_bls(read_bls_raw(dir))
  merge(bea, bls, by = "year", all.x = TRUE)
}
comp <- build_extract(raw_dir)
if (nrow(comp) < 90 || min(comp$year) != FIRST_YEAR) stop("Extract implausible: ", nrow(comp), " years from ", min(comp$year), "; nothing saved.")
readr::write_csv(comp, file.path(stage, "components.csv"), na = "")
replay <- build_extract(raw_dir)
saved <- as.data.frame(readr::read_csv(file.path(stage, "components.csv"), show_col_types = FALSE, progress = FALSE))
replay_ok <- isTRUE(all.equal(replay, comp, check.attributes = FALSE))
reload_ok <- isTRUE(all.equal(saved, comp, check.attributes = FALSE, tolerance = 1e-12))
if (!replay_ok || !reload_ok) stop("Verification failed (replay ", replay_ok, ", reload ", reload_ok, "); nothing saved.")

last_bea <- max(comp$year[!is.na(comp$gdp)])
manifest <- list(run_id = run_id, kind = "labor_share_inputs", note = getarg("--note"),
  retrieved_utc = format(t0, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  bea = list(source = "BEA NIPA annual flat files (keyless)", url = BEA_BASE_URL, last_year = last_bea, downloads = bea_log),
  bls = list(source = "BLS Public Data API v2 (annual averages)", downloads = bls_log),
  years = c(min(comp$year), max(comp$year)), r_version = R.version.string,
  verification = list(replay_from_raw_matches = replay_ok, saved_table_reloads_identically = reload_ok))
write_json_pretty(manifest, file.path(stage, "manifest.json"))
files <- list.files(stage, recursive = TRUE)
writeLines(paste(vapply(files, function(p) sha256_file(file.path(stage, p)), ""), files), file.path(stage, "SHA256SUMS"))
lock_dir(stage)
if (!file.rename(stage, final)) stop("Could not move the verified run into place")
cat("\nRun:", run_id, "\nBEA annual data through", last_bea, "\nNext: Rscript content/lab/labor-share/scripts/build.R --run-id", run_id, "\n")
