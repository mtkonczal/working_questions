#!/usr/bin/env Rscript
# OFFLINE. Confirms that an immigration run (CES flat files) and a jobs run (BLS API) hold the same payroll vintage.
# Usage: Rscript collections/immigration/scripts/crosscheck_jobs.R --run-id <immigration run> --jobs-run <jobs run>
# Why: the two collections pull CES separately. If one pull lands before a BLS update and the other after (or one is a month behind), the jobs
# briefing and the immigration question would show different payroll numbers on the same day. This compares the published aggregates month by month.
# Compared: total nonfarm (CES0000000001) and, when the jobs run carries it, total private (CES0500000001); all employees, thousands, seasonally adjusted.
# Exit 0: every overlapping month matches exactly and both runs end on the same month. Exit 1: any difference (printed). Exit 2: bad arguments or missing files.
suppressPackageStartupMessages(library(dplyr))
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
bail <- function(msg) { cat("CROSS-CHECK NOT RUN:", msg, "\n"); quit(status = 2) }
imm_run <- getarg("--run-id"); jobs_run <- getarg("--jobs-run")
if (is.null(imm_run) || is.null(jobs_run)) bail("--run-id <immigration run> and --jobs-run <jobs run> are both required.")
imm_file <- file.path(root, "collections/immigration/data/runs", imm_run, "aggregates.csv")
jobs_file <- file.path(root, "collections/jobs/data/runs", jobs_run, "series_long.csv")
if (!file.exists(imm_file)) bail(paste("missing", imm_file))
if (!file.exists(jobs_file)) bail(paste("missing", jobs_file))

ids <- c(total_nonfarm = "CES0000000001", total_private = "CES0500000001")
imm <- read.csv(imm_file, stringsAsFactors = FALSE) |> dplyr::transmute(series, date = as.Date(date), immigration = value)
# The jobs run repeats a series once per chart that requests it: keep one row per series and month, and refuse rows that disagree with each other.
jobs <- read.csv(jobs_file, stringsAsFactors = FALSE) |> dplyr::filter(series_id %in% ids) |>
  dplyr::transmute(series = names(ids)[match(series_id, ids)], date = as.Date(date), jobs = value) |> dplyr::distinct()
if (anyDuplicated(jobs[c("series", "date")])) bail("the jobs run holds two different values for the same series and month.")
if (!"total_nonfarm" %in% jobs$series) bail("the jobs run has no CES0000000001 (total nonfarm).")

both <- dplyr::inner_join(imm, jobs, by = c("series", "date")) |> dplyr::mutate(diff = immigration - jobs)
ends <- dplyr::full_join(imm |> dplyr::group_by(series) |> dplyr::summarise(immigration_end = max(date)),
                         jobs |> dplyr::group_by(series) |> dplyr::summarise(jobs_end = max(date)), by = "series") |> dplyr::filter(!is.na(jobs_end))
cat("Payroll cross-check: immigration", imm_run, "against jobs", jobs_run, "\n")
for (s in unique(both$series)) { b <- both[both$series == s, ]; e <- ends[ends$series == s, ]
  cat(sprintf("  %-14s %d months compared (%s to %s); newest: immigration %s = %s, jobs %s = %s\n", s, nrow(b), format(min(b$date), "%Y-%m"), format(max(b$date), "%Y-%m"),
    format(e$immigration_end, "%Y-%m"), format(imm$immigration[imm$series == s & imm$date == e$immigration_end], big.mark = ","),
    format(e$jobs_end, "%Y-%m"), format(jobs$jobs[jobs$series == s & jobs$date == e$jobs_end], big.mark = ","))) }
bad <- both[is.na(both$diff) | both$diff != 0, ]; late <- ends[ends$immigration_end != ends$jobs_end, ]
if (nrow(bad) || nrow(late) || !nrow(both)) {
  cat("CROSS-CHECK FAILED: the two runs are not the same payroll vintage.\n")
  if (!nrow(both)) cat("  No overlapping months.\n")
  if (nrow(late)) { cat("  The runs end on different months:\n"); print(as.data.frame(late), row.names = FALSE) }
  if (nrow(bad)) { cat(sprintf("  %d month(s) differ (thousands). Newest first:\n", nrow(bad))); print(utils::head(as.data.frame(bad[order(bad$date, decreasing = TRUE), ]), 12), row.names = FALSE) }
  quit(status = 1)
}
cat("CROSS-CHECK PASSED: every overlapping month matches exactly.\n")
