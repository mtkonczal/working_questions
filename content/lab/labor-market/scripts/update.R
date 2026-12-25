#!/usr/bin/env Rscript
# Release-day refresh of the labor-market Lab piece from one saved jobs run. Run from the repository root:
#   Rscript content/lab/labor-market/scripts/update.R --collection jobs --run-id <run-id>
# Same interface as the other Lab update hooks (scripts/release.py calls content/lab/<slug>/scripts/update.R).
#
# 1. data/flows.json      offline, from the saved run (scripts/build_flows.py; payroll revisions from the newest jobs build).
# 2. data/industries.json network, BLS API (scripts/build_industries.R). It refuses to write if its total nonfarm level differs from the run's.
# 3. data/PROVENANCE.md   first paragraph names the release, run, fetch time and revisions build.
# Any failure restores all three files, so the piece keeps its last good data. Publishing is separate: python3 -m editor lab publish labor-market

a <- commandArgs(TRUE)
arg <- function(key) { i <- which(a == key); if (length(i) != 1 || i == length(a)) return(NULL); a[i + 1] }
collection <- arg("--collection"); run <- arg("--run-id")
if (!identical(collection, "jobs") || is.null(run)) stop("usage: update.R --collection jobs --run-id <run-id>")
lab <- "content/lab/labor-market"
if (!dir.exists(lab)) stop("Run from the Working Questions repository root")
if (!dir.exists(file.path("collections/jobs/data/runs", run))) stop("No saved jobs run ", run)

files <- file.path(lab, "data", c("flows.json", "industries.json", "PROVENANCE.md"))
backup <- tempfile("labor-market-"); dir.create(backup)
invisible(file.copy(files, backup))
restore <- function(msg) {
  invisible(file.copy(file.path(backup, basename(files)), files, overwrite = TRUE))
  message("LAB UPDATE FAILED; last-good data restored: ", msg); quit(status = 1)
}

tryCatch({
  st <- system2("python3", c(file.path(lab, "scripts/build_flows.py"), run, "--out", file.path(lab, "data/flows.json")))
  if (st != 0) stop("build_flows.py exited ", st)
  st <- system2("Rscript", file.path(lab, "scripts/build_industries.R"))
  if (st != 0) stop("build_industries.R exited ", st)

  flows <- jsonlite::read_json(file.path(lab, "data/flows.json"))
  meta <- flows$meta
  ref <- as.Date(paste0(meta$reference_month, "-01"))
  # A run refreshed without --release-date records none; name only what is known.
  released <- if (is.null(meta$release_date)) "" else format(as.Date(meta$release_date), " on %B %e, %Y")
  first <- sprintf("%s Employment Situation, released%s. BLS CPS and CES series from saved run %s, fetched %s.%s",
                   format(ref, "%B %Y"), gsub("  ", " ", released),
                   meta$run_id, meta$fetched_at,
                   if (!is.null(flows$revisions$build_id)) paste0(" Payroll revisions from build ", flows$revisions$build_id, ".") else "")
  prov <- readLines(file.path(lab, "data/PROVENANCE.md"))
  if (!grepl("Employment Situation, released", prov[1])) stop("PROVENANCE.md first line is not the release line; edit it by hand")
  prov[1] <- first
  writeLines(prov, file.path(lab, "data/PROVENANCE.md"))
  cat("labor-market Lab data:", meta$reference_month, "from", run, "\n")
}, error = function(e) restore(conditionMessage(e)))
