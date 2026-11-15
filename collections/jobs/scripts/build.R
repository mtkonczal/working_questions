#!/usr/bin/env Rscript
# OFFLINE. Builds every eligible chart from one frozen run into a new immutable
# build under collections/jobs/work/builds/<build-id>/. Never touches the network.
# Usage: Rscript collections/jobs/scripts/build.R --run-id <run-id> [--charts id1,id2] [--aux-run revrun-...]
# --aux-run (G1 additive): a retained auxiliary run (kind ces_revisions) for charts that declare `aux_source:`.

suppressPackageStartupMessages({ library(dplyr); library(tidyr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R")); source(file.path(root, "collections/jobs/R/registry.R")); source(file.path(root, "collections/jobs/R/checks.R"))

a <- commandArgs(trailingOnly = TRUE); run_id <- a[which(a == "--run-id") + 1]
if (!length(run_id) || is.na(run_id)) stop("--run-id is required")
run_dir <- file.path(root, "collections/jobs/data/runs", run_id)
if (!dir.exists(run_dir)) stop("Run not found: ", run_id)

# Verify the run is intact before using it.
sums <- readLines(file.path(run_dir, "SHA256SUMS")); bad <- character()
for (ln in sums) { h <- sub(" .*", "", ln); p <- sub("^[^ ]+ ", "", ln)
  if (sha256_file(file.path(run_dir, p)) != h) bad <- c(bad, p) }
if (length(bad)) stop("Run integrity check FAILED for: ", paste(bad, collapse = ", "))

cfg <- yaml::read_yaml(file.path(root, "collections/jobs/config.yml"))
run <- jsonlite::fromJSON(file.path(run_dir, "manifest.json"), simplifyVector = FALSE)
long <- read.csv(file.path(run_dir, "series_long.csv"), stringsAsFactors = FALSE)
long$date <- as.Date(long$date); long$value <- as.numeric(long$value)
reg <- load_registry(root, "jobs")
want <- a[which(a == "--charts") + 1]   # optional: build only these chart IDs (comma-separated)
if (length(want) && !is.na(want)) { w <- strsplit(want, ",")[[1]]; if (length(setdiff(w, names(reg)))) stop("Unknown chart(s): ", paste(setdiff(w, names(reg)), collapse = ", ")); reg <- reg[w] }

# G1 additive: auxiliary runs (comma-separated). Charts declaring aux_source are pending without a COMPLETE one.
source(file.path(root, "collections/jobs/R/sources/ces_revisions.R"))
aux <- list(); aux_arg <- a[which(a == "--aux-run") + 1]
if (length(aux_arg) && !is.na(aux_arg)) for (aid in strsplit(aux_arg, ",")[[1]]) { x <- load_ces_revisions_run(root, aid); aux[[x$manifest$kind]] <- x }

build_id <- new_id("build"); bdir <- file.path(root, "collections/jobs/work/builds", build_id)
create_immutable_dir(bdir)
code_files <- c(list.files(file.path(root, "collections/jobs/R"), recursive = TRUE, full.names = TRUE),
                list.files(file.path(root, "collections/jobs/charts"), full.names = TRUE),
                file.path(root, "collections/jobs/config.yml"), file.path(root, "public/site/renderer.js"),
                list.files(file.path(root, "collections/jobs/python"), pattern = "\\.(py|txt)$", full.names = TRUE))
code_hash <- vapply(code_files, sha256_file, character(1))
names(code_hash) <- sub(paste0(root, "/"), "", code_files, fixed = TRUE)

results <- list()
for (id in names(reg)) {
  ch <- reg[[id]]
  if (!identical(ch$status, "migrated")) { results[[id]] <- list(status = "held", reason = ch$hold_reason %||% "not migrated"); next }
  if (!identical(run$chart_status[[id]], "current")) { results[[id]] <- list(status = "pending", reason = "inputs not current in this run"); next }
  ax <- NULL
  if (!is.null(ch$aux_source)) {   # G1 additive: chart depends on an auxiliary retained run
    ax <- aux[[ch$aux_source]]
    if (is.null(ax)) { results[[id]] <- list(status = "pending", reason = paste0("needs an auxiliary ", ch$aux_source, " run (--aux-run)")); next }
    # The archived run keeps its full-table verdict. For an SA-only chart,
    # recheck a stale table against the series it uses, then reconcile to CES levels in build_chart.
    usable <- identical(ax$manifest$status, "complete")
    if (identical(ax$manifest$status, "stale") && identical(ch$seasonal, "SA") && !is.null(ax$revisions)) {
      checks <- validate_revisions(ax$revisions, as.Date(paste0(run$reference_month, "-01")), sa_chart_only = TRUE)
      usable <- !any(checks$level == "error")
      if (usable) message(id, ": SA checks passed; full-table findings retained in ", ax$manifest$run_id)
    }
    if (!usable) { results[[id]] <- list(status = "pending", reason = paste0("auxiliary run ", ax$manifest$run_id, " is ", ax$manifest$status, ": ",
      paste(vapply(ax$manifest$findings, \(f) f$message %||% "", character(1)), collapse = " | "))); next }
    if (!identical(ax$manifest$reference_month, run$reference_month)) { results[[id]] <- list(status = "pending", reason = paste0("reference month mismatch: main run ", run$reference_month, ", ", ch$aux_source, " run ", ax$manifest$reference_month)); next }
  }
  out <- tryCatch({
    env <- new.env(parent = globalenv()); source(file.path(root, "collections/jobs/R/calculations", ch$calc), local = env)
    if ("aux" %in% names(formals(env$build_chart))) env$build_chart(long, ch, cfg, run, aux = ax) else env$build_chart(long, ch, cfg, run)
  }, error = function(e) e)
  if (inherits(out, "error")) { msg <- conditionMessage(out)
    results[[id]] <- if (grepl("^PENDING:", msg)) list(status = "pending", reason = sub("^PENDING: ", "", msg)) else list(status = "failed", reason = msg); next }
  cdir <- file.path(bdir, "charts", id); dir.create(cdir, recursive = TRUE)
  # Display bridging (Mike, 2026-11-05): only the dates listed in config display.bridge_dates. Inject them into the spec and, when a
  # line chart really has that month missing, say so in the caption (the PNG uses the caption too).
  bd <- as.list(unlist(cfg$display$bridge_dates)); out$spec$bridge_dates <- bd
  line_keys <- c(if (identical(out$spec$type, "line")) vapply(out$spec$series, \(s) s$key, character(1)),
                 if (length(out$spec$overlay_lines)) vapply(out$spec$overlay_lines, \(s) s$key, character(1)))
  if (identical(out$spec$type, "month_lines") && length(bd) && !grepl("drawn straight", out$spec$caption %||% "")) {
    # rows are {month, y<YEAR>}; a bridged date is hit when that year's series has no value in that calendar month
    mh <- unlist(lapply(unlist(bd), \(d) { yr <- substr(d, 1, 4); mo <- as.integer(substr(d, 6, 7)); k <- paste0("y", yr)
      row <- Filter(\(r) identical(as.integer(r$month), mo), out$spec$data)
      if (length(row) && k %in% vapply(out$spec$series, \(x) x$key, character(1)) && is.null(row[[1]][[k]])) d }))
    if (length(mh)) out$spec$caption <- paste0(out$spec$caption, " The line is drawn straight across the missing ", if (length(mh) > 1) "months" else "month", " for display only.")
  }
  if (length(bd) && length(line_keys) && !grepl("drawn straight", out$spec$caption %||% "")) {
    hit <- unlist(lapply(out$spec$data, \(r) if (r$date %in% unlist(bd) && all(vapply(line_keys, \(k) is.null(r[[k]]), logical(1)))) r$date))
    if (length(hit)) {
      note <- paste0(" The line is drawn straight across the missing ", if (length(hit) > 1) "months" else "month", " for display only.")
      cap <- out$spec$caption
      out$spec$caption <- if (grepl("No observation for [^.]*\\.", cap)) sub("(No observation for [^.]*\\.)", paste0("\\1", note), cap)
                          else if (grepl("unavailable[^.]*\\.", cap)) sub("(unavailable[^.]*\\.)", paste0("\\1", note), cap)
                          else paste0(cap, note)
    }
  }
  # Drop LEADING rows where every plotted series is empty (e.g. history that a shared pull fetched for another chart). They plot nothing,
  # but would make the "Max" window start years before the chart's own data. Only date-keyed specs; interior gaps are never touched.
  if (length(out$spec$data) && !is.null(out$spec$data[[1]]$date) && length(out$spec$series)) {
    skeys <- vapply(out$spec$series, \(s) s$key, character(1))
    has_val <- vapply(out$spec$data, \(r) any(vapply(skeys, \(k) !is.null(r[[k]]), logical(1))), logical(1))
    if (any(has_val) && !has_val[1]) out$spec$data <- out$spec$data[seq(which(has_val)[1], length(has_val))]
  }
  write_json_pretty(out$spec, file.path(cdir, "spec.json"))
  write.csv(out$csv, file.path(cdir, "data.csv"), row.names = FALSE)
  write_json_pretty(list(id = id, method_version = ch$method_version, series = lapply(ch$series, \(s) s$id),
    seasonal = ch$seasonal, units = ch$units, population = ch$population, run_id = run_id,
    aux_run_id = if (!is.null(ax)) ax$manifest$run_id else NULL,
    summary = out$summary), file.path(cdir, "metadata.json"))
  results[[id]] <- list(status = "built", summary = out$summary)
}

manifest <- list(build_id = build_id, run_id = run_id, built_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  run_status = run$status, run_note = run$note, r_version = R.version.string,
  packages = as.list(vapply(c("dplyr", "tidyr", "jsonlite", "yaml", "lubridate"), \(p) as.character(packageVersion(p)), character(1))),
  code_sha256 = as.list(code_hash), results = results,
  aux_runs = lapply(aux, \(x) list(run_id = x$manifest$run_id, kind = x$manifest$kind, status = x$manifest$status, reference_month = x$manifest$reference_month, sha256sums_sha256 = x$sums_sha256)))
write_json_pretty(manifest, file.path(bdir, "manifest.json"))

# Tweet opener (ported from legacy 01_initial_tweet.R; Mike asked for it, 2026-11-05). Built only from numbers already
# validated in the chart summaries, and only when payrolls and the unemployment rate refer to the SAME month.
tweet <- NULL
pr <- results[["jobs-payroll-revisions"]]; ur <- results[["jobs-unemployment-rate"]]
if (identical(pr$status, "built") && identical(ur$status, "built") &&
    identical(pr$summary$latest_observation, ur$summary$latest_observation)) {
  jobs_k <- pr$summary$latest_first_estimate_k; rev_k <- pr$summary$prior_two_months_revision_k
  mon <- format(as.Date(paste0(pr$summary$latest_observation, "-01")), "%B %Y")
  tweet <- paste0(mon, " jobs report: ", format(abs(round(jobs_k)), big.mark = ","), "k jobs ",
    if (jobs_k < 0) "lost" else "added", ", unemployment at ", sprintf("%.2f%%", ur$summary$unrate_pct), ". ",
    "Prior two months ", if (rev_k < 0) "revised down" else "revised up", " ", format(abs(round(rev_k)), big.mark = ","), "k.",
    "\n\nLet's dig in. /1")
  writeLines(tweet, file.path(bdir, "tweet_opener.txt"))
}

# Short change report. First run: no prior published edition exists to compare with.
rep <- c(sprintf("# Build %s", build_id), sprintf("Run: %s (reference %s, status %s)", run_id, run$reference_month, run$status),
         if (!is.na(run$note %||% NA)) paste("Note:", run$note),
         "Comparison with prior published edition: unavailable (no published edition yet).", "")
for (id in names(results)) { r <- results[[id]]
  rep <- c(rep, if (r$status == "built") sprintf("- %s: built. %s", id, paste(names(r$summary), unlist(r$summary), sep = "=", collapse = ", "))
                else sprintf("- %s: %s (%s)", id, toupper(r$status), r$reason)) }
if (!is.null(tweet)) {
  rep <- c(rep, "", "Tweet opener (check against the BLS release before posting):", "", paste0("> ", strsplit(tweet, "\n")[[1]]))
} else {
  rep <- c(rep, "", "Tweet opener: not generated (payrolls and unemployment chart missing, pending, or for different months).")
}
writeLines(rep, file.path(bdir, "report.md"))
hashes <- vapply(list.files(bdir, recursive = TRUE), \(p) sha256_file(file.path(bdir, p)), character(1))
writeLines(paste(hashes, names(hashes)), file.path(bdir, "SHA256SUMS"))
lock_dir(bdir)
cat(paste(rep, collapse = "\n"), "\n\nBuild:", build_id, "\nNext: Rscript collections/jobs/scripts/preview.R --build-id", build_id, "\n")
