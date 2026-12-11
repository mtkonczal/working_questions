#!/usr/bin/env Rscript
# Import an agency's published schedule for one year into a new, immutable candidate snapshot.
# Usage: Rscript calendar/scripts/import.R --year 2026 --agencies bls,bea
# Does not touch public/calendar/assets/calendar.json. Review the printed report, then run scripts/build.R.
# BLS needs CALENDAR_CONTACT_EMAIL in the environment (BLS requires a contact in the User-Agent).

suppressMessages({ library(tibble) })
cal <- (function() { f <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE)); normalizePath(dirname(dirname(f[1]))) })()
Sys.setenv(CALENDAR_DIR = cal)
for (f in c("R/util.R", "R/sources/bls.R", "R/sources/bea.R", "R/normalize.R", "R/checks.R")) source(file.path(cal, f))

args <- parse_args()
year <- as.integer(args$year %||% format(Sys.Date(), "%Y"))
agencies <- toupper(strsplit(args$agencies %||% "bls,bea", ",")[[1]])
if (!all(agencies %in% c("BLS", "BEA"))) stop("--agencies must be bls, bea, or bls,bea")
current_path <- args$current %||% file.path(dirname(cal), "public", "calendar", "assets", "calendar.json")
snap_root <- file.path(cal, "work", "snapshots")
current <- load_calendar_json(current_path)
prev_for <- function(agency) {
  if (is.null(current) || is.null(current$events) || !nrow(current$events)) return(NULL)
  # The agency-year's events are those from its recorded snapshot, so undated (TBA) rows are compared too.
  sid <- current$agencies[[agency]]$snapshot_id[[as.character(year)]]
  e <- current$events
  e <- if (!is.null(sid)) e[e$snapshot_id == sid, ] else e[e$agency == agency & substr(e$release_date, 1, 4) == as.character(year) & !is.na(e$release_date), ]
  if (nrow(e)) e else NULL
}

