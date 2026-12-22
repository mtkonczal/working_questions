#!/usr/bin/env Rscript
# Prune large IPUMS raw microdata (.dat.gz) from older runs and transient extract_cache,
# keeping ONLY the latest complete non-rehearsal run's raw extracts on disk.
#
# Older runs retain all collapsed CSV tables, DDI XML codebooks, bls_aux_raw.json, and
# manifest.json, and their SHA256SUMS are regenerated + re-locked so verify_sums() still passes.
#
# Usage:
#   Rscript collections/ipums/scripts/prune_raw.R [--dry-run]
#     [--runs-dir DIR] [--cache-dir DIR] [--latest-file FILE]

suppressPackageStartupMessages({
  library(jsonlite)
})

parse_args <- function(args) {
  out <- list(dry_run = FALSE, runs_dir = NULL, cache_dir = NULL, latest_file = NULL)
  i <- 1L
  while (i <= length(args)) {
    a <- args[i]
    if (a == "--dry-run") {
      out$dry_run <- TRUE
    } else if (a == "--runs-dir" && i < length(args)) {
      i <- i + 1L; out$runs_dir <- args[i]
    } else if (a == "--cache-dir" && i < length(args)) {
      i <- i + 1L; out$cache_dir <- args[i]
    } else if (a == "--latest-file" && i < length(args)) {
      i <- i + 1L; out$latest_file <- args[i]
    } else {
      stop("Unknown argument: ", a)
    }
    i <- i + 1L
  }
  out
}

has_raw_dat <- function(run_dir) {
  a <- list.files(file.path(run_dir, "raw", "extract_a"), pattern = "\\.dat\\.gz$", full.names = TRUE)
  b <- list.files(file.path(run_dir, "raw", "extract_b"), pattern = "\\.dat\\.gz$", full.names = TRUE)
  length(a) > 0L && length(b) > 0L
}

find_raw_dat <- function(run_dir) {
  raw_dir <- file.path(run_dir, "raw")
  if (!dir.exists(raw_dir)) return(character(0))
  list.files(raw_dir, pattern = "\\.dat\\.gz$", recursive = TRUE, full.names = TRUE)
}

fmt_mb <- function(bytes) sprintf("%.1f MB", bytes / (1024 * 1024))

prune_ipums_raw <- function(runs_dir, cache_dir, latest_file = NULL, dry_run = FALSE) {
  if (!dir.exists(runs_dir)) {
    cat("No runs directory found:", runs_dir, "\n")
    return(invisible(list(kept = character(0), pruned_runs = character(0), pruned_caches = character(0), bytes_freed = 0)))
  }

  run_dirs <- sort(list.dirs(runs_dir, full.names = TRUE, recursive = FALSE))
  run_dirs <- run_dirs[grepl("^run-", basename(run_dirs))]

  # Identify complete non-rehearsal runs that hold full raw extract A + B .dat.gz files
  complete_with_raw <- character(0)
  for (rd in run_dirs) {
    mp <- file.path(rd, "manifest.json")
    if (!file.exists(mp)) next
    m <- tryCatch(jsonlite::read_json(mp), error = function(e) NULL)
    if (is.null(m)) next
    if (identical(m$status, "complete") && !isTRUE(m$rehearsal) && has_raw_dat(rd)) {
      complete_with_raw <- c(complete_with_raw, basename(rd))
    }
  }

  if (!length(complete_with_raw)) {
    stop("Refusing to prune: no complete non-rehearsal IPUMS run holds both raw extract A and B .dat.gz files.")
  }

  # Keep the newest complete non-rehearsal run with raw data, plus latest.txt run if it also holds raw data
  keep <- tail(sort(complete_with_raw), 1L)
  if (!is.null(latest_file) && file.exists(latest_file)) {
    txt <- paste(readLines(latest_file, warn = FALSE), collapse = " ")
    m <- regmatches(txt, regexpr("run-[0-9TZ]+-[0-9a-f]+", txt))
    if (length(m) == 1L && nzchar(m) && m %in% complete_with_raw) {
      keep <- unique(c(keep, m))
    }
  }

  cat("Keeping raw .dat.gz in latest run(s):", paste(keep, collapse = ", "), "\n")

  pruned_runs <- character(0)
  bytes_freed <- 0

  for (rd in run_dirs) {
    rid <- basename(rd)
    if (rid %in% keep) next
    dats <- find_raw_dat(rd)
    if (!length(dats)) next
    sz <- sum(file.info(dats)$size, na.rm = TRUE)
    cat(sprintf("%s %s: %d raw .dat.gz file(s) (%s)\n",
                if (dry_run) "[dry-run] Would prune" else "Pruning", rid, length(dats), fmt_mb(sz)))
    if (!dry_run) {
      unlock_dir(rd)
      ok <- file.remove(dats)
      if (!all(ok)) stop("Failed to delete raw files in ", rd)
      mp <- file.path(rd, "manifest.json")
      if (file.exists(mp)) {
        m <- jsonlite::read_json(mp)
        m$raw_pruned_utc <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
        write_json_pretty(m, mp)
      }
      write_sums(rd)
      lock_dir(rd)
    }
    pruned_runs <- c(pruned_runs, rid)
    bytes_freed <- bytes_freed + sz
  }

  pruned_caches <- character(0)
  if (!is.null(cache_dir) && dir.exists(cache_dir)) {
    caches <- sort(list.dirs(cache_dir, full.names = TRUE, recursive = FALSE))
    for (cd in caches) {
      all_f <- list.files(cd, recursive = TRUE, full.names = TRUE, all.files = TRUE)
      all_f <- all_f[!dir.exists(all_f)]
      sz <- if (length(all_f)) sum(file.info(all_f)$size, na.rm = TRUE) else 0
      cat(sprintf("%s cache %s (%s)\n",
                  if (dry_run) "[dry-run] Would remove" else "Removing", basename(cd), fmt_mb(sz)))
      if (!dry_run) {
        if (unlink(cd, recursive = TRUE, force = TRUE) != 0L) {
          stop("Failed to remove extract cache: ", cd)
        }
      }
      pruned_caches <- c(pruned_caches, basename(cd))
      bytes_freed <- bytes_freed + sz
    }
  }

  cat(sprintf("IPUMS raw cleanup %s: %d older run(s) pruned, %d cache dir(s) removed, %s freed.\n",
              if (dry_run) "(dry run)" else "complete",
              length(pruned_runs), length(pruned_caches), fmt_mb(bytes_freed)))

  invisible(list(kept = keep, pruned_runs = pruned_runs, pruned_caches = pruned_caches, bytes_freed = bytes_freed))
}

if (sys.nframe() == 0L) {
  script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
  coll_dir <- normalizePath(file.path(dirname(normalizePath(script)), ".."))
  source(file.path(coll_dir, "../_shared/R/utils.R"))
  source(file.path(coll_dir, "R/artifacts.R"))

  opts <- parse_args(commandArgs(trailingOnly = TRUE))
  runs_dir <- opts$runs_dir %||% file.path(coll_dir, "data", "runs")
  cache_dir <- opts$cache_dir %||% file.path(coll_dir, "work", "extract_cache")
  latest_file <- opts$latest_file %||% file.path(coll_dir, "work", "latest.txt")
  prune_ipums_raw(runs_dir, cache_dir, latest_file, dry_run = opts$dry_run)
}
