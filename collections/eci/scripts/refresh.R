#!/usr/bin/env Rscript
# NETWORK. The only ECI script that contacts BLS. Creates a NEW immutable run under collections/eci/data/runs/<run-id>/.
# Usage: Rscript collections/eci/scripts/refresh.R --reference-month 2026-09 [--rehearsal] [--note "text"]
# --reference-month is the LAST MONTH of the quarter expected (2026 Q3 = 2026-09). --rehearsal marks the run as practice.
# Pulls every pinned ECI series and CPI-U through the BLS API v2 with BLS_KEY (environment or ~/.Renviron;
# never printed or saved). Raw JSON responses are kept verbatim. A pull that fails or cannot be verified writes nothing under runs/.
# Waits for the agency to post the period first (collections/_shared/R/poll.R) unless --rehearsal or --no-wait; --wait-timeout SEC (default 300).
# A timeout exits 75 and a fatal canary error exits 2, both before anything is written.

suppressPackageStartupMessages({ library(dplyr); library(tidyr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/poll.R")); for (f in c("bls_api", "snapshot", "checks")) source(file.path(root, "collections/eci/R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
if (is.null(getarg("--reference-month"))) stop("--reference-month YYYY-MM is required.")
ref <- as.Date(paste0(getarg("--reference-month"), "-01")); if (is.na(ref)) stop("Bad --reference-month")
if (!is_quarter_end(ref)) stop("--reference-month must be the last month of a quarter (03, 06, 09, 12); got ", format(ref, "%Y-%m"), ".")
rehearsal <- "--rehearsal" %in% a
cfg <- yaml::read_yaml(file.path(root, "collections/eci/config.yml"))
if (!nzchar(Sys.getenv("BLS_KEY"))) stop("BLS_KEY is not set (environment or ~/.Renviron). Nothing fetched.")
series <- all_series(cfg)
end_year <- max(as.integer(format(ref, "%Y")), as.integer(format(Sys.Date(), "%Y")))
plan <- plan_bls_queries(series$id, as.integer(cfg$bls$start_year), end_year)

# Posted when the headline civilian compensation index (CIU1010000000000A) has the quarter ending in the reference month: one API call.
release_wait(a, rehearsal, \() bls_api_canary("CIU1010000000000A", format(ref, "%Y-%m"), Sys.getenv("BLS_KEY")), "BLS ECI")
run_id <- new_id("run")
runs <- file.path(root, "collections/eci/data/runs"); dir.create(runs, recursive = TRUE, showWarnings = FALSE)
stage <- file.path(runs, paste0(".staging-", run_id)); final <- file.path(runs, run_id)
on.exit(if (dir.exists(stage)) unlink(stage, recursive = TRUE), add = TRUE)
dir.create(file.path(stage, ECI_RAW_DIR), recursive = TRUE)
t0 <- Sys.time()
message("Fetching ", nrow(series), " series from the BLS API in ", length(plan), " queries (reference month ", format(ref, "%Y-%m"), ") ...")
parsed <- list(); qlog <- list()
for (i in seq_along(plan)) {
  q <- plan[[i]]; res <- bls_post(q$series, q$start, q$end, max_tries = cfg$bls$max_tries)
  if (!res$ok) stop("Query ", i, "/", length(plan), " (", q$start, "-", q$end, ") failed after ", res$tries, " tries: ", res$error, ". Nothing saved.")
  fn <- sprintf("%s/q%02d_%s-%s.json", ECI_RAW_DIR, i, q$start, q$end)
  writeLines(res$raw, file.path(stage, fn), useBytes = TRUE); parsed[[i]] <- res$parsed
  qlog[[i]] <- list(query = i, series = as.list(q$series), start_year = q$start, end_year = q$end, tries = res$tries, file = fn,
    messages = paste(unlist(res$parsed$message), collapse = " | "), retrieved_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  message(sprintf("  query %d/%d (%s-%s): ok", i, length(plan), q$start, q$end))
}
fetch_secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
long <- normalize_bls(parsed)
if (nrow(long) < 1000) stop("The API returned an implausible table (", nrow(long), " rows); nothing saved.")

# Save the long table, then prove it can be rebuilt from the raw responses alone, offline, and that the saved file reloads identically.
write_series(long, file.path(stage, SERIES_FILE)); saved <- read_series(file.path(stage, SERIES_FILE))
replay_ok <- same_series(long, replay_raw(stage)); reload_ok <- same_series(long, saved)
if (!replay_ok || !reload_ok) stop("Verification failed (replay from raw: ", replay_ok, "; reload of saved table: ", reload_ok, "); nothing saved.")

findings <- check_all_series(saved, cfg, ref); cov <- series_coverage(saved); cat_tbl <- catalog_bls(parsed); annual <- annual_rows(parsed)
eci_ids <- series$id[series$family == "eci"]; cpi_ids <- series$id[series$family == "cpi"]
lastof <- function(ids) { x <- cov$last_obs[cov$series_id %in% ids]; if (length(x)) x else NA_character_ }
manifest <- list(run_id = run_id, kind = "bls_api", reference_month = format(ref, "%Y-%m"), reference_quarter = quarter_label(ref), rehearsal = rehearsal, note = getarg("--note"),
  retrieved_utc = format(t0, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), retrieved_date_local = format(t0, "%Y-%m-%d", tz = cfg$timezone),
  status = if (!any(findings$level == "error")) "complete" else "stale",
  source = "BLS Public Data API v2", source_url = BLS_URL, credentials = "BLS_KEY from environment (not recorded)",
  series_requested = lapply(seq_len(nrow(series)), \(i) as.list(series[i, ])), series_returned = length(unique(saved$series_id)),
  eci_latest_quarter = list(min = min(lastof(eci_ids)), max = max(lastof(eci_ids))), cpi_latest_month = max(lastof(cpi_ids)),
  annual_rows_dropped = annual,
  first_period_of = lapply(setNames(nm = eci_ids), \(id) { d <- saved[saved$series_id == id & !is.na(saved$value), ]; d <- d[order(d$date), ]; paste(d$year[1], d$period[1]) }),
  coverage = lapply(seq_len(nrow(cov)), \(i) as.list(cov[i, ])),
  catalog = lapply(seq_len(nrow(cat_tbl)), \(i) as.list(cat_tbl[i, ])), catalog_missing_for = as.list(setdiff(series$id, cat_tbl$series_id)),
  findings = lapply(seq_len(nrow(findings)), \(i) as.list(findings[i, ])),
  queries = qlog, rows = nrow(saved), fetch_seconds = round(fetch_secs, 1), r_version = R.version.string,
  verification = list(replay_from_raw_matches = replay_ok, saved_table_reloads_identically = reload_ok))
write_json_pretty(manifest, file.path(stage, "manifest.json"))
files <- list.files(stage, recursive = TRUE); files <- files[files != "SHA256SUMS"]
hashes <- vapply(files, \(p) sha256_file(file.path(stage, p)), character(1))
writeLines(paste(hashes, files), file.path(stage, "SHA256SUMS"))
lock_dir(stage)
if (!file.rename(stage, final)) stop("Could not move the verified run into place")
cat("\nRun:", run_id, "\nStatus:", manifest$status, "(reference", manifest$reference_month, ")", if (rehearsal) "[REHEARSAL]", "\n")
cat(sprintf("Series: %d requested, %d returned. ECI latest quarter: %s to %s. CPI-U latest month: %s.\n", nrow(series), manifest$series_returned,
  manifest$eci_latest_quarter$min, manifest$eci_latest_quarter$max, manifest$cpi_latest_month))
if (length(annual)) cat("Annual rows dropped (not plotted):", paste(names(annual), unlist(annual), sep = "=", collapse = ", "), "\n")
cat("First observation of each ECI series:", paste(names(manifest$first_period_of), unlist(manifest$first_period_of), sep = " ", collapse = "; "), "\n")
if (length(manifest$catalog_missing_for)) cat("BLS returned no catalog entry (series title) for", length(manifest$catalog_missing_for), "series; their labels come from config.yml only.\n")
if (nrow(findings)) { cat("Findings:\n"); print(as.data.frame(findings), row.names = FALSE) } else cat("No findings.\n")
cat(sprintf("Fetch %.0fs. Next: Rscript collections/eci/scripts/build.R --run-id %s\n", fetch_secs, run_id))
