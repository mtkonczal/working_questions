#!/usr/bin/env Rscript
# NETWORK. The only immigration script that contacts BLS. Creates a NEW immutable run under collections/immigration/data/runs/<run-id>/.
# Usage: Rscript collections/immigration/scripts/refresh.R --reference-month 2026-10 [--rehearsal] [--note "text"]
# --reference-month is the newest CES month the jobs report should contain (jobs-report month). Downloads the CES flat files with
# tidyusmacro::getBLSFiles("ces", <email>); the email is BLS_CONTACT_EMAIL (environment or ~/.Renviron), sent as the BLS User-Agent contact, never saved.
# The pull is large (a few GB in memory). A failed or unusable pull writes nothing under runs/.
suppressPackageStartupMessages(library(dplyr))
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/poll.R")); for (f in c("shares", "ces", "calc")) source(file.path(root, "collections/immigration/R", paste0(f, ".R")))
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
refm <- getarg("--reference-month"); if (is.null(refm) || !grepl("^\\d{4}-\\d{2}$", refm)) stop("--reference-month YYYY-MM is required.")
rehearsal <- "--rehearsal" %in% a
cfg <- yaml::read_yaml(file.path(root, "collections/immigration/config.yml"))
email <- Sys.getenv("BLS_CONTACT_EMAIL"); if (!nzchar(email)) stop("BLS_CONTACT_EMAIL is not set (environment or ~/.Renviron). Nothing fetched.")
# Waits for the agency to post the period first (collections/_shared/R/poll.R) unless --rehearsal or --no-wait; --wait-timeout SEC (default 300).
# A timeout exits 75 and a fatal canary error exits 2, both before anything is written.
# Posted when ce.series lists total nonfarm (CES0000000001) through the reference month, before the multi-GB pull starts.
release_wait(a, rehearsal, \() bls_series_canary("ce", "CES0000000001", refm, email), "BLS CES flat files")
shares <- load_shares(file.path(root, "collections/immigration", cfg$shares$file), cfg$shares$sha256)    # refuse to pull against a changed shares file
t0 <- Sys.time(); message("Downloading the CES flat files (large) ...")
ces <- tidyusmacro::getBLSFiles("ces", email)
fetch_secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
ces_rds_out <- Sys.getenv("CES_RDS_OUT")
if (nzchar(ces_rds_out)) {
  dir.create(dirname(ces_rds_out), recursive = TRUE, showWarnings = FALSE)
  ces_sub <- dplyr::filter(ces, year >= 2018L, period != "M13")
  tmp_rds <- paste0(ces_rds_out, ".tmp")
  saveRDS(ces_sub, tmp_rds); file.rename(tmp_rds, ces_rds_out); rm(ces_sub)
  message("Saved shared CES flat-file RDS to ", ces_rds_out)
}
tables <- extract_ces_tables(ces, cfg, tidyusmacro::cesDiffusionIndex$industry_code); rm(ces); invisible(gc())
findings <- check_run(tables, shares, cfg, refm)
run_id <- new_id("run"); runs <- file.path(root, "collections/immigration/data/runs"); dir.create(runs, recursive = TRUE, showWarnings = FALSE)
stage <- file.path(runs, paste0(".staging-", run_id)); final <- file.path(runs, run_id)
dir.create(stage)
tryCatch({      # top-level on.exit does not run in Rscript: clean the staging folder on any error here
for (nm in names(tables)) write.csv(tables[[nm]], file.path(stage, paste0(nm, ".csv")), row.names = FALSE)
n <- table(tables$employment$date); full <- max(as.Date(names(n)[n >= cfg$rules$min_industries_full_month]))
manifest <- list(run_id = run_id, kind = "ces_flat_files", reference_month = refm, rehearsal = rehearsal, note = getarg("--note"),
  retrieved_utc = format(t0, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), retrieved_date_local = format(t0, "%Y-%m-%d", tz = cfg$timezone),
  status = if (!any(findings$level == "error")) "complete" else "stale", source = "BLS CES flat files via tidyusmacro::getBLSFiles(\"ces\")", tidyusmacro_version = as.character(packageVersion("tidyusmacro")),
  credentials = "BLS_CONTACT_EMAIL from environment (not recorded)", shares_sha256 = cfg$shares$sha256,
  newest_month = format(max(tables$employment$date), "%Y-%m"), latest_full_month = format(full, "%Y-%m"), industries = length(unique(tables$employment$industry_code)),
  rows = lapply(tables, nrow), findings = lapply(seq_len(nrow(findings)), \(i) as.list(findings[i, ])), fetch_seconds = round(fetch_secs, 1), r_version = R.version.string,
  stored = "Filtered tables (config.yml ces:), not the raw flat files.")
write_json_pretty(manifest, file.path(stage, "manifest.json"))
files <- list.files(stage, recursive = TRUE); files <- files[files != "SHA256SUMS"]
writeLines(paste(vapply(files, \(p) sha256_file(file.path(stage, p)), ""), files), file.path(stage, "SHA256SUMS")); lock_dir(stage)
if (!file.rename(stage, final)) stop("Could not move the run into place")
}, error = function(e) { if (dir.exists(stage)) { Sys.chmod(stage, "0755"); unlink(stage, recursive = TRUE) }; stop(conditionMessage(e), call. = FALSE) })
cat("\nRun:", run_id, "\nStatus:", manifest$status, "(reference", refm, ", newest CES month", manifest$newest_month, ", latest full month", manifest$latest_full_month, ")", if (rehearsal) "[REHEARSAL]", "\n")
if (nrow(findings)) { cat("Findings:\n"); print(as.data.frame(findings), row.names = FALSE) } else cat("No findings.\n")
cat(sprintf("Fetch %.0fs. Next: Rscript collections/immigration/scripts/build.R --run-id %s\n", fetch_secs, run_id))
