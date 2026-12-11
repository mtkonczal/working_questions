#!/usr/bin/env Rscript
# NETWORK. The only GDP script that contacts BEA. Creates a NEW immutable run under collections/gdp/data/runs/<run-id>/.
# Usage: Rscript collections/gdp/scripts/refresh.R --reference-month 2026-09 --estimate advance [--rehearsal] [--note "text"]
# --reference-month is the LAST MONTH of the quarter expected (2026 Q3 = 2026-09). --estimate (advance | second | third) is REQUIRED: the BEA
# flat file carries no estimate label, so the run is told which release it holds and records it; every chart caption names it.
# --rehearsal marks the run as practice: never a release vintage.
# No credentials: the three BEA flat files are public. BEA overwrites them in place, so each run keeps its own copy with hashes.
# A download that fails or cannot be verified writes nothing under runs/ and cannot replace a usable snapshot.
# Waits for the agency to post the period first (collections/_shared/R/poll.R) unless --rehearsal or --no-wait; --wait-timeout SEC (default 300).
# A timeout exits 75 and a fatal canary error exits 2, both before anything is written.

suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(readr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/poll.R")); for (f in c("snapshot", "calc", "checks")) source(file.path(root, "collections/gdp/R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
if (is.null(getarg("--reference-month"))) stop("--reference-month YYYY-MM is required.")
ref <- as.Date(paste0(getarg("--reference-month"), "-01")); if (is.na(ref)) stop("Bad --reference-month")
rehearsal <- "--rehearsal" %in% a
cfg <- yaml::read_yaml(file.path(root, "collections/gdp/config.yml"))
if (!is_quarter_end(ref)) stop("--reference-month must be the last month of a quarter (03, 06, 09, 12); got ", format(ref, "%Y-%m"), ".")
estimate <- getarg("--estimate"); if (is.null(estimate)) stop("--estimate advance|second|third is required: the BEA flat file does not say which estimate it holds.")
if (!estimate %in% unlist(cfg$estimates)) stop("--estimate must be one of: ", paste(unlist(cfg$estimates), collapse = ", "), ".")
table_ids <- unlist(cfg$tables, use.names = FALSE)

# Posted when the tail of nipadataQ.txt reaches the quarter. A second or third estimate revises a quarter that is already there, and BEA
# regenerates every NIPA flat file at each NIPA release (Personal Income days included), so a later estimate needs nipadataQ.txt to be newer
# than BOTH the saved run of an EARLIER estimate of this quarter AND today's 08:25 New York cutoff (releases post at 08:30). Running a
# later estimate on a day after its release therefore times out (exit 75): use --no-wait then, and the identical-file guard below still applies.
earlier_estimate_runs <- function() {
  runs <- list.dirs(file.path(root, "collections/gdp/data/runs"), recursive = FALSE)
  Filter(function(d) { f <- file.path(d, "manifest.json"); if (!file.exists(f)) return(FALSE)
    m <- jsonlite::fromJSON(f)
    identical(m$reference_month, format(ref, "%Y-%m")) && is.character(m$estimate) && !identical(m$estimate, estimate) && !isTRUE(m$rehearsal) }, runs)
}
later_estimate_after <- function() {
  if (estimate == "advance") return(NULL)
  cutoff <- as.POSIXct(paste(format(Sys.time(), "%Y-%m-%d", tz = "America/New_York"), "08:25:00"), tz = "America/New_York")
  t <- vapply(earlier_estimate_runs(), function(d) jsonlite::fromJSON(file.path(d, "manifest.json"))$retrieved_utc, character(1))
  t <- as.POSIXct(t, format = "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  max(c(cutoff, t), na.rm = TRUE)
}
release_wait(a, rehearsal, \() bea_tail_canary(paste0(cfg$bea$base_url, "nipadataQ.txt"), format(ref, "%Y-%m"), modified_after = later_estimate_after()), "BEA GDP")
run_id <- new_id("run")
runs <- file.path(root, "collections/gdp/data/runs"); dir.create(runs, recursive = TRUE, showWarnings = FALSE)
stage <- file.path(runs, paste0(".staging-", run_id)); final <- file.path(runs, run_id)
on.exit(if (dir.exists(stage)) unlink(stage, recursive = TRUE), add = TRUE)
raw_dir <- file.path(stage, GDP_RAW_DIR)
t0 <- Sys.time()
message("Fetching BEA NIPA flat files (reference quarter ", quarter_label(ref), ", ", estimate, " estimate) ...")
downloads <- fetch_bea_files(raw_dir, cfg$bea$base_url, unlist(cfg$bea$files))
fetch_secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))

