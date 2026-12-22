#!/usr/bin/env Rscript
# Self-contained monthly IPUMS CPS refresh: pulls Extract A (1989+) & Extract B (2011+)
# via ipumsr + auxiliary BLS series (CUUR0000SA0 and official native-born prime-age EPOP),
# collapses all aggregate tables for collections/ipums and downstream collections/deportations,
# and installs an immutable, SHA-256-verified run under collections/ipums/data/runs/<run-id>/.
#
# Usage:
#   Rscript collections/ipums/scripts/refresh.R --reference-month YYYY-MM [--rehearsal] [--cache-dir DIR]

parse_args <- function(args) {
  out <- list(reference_month = NULL, rehearsal = FALSE, cache_dir = NULL)
  i <- 1L
  while (i <= length(args)) {
    if (args[i] == "--reference-month" && i < length(args)) {
      out$reference_month <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--rehearsal") {
      out$rehearsal <- TRUE; i <- i + 1L
    } else if (args[i] == "--cache-dir" && i < length(args)) {
      out$cache_dir <- args[i + 1L]; i <- i + 2L
    } else {
      stop("Unknown argument: ", args[i])
    }
  }
  if (is.null(out$reference_month) || !grepl("^[0-9]{4}-(0[1-9]|1[0-2])$", out$reference_month)) {
    stop("Usage: Rscript collections/ipums/scripts/refresh.R --reference-month YYYY-MM [--rehearsal] [--cache-dir DIR]")
  }
  out
}

clone_or_copy <- function(src, dst) {
  dir.create(dirname(dst), recursive = TRUE, showWarnings = FALSE)
  # APFS copy-on-write clone keeps separate inodes (so lock_dir never mutates cache) with zero extra disk blocks.
  rc <- suppressWarnings(system2("cp", c("-c", src, dst), stdout = FALSE, stderr = FALSE))
  if (!identical(rc, 0L)) {
    if (!file.copy(src, dst, overwrite = TRUE)) stop("Failed to copy ", src, " -> ", dst)
  }
}