import_agency <- function(agency) {
  id <- sprintf("snap-%s-%s-%d", utc_compact(), tolower(agency), year)
  dir <- file.path(snap_root, id); raw_dir <- file.path(dir, "raw")
  if (dir.exists(dir)) stop("Snapshot already exists: ", dir)
  dir.create(raw_dir, recursive = TRUE)
  manifest <- list(snapshot_id = id, agency = agency, year = year, parser = if (agency == "BLS") BLS_PARSER_VERSION else BEA_PARSER_VERSION,
                   started_at = utc_now(), sources = list(), status = "started", validation = NA_character_)
  save <- function() jsonlite::write_json(manifest, file.path(dir, "manifest.json"), auto_unbox = TRUE, pretty = TRUE, na = "null")
  fail <- function(status, msg) { manifest$status <<- status; manifest$validation <<- "fail"; manifest$errors <<- as.list(msg); save()
    cat(sprintf("\n[%s] FAILED (%s): %s\n  snapshot kept for inspection: %s\n", agency, status, paste(msg, collapse = "; "), dir)); NULL }
  rec <- function(r) { manifest$sources[[length(manifest$sources) + 1]] <<- r[setdiff(names(r), "file")]; save(); r }
  cat(sprintf("\n== %s %d -> %s\n", agency, year, id))

  res <- tryCatch({
    if (agency == "BLS") {
      ua <- bls_user_agent(); src <- bls_sources(year)
      annual <- rec(fetch_raw(src$annual, raw_dir, "annual.html", ua))
      ics <- rec(fetch_raw(src$ics, raw_dir, "bls.ics", ua, delay = 2))
      parsed <- bls_parse_annual(annual$file, year)
      retrieved <- annual$retrieved_at
      ics_ev <- bls_parse_ics(ics$file)
      months <- attr(parsed, "months")
      manifest$holidays_excluded <- length(attr(parsed, "holidays"))
      ev <- normalize_events(parsed, retrieved, id)
      cross <- list(ics = bls_cross_check(ev, ics_ev, year))
      manifest$ics_events_in_year <- sum(format(ics_ev$date, "%Y") == as.character(year), na.rm = TRUE)
    } else {
      ua <- bea_user_agent(); page <- NULL
      for (u in bea_candidate_urls(year)) {
        r <- rec(fetch_raw(u, raw_dir, paste0("schedule-", length(manifest$sources) + 1, ".html"), ua, delay = 1, allow_404 = TRUE))
        if (r$status == 200 && identical(bea_page_year(r$file), as.integer(year))) { page <- r; break }
      }
      if (is.null(page)) stop(sprintf("BEA has not published a %d schedule at any known URL (inspected: %s). Nothing substituted.",
                                      year, paste(vapply(manifest$sources, function(s) s$url, ""), collapse = ", ")))
      js <- rec(fetch_raw(bea_json_url(), raw_dir, "release_dates.json", ua, delay = 1))
      parsed <- bea_parse_schedule(page$file, year, page$url)
      retrieved <- page$retrieved_at
      ev <- normalize_events(parsed, retrieved, id)
      cross <- list(json = bea_cross_check(ev, bea_json_stamps(js$file, year)))
      months <- NULL
    }
    list(ev = ev, cross = cross, months = months, retrieved = retrieved)
  }, error = function(e) e)
  if (inherits(res, "error")) return(fail("import_failed", conditionMessage(res)))

  previous <- prev_for(agency)
  v <- validate_events(res$ev, agency, year, previous = previous, months_found = res$months, cross = res$cross)
  d <- diff_events(res$ev, previous)
  review <- character()
  if (nrow(d$missing)) review <- c(review, sprintf("%d events missing from the new response (not treated as canceled)", nrow(d$missing)))
  if (length(d$ambiguous)) review <- c(review, sprintf("%d ambiguous identity matches", length(d$ambiguous)))

  readr::write_csv(res$ev, file.path(dir, "events.csv"), na = "")
  jsonlite::write_json(v, file.path(dir, "report.json"), auto_unbox = TRUE, pretty = TRUE)
  diff_txt <- format_diff(d, sprintf("%s %d", agency, year))
  writeLines(diff_txt, file.path(dir, "diff.txt"))
  manifest$retrieved_at <- res$retrieved; manifest$event_count <- nrow(res$ev)
  manifest$status <- "candidate"; manifest$validation <- if (length(v$errors)) "fail" else "pass"
  manifest$errors <- as.list(v$errors); manifest$warnings <- as.list(v$warnings)
  manifest$review_required <- length(review) > 0; manifest$review_reasons <- as.list(review)
  manifest$finished_at <- utc_now(); save()

  cat(sprintf("events: %d  (TBA %d, no time listed %d, months with events %d)\n", v$stats$n, v$stats$tba, v$stats$no_time, v$stats$months_with_events))
  if (!is.null(manifest$holidays_excluded)) cat(sprintf("holidays excluded: %d; ICS events in year (cross-check): %d\n", manifest$holidays_excluded, manifest$ics_events_in_year))
  cat("validation:", manifest$validation, "\n")
  for (e in v$errors) cat("  ERROR  ", e, "\n"); for (w in v$warnings) cat("  warning", w, "\n")
  cat(paste(diff_txt, collapse = "\n"), "\n")
  if (length(review)) cat("REVIEW REQUIRED before build (use --accept-review after checking diff.txt):", paste(review, collapse = "; "), "\n")
  cat("snapshot:", id, "\n")
  manifest
}

results <- lapply(agencies, import_agency)
ok <- vapply(results, function(m) !is.null(m) && identical(m$validation, "pass"), logical(1))
cat("\nSnapshots:", paste(vapply(results[!vapply(results, is.null, logical(1))], function(m) m$snapshot_id, ""), collapse = ","), "\n")
cat("Next: Rscript calendar/scripts/build.R --snapshot-id <ids above, comma separated>\n")
if (!all(ok)) quit(status = 1)