# A later estimate whose nipadataQ.txt is byte-identical to an earlier estimate's saved copy is the earlier estimate under a new label: stop.
if (estimate != "advance") {
  this_sha <- sha256_file(file.path(raw_dir, "nipadataQ.txt"))
  same <- Filter(function(d) { f <- file.path(d, GDP_RAW_DIR, "nipadataQ.txt"); file.exists(f) && identical(sha256_file(f), this_sha) }, earlier_estimate_runs())
  if (length(same)) stop("nipadataQ.txt is identical to the saved ", basename(same[[1]]), " (an earlier estimate): BEA has not posted the ", estimate, " estimate; nothing saved.")
}
raw <- read_nipa_raw(raw_dir)
if (nrow(raw$data) < 5e5) stop("nipadataQ.txt returned an implausible table (", nrow(raw$data), " rows); nothing saved.")
tables <- extract_tables(raw, table_ids)
if (nrow(tables) < 1e4) stop("Table extract is implausibly small (", nrow(tables), " rows); nothing saved.")
latest_period <- max(raw$data$Period)

# Save the extract, then prove it can be rebuilt from the raw bytes alone, offline, and that the saved file reloads identically.
write_tables(tables, file.path(stage, GDP_TABLES_FILE))
saved <- read_tables(file.path(stage, GDP_TABLES_FILE))
t1 <- Sys.time(); replay <- extract_tables(read_nipa_raw(raw_dir), table_ids); replay_secs <- as.numeric(difftime(Sys.time(), t1, units = "secs"))
replay_ok <- same_tables(tables, replay); reload_ok <- same_tables(tables, saved)
if (!replay_ok || !reload_ok) stop("Verification failed (replay from raw: ", replay_ok, "; reload of saved table: ", reload_ok, "); nothing saved.")

# Every configured series must resolve by code + line + label with contiguous months; a renamed or moved line stops the refresh here.
invisible(make_context(saved, cfg, root, ref, estimate))

in_chk <- check_inputs(saved, cfg, ref)
titles <- setNames(lapply(table_ids, \(id) raw$tables$TableTitle[raw$tables$TableId == id][1]), table_ids)
manifest <- list(run_id = run_id, kind = "bea_nipa_flat_files", reference_month = format(ref, "%Y-%m"), reference_quarter = quarter_label(ref),
  estimate = estimate, rehearsal = rehearsal, note = getarg("--note"),
  retrieved_utc = format(t0, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), retrieved_date_local = format(t0, "%Y-%m-%d", tz = cfg$timezone),
  status = if (all(in_chk$present[in_chk$required])) "complete" else "stale",
  inputs = lapply(seq_len(nrow(in_chk)), \(i) as.list(in_chk[i, ])),
  latest_period_in_file = latest_period, latest_quarter_end_in_tables = format(max(saved$date), "%Y-%m"),
  source = "BEA NIPA flat files (keyless)", source_url = cfg$bea$base_url, tables = titles, r_version = R.version.string,
  rows = nrow(saved), downloads = downloads, fetch_seconds = round(fetch_secs, 1), offline_replay_seconds = round(replay_secs, 1),
  verification = list(replay_from_raw_matches = replay_ok, saved_table_reloads_identically = reload_ok))
write_json_pretty(manifest, file.path(stage, "manifest.json"))
files <- list.files(stage, recursive = TRUE); files <- files[files != "SHA256SUMS"]
hashes <- vapply(files, \(p) sha256_file(file.path(stage, p)), character(1))
writeLines(paste(hashes, files), file.path(stage, "SHA256SUMS"))
lock_dir(stage)
# Atomic publish of the run: rename of a complete, verified directory.
if (!file.rename(stage, final)) stop("Could not move the verified run into place")
cat("\nRun:", run_id, "\nStatus:", manifest$status, "(reference", manifest$reference_month, "=", quarter_label(ref), ",", estimate, "estimate; latest period in file", latest_period, ")",
    if (rehearsal) "[REHEARSAL]", "\n")
if (format(max(saved$date), "%Y-%m") > manifest$reference_month) cat("NOTE: the file carries quarters after the reference quarter; the build uses data through", manifest$reference_month, "only.\n")
miss <- in_chk[!in_chk$present, ]; if (nrow(miss)) { cat("Inputs WITHOUT the reference month:\n"); print(as.data.frame(miss)) } else cat(nrow(in_chk), "inputs carry the reference month.\n")
cat(sprintf("Fetch %.0fs, offline replay %.0fs. Next: Rscript collections/gdp/scripts/build.R --run-id %s\n", fetch_secs, replay_secs, run_id))