main <- function() {
  opts <- parse_args(commandArgs(trailingOnly = TRUE))
  ref <- opts$reference_month
  root <- find_project_root()
  coll <- file.path(root, "collections/ipums")
  support_dir <- file.path(coll, "support")

  source(file.path(coll, "R/artifacts.R"))
  source(file.path(coll, "R/extract.R"))
  source(file.path(coll, "R/collapse.R"))

  id <- new_id("run")
  dest <- file.path(coll, "data/runs", id)
  stage <- file.path(dirname(dest), paste0(".", id))
  create_immutable_dir(stage)
  on.exit(if (dir.exists(stage)) { Sys.chmod(stage, "0755"); unlink(stage, recursive = TRUE) }, add = TRUE)

  raw_dir <- file.path(stage, "raw")
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE)

  # 1. Obtain raw extracts + auxiliary BLS series (from --cache-dir if supplied, else network pull)
  extract_meta <- NULL
  if (!is.null(opts$cache_dir)) {
    cdir <- normalizePath(opts$cache_dir, mustWork = TRUE)
    ddi_a_src <- list.files(file.path(cdir, "extract_a"), pattern = "\\.xml$", full.names = TRUE)[1L]
    ddi_b_src <- list.files(file.path(cdir, "extract_b"), pattern = "\\.xml$", full.names = TRUE)[1L]
    if (is.na(ddi_a_src) || is.na(ddi_b_src)) stop("Cache dir missing extract_a or extract_b XML: ", cdir)
    for (f in list.files(file.path(cdir, "extract_a"), full.names = TRUE)) {
      clone_or_copy(f, file.path(raw_dir, "extract_a", basename(f)))
    }
    for (f in list.files(file.path(cdir, "extract_b"), full.names = TRUE)) {
      clone_or_copy(f, file.path(raw_dir, "extract_b", basename(f)))
    }
    ddi_a <- file.path(raw_dir, "extract_a", basename(ddi_a_src))
    ddi_b <- file.path(raw_dir, "extract_b", basename(ddi_b_src))

    cpi_src <- file.path(cdir, "cpi_nsa.csv")
    epop_src <- file.path(cdir, "fig2_prime_epop_native_official.csv")
    if (file.exists(cpi_src) && file.exists(epop_src)) {
      cpi_nsa <- read.csv(cpi_src, stringsAsFactors = FALSE)
      epop_official <- read.csv(epop_src, stringsAsFactors = FALSE)
      raw_bls <- file.path(cdir, "bls_aux_raw.json")
      if (file.exists(raw_bls)) file.copy(raw_bls, file.path(raw_dir, "bls_aux_raw.json"))
    } else {
      bls <- fetch_aux_bls(ref, file.path(raw_dir, "bls_aux_raw.json"))
      cpi_nsa <- bls$cpi_nsa
      epop_official <- bls$native_prime_epop_official
    }
    em_path <- file.path(cdir, "extract_meta.json")
    if (file.exists(em_path)) extract_meta <- jsonlite::read_json(em_path)
  } else {
    dl <- download_ipums_pair(ref, raw_dir)
    if (identical(dl$status, "not_posted")) {
      cat(sprintf("IPUMS CPS basic monthly sample for %s is not posted yet.\n", ref))
      # Explicitly clean stage before quit() since quit() bypasses on.exit().
      if (dir.exists(stage)) { Sys.chmod(stage, "0755"); unlink(stage, recursive = TRUE) }
      quit(save = "no", status = 75L)
    }
    ddi_a <- dl$extract_a$ddi
    ddi_b <- dl$extract_b$ddi
    extract_meta <- dl
    bls <- fetch_aux_bls(ref, file.path(raw_dir, "bls_aux_raw.json"))
    cpi_nsa <- bls$cpi_nsa
    epop_official <- bls$native_prime_epop_official
  }

  # 2. Collapse Extract A and Extract B in production mode
  cat(sprintf("Collapsing Extract A (%s) through %s...\n", basename(ddi_a), ref))
  res_a <- collapse_extract_a(ddi_a, ref, mode = "production")
  cat(sprintf("Collapsing Extract B (%s) through %s...\n", basename(ddi_b), ref))
  res_b <- collapse_extract_b(ddi_b, ref, cpi_nsa = cpi_nsa, support_dir = support_dir, mode = "production")

  tables <- c(res_a, res_b, list(
    cpi_nsa = cpi_nsa,
    fig2_prime_epop_native_official = epop_official
  ))

  # 3. Write all aggregate CSVs + frozen annual telework table
  sources <- list()
  for (nm in names(tables)) {
    out_csv <- file.path(stage, paste0(nm, ".csv"))
    data.table::fwrite(tables[[nm]], out_csv)
    sources[[nm]] <- list(
      file = basename(out_csv),
      sha256 = sha256_file(out_csv),
      rows = nrow(tables[[nm]]),
      vintage = sprintf("IPUMS CPS through %s", ref)
    )
  }

  # Frozen annual telework table (2023-2025; refreshed only after December survey)
  tel_src <- file.path(support_dir, "telework.csv")
  tel_dst <- file.path(stage, "telework.csv")
  if (!file.copy(tel_src, tel_dst)) stop("Failed to copy frozen telework.csv")
  sources[["telework"]] <- list(
    file = "telework.csv",
    sha256 = sha256_file(tel_dst),
    rows = nrow(read.csv(tel_dst, check.names = FALSE)),
    vintage = "Frozen annual CPS telework table (2023-2025)"
  )

  # Record relative paths to raw DDI XMLs (used by Lab ai-occupations)
  raw_ddi_a_rel <- sub(paste0("^", normalizePath(stage), "/"), "", normalizePath(ddi_a))
  raw_ddi_b_rel <- sub(paste0("^", normalizePath(stage), "/"), "", normalizePath(ddi_b))

  stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  manifest <- list(
    run_id = id,
    status = "complete",
    reference_month = ref,
    rehearsal = isTRUE(opts$rehearsal),
    retrieved_utc = stamp,
    note = if (isTRUE(opts$rehearsal)) "REHEARSAL IPUMS CPS pull (practice run, never published)."
           else sprintf("Self-contained IPUMS CPS basic monthly pull through %s.", ref),
    raw = list(
      extract_a_ddi = raw_ddi_a_rel,
      extract_b_ddi = raw_ddi_b_rel,
      extract_a_number = extract_meta$extract_a$number,
      extract_b_number = extract_meta$extract_b$number
    ),
    sources = sources
  )
  write_json_pretty(manifest, file.path(stage, "manifest.json"))
  write_sums(stage)

  if (!file.rename(stage, dest)) stop("Failed to install run: ", dest)
  lock_dir(dest)
  cat("Run:", id, "\n")
}

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
source(file.path(dirname(normalizePath(script)), "../../_shared/R/utils.R"))
main()
