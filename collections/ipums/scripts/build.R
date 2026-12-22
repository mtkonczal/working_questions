#!/usr/bin/env Rscript
# Build a draft or release briefing and chart library from an explicit local input run.
# Enforces per-chart staleness / allowed-lag checks across ALL 25 charts (core and library).
month_diff <- function(ym_a, ym_b) {
  ya <- as.integer(substr(ym_a, 1L, 4L)); ma <- as.integer(substr(ym_a, 6L, 7L))
  yb <- as.integer(substr(ym_b, 1L, 4L)); mb <- as.integer(substr(ym_b, 6L, 7L))
  (ya - yb) * 12L + (ma - mb)
}

main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 2L || args[1] != "--run-id" || !grepl("^run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$", args[2]))
    stop("Usage: Rscript collections/ipums/scripts/build.R --run-id RUN_ID")
  root <- find_project_root()
  coll <- file.path(root, "collections/ipums")
  source(file.path(root, "collections/_shared/R/registry.R"))
  source(file.path(root, "collections/cpi/R/checks.R"), local = TRUE) # shared editorial checks used by this build
  source(file.path(coll, "R/artifacts.R"), local = TRUE)
  source(file.path(coll, "R/charts.R"), local = TRUE)

  run_dir <- file.path(coll, "data/runs", args[2])
  verify_sums(run_dir)
  run <- jsonlite::read_json(file.path(run_dir, "manifest.json"))
  stopifnot(identical(run$run_id, args[2]), identical(run$status, "complete"),
            grepl("^[0-9]{4}-(0[1-9]|1[0-2])$", run$reference_month))
  tables <- lapply(run$sources, function(s) read.csv(file.path(run_dir, s$file), check.names = FALSE))
  reg <- load_registry(root, "ipums")
  is_rehearsal <- isTRUE(run$rehearsal)
  legacy_expected <- run$expected_core_ends

  id <- new_id("build")
  dest <- file.path(coll, "work/builds", id)
  stage <- file.path(dirname(dest), paste0(".", id))
  create_immutable_dir(stage)
  on.exit(if (dir.exists(stage)) { Sys.chmod(stage, "0755"); unlink(stage, recursive = TRUE) }, add = TRUE)
  results <- list()
  for (ch in reg[order(vapply(reg, function(x) x$seq, 0))]) {
    out <- tryCatch(BUILDERS[[ch$calc]](tables[[ch$source]], ch, run$reference_month),
                    error = function(e) stop(ch$id, ": ", conditionMessage(e), call. = FALSE))
    if (out$latest > run$reference_month) {
      stop(ch$id, ": latest observation ", out$latest, " is after reference month ", run$reference_month)
    }

    # Per-chart freshness enforcement on ALL 25 charts (core + library)
    if (!is.null(legacy_expected)) {
      # Legacy pilot run compatibility
      exp_end <- legacy_expected[[ch$id]]
      if (!is.null(exp_end) && out$latest != exp_end) {
        stop(ch$id, ": unexpected coverage end ", out$latest, " for ", run$reference_month)
      }
    } else {
      allowed_lag <- ch$max_lag_months
      if (identical(allowed_lag, "annual")) {
        # Frozen annual chart (telework): must cover at least prior calendar year
        min_yr <- as.integer(substr(run$reference_month, 1L, 4L)) - 1L
        if (as.integer(substr(out$latest, 1L, 4L)) < min_yr) {
          stop(ch$id, ": annual chart ends in ", out$latest, ", older than ", min_yr)
        }
      } else {
        max_lag <- if (is.null(allowed_lag)) 0L else as.integer(allowed_lag)
        lag <- month_diff(run$reference_month, out$latest)
        if (lag < 0L || lag > max_lag) {
          stop(ch$id, ": stale observation ", out$latest, " for reference month ", run$reference_month,
               " (lag ", lag, " months > allowed ", max_lag, ")")
        }
      }
    }

    if (identical(ch$tier, "core") && out$spec$type == "line") {
      ends <- tapply(substr(out$csv$date[is.finite(out$csv$value)], 1L, 7L),
                     out$csv$series[is.finite(out$csv$value)], max)
      if (any(ends != out$latest)) stop(ch$id, ": a core series ends before ", out$latest)
    }
    if (ch$units == "percent" && ch$calc != "wages") {
      values <- out$csv$value %||% out$csv$share
      if (any(values < 0 | values > 100, na.rm = TRUE)) stop(ch$id, ": rate outside [0, 100]")
    }

    cap <- out$caption %||% ch$caption
    spec <- c(list(schema = 1L, id = ch$id, title = ch$title_neutral,
                   subtitle = ch$subtitle, caption = cap,
                   y = out$spec$y %||% list(decimals = 1L, suffix = if (ch$units == "percent") "%" else "")),
              out$spec[setdiff(names(out$spec), "y")])
    violations <- check_chart_text(spec, "Mike Konczal")
    if (length(violations)) stop(ch$id, ": ", paste(violations, collapse = "; "))
    summary <- list(latest_observation = out$latest, rows = nrow(out$csv))
    dir <- file.path(stage, "charts", ch$id)
    dir.create(dir, recursive = TRUE)
    write_json_pretty(spec, file.path(dir, "spec.json"))
    write.csv(out$csv, file.path(dir, "data.csv"), row.names = FALSE)
    write_json_pretty(list(id = ch$id, source = run$sources[[ch$source]], measure = ch$units,
                           params = ch$params, run_id = run$run_id, summary = summary),
                      file.path(dir, "metadata.json"))
    results[[ch$id]] <- list(status = "built", summary = summary)
    cat(sprintf("%-43s %s  %5d rows\n", ch$id, out$latest, nrow(out$csv)))
  }

  # Write compact report.md for release handoff / inspection
  rep_lines <- c(
    sprintf("# IPUMS Build Report (%s)", run$reference_month),
    "",
    sprintf("- Build ID: `%s`", id),
    sprintf("- Run ID: `%s`", run$run_id),
    sprintf("- Rehearsal: `%s`", tolower(as.character(is_rehearsal))),
    sprintf("- Charts built: %d", length(results)),
    "",
    "| Chart | Latest | Rows |",
    "|---|---|---|",
    vapply(names(results), function(cid) {
      sprintf("| %s | %s | %d |", cid, results[[cid]]$summary$latest_observation, results[[cid]]$summary$rows)
    }, character(1L))
  )
  writeLines(rep_lines, file.path(stage, "report.md"))

  files <- c("config.yml", file.path("charts", list.files(file.path(coll, "charts"))))
  files <- c(files, "R/artifacts.R", "R/charts.R", "R/extract.R", "R/collapse.R",
             "scripts/refresh.R", "scripts/build.R")
  files <- files[file.exists(file.path(coll, files))]
  code_hashes <- setNames(lapply(file.path(coll, files), sha256_file), files)
  code_hashes[["public/site/renderer.js"]] <- sha256_file(file.path(root, "public/site/renderer.js"))
  write_json_pretty(list(build_id = id, run_id = run$run_id, reference_month = run$reference_month,
                        rehearsal = is_rehearsal,
                        retrieved_utc = run$retrieved_utc %||% run$imported_utc,
                        built_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"), run_status = run$status,
                        run_note = run$note, code_sha256 = code_hashes, results = results),
                    file.path(stage, "manifest.json"))
  write_sums(stage)
  if (!file.rename(stage, dest)) stop("Failed to install build: ", dest)
  lock_dir(dest)
  cat("Build:", id, "\nRun:", run$run_id, "\n")
}

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
source(file.path(dirname(normalizePath(script)), "../../_shared/R/utils.R"))
main()
