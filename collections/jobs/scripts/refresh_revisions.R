#!/usr/bin/env Rscript
# Network-enabled (scrapes bls.gov). Creates a NEW immutable run of kind "ces_revisions" under
# collections/jobs/data/runs/revrun-<ts>/ using the pinned Python environment in collections/jobs/python/.venv.
# There is NO cache fallback: if the scrape fails the run is recorded as failed and exits nonzero.
# Usage: Rscript collections/jobs/scripts/refresh_revisions.R --reference-month 2026-09 [--note "text"] [--html-file saved.html]
#   --html-file replays a previously saved page offline (kept in the manifest as fetch_method html-file-replay).

suppressPackageStartupMessages({ library(dplyr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/jobs/R/sources/ces_revisions.R"))
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
ref <- getarg("--reference-month"); if (is.null(ref)) stop("--reference-month YYYY-MM is required.")
ref_date <- as.Date(paste0(ref, "-01"))
py <- file.path(root, "collections/jobs/python/.venv/bin/python")
if (!file.exists(py)) stop("Pinned Python env missing. Setup: python3 -m venv collections/jobs/python/.venv && collections/jobs/python/.venv/bin/pip install -r collections/jobs/python/requirements.txt")

run_id <- new_id("revrun"); run_dir <- file.path(root, "collections/jobs/data/runs", run_id)
create_immutable_dir(run_dir)
started <- Sys.time()
pargs <- c(file.path(root, "collections/jobs/python/scrape_revisions.py"), "--out-dir", run_dir, if (!is.null(getarg("--html-file"))) c("--html-file", normalizePath(getarg("--html-file"))))
log <- suppressWarnings(system2(py, pargs, stdout = TRUE, stderr = TRUE)); py_status <- attr(log, "status") %||% 0L
fetch <- jsonlite::fromJSON(file.path(run_dir, "fetch.json"), simplifyVector = FALSE)

findings <- data.frame(level = character(), check = character(), message = character()); coverage <- list(); status <- "failed"
if (py_status == 0 && file.exists(file.path(run_dir, "revisions.csv"))) {
  df <- read.csv(file.path(run_dir, "revisions.csv"), stringsAsFactors = FALSE)
  df <- normalize_revisions(df)
  findings <- validate_revisions(df, ref_date)
  status <- if (any(findings$level == "error")) "stale" else "complete"
  latest <- function(col) { x <- df$date[!is.na(df[[col]])]; if (length(x)) max(x) else NA }
  coverage <- list(n_rows = nrow(df), first_date = min(df$date), last_date = max(df$date),
                   latest_sa_1st = latest("sa_1st"), latest_sa_2nd = latest("sa_2nd"), latest_sa_3rd = latest("sa_3rd"))
} else findings <- data.frame(level = "error", check = "scrape_failed", message = fetch$error %||% paste(log, collapse = " | "))

manifest <- list(run_id = run_id, kind = "ces_revisions", status = status, reference_month = ref, note = getarg("--note") %||% NA,
  started_at = format(started, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), finished_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  source_url = fetch$source_url, fetch = fetch, coverage = coverage,
  findings = lapply(split(findings, seq_len(nrow(findings))), as.list),
  python_env = list(python = system2(py, "--version", stdout = TRUE, stderr = TRUE), requirements_lock_sha256 = sha256_file(file.path(root, "collections/jobs/python/requirements.lock.txt"))),
  rule = "M: sa_1st; M-1: sa_2nd; M-2: sa_3rd must exist; later maturities must not (see collections/jobs/R/sources/ces_revisions.R)")
write_json_pretty(manifest, file.path(run_dir, "manifest.json"))
hashes <- vapply(list.files(run_dir, recursive = TRUE), \(p) sha256_file(file.path(run_dir, p)), character(1))
writeLines(paste(hashes, names(hashes)), file.path(run_dir, "SHA256SUMS")); lock_dir(run_dir)
cat("Revisions run", run_id, "status:", status, "\n"); if (nrow(findings)) print(findings, row.names = FALSE)
cat("Next: pass --aux-run", run_id, "to build.R\n"); quit(status = if (status == "complete") 0 else 1)
