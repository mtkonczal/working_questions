#!/usr/bin/env Rscript
# OFFLINE. Builds every eligible figure from ONE saved run into a new immutable build under collections/pce/work/builds/<build-id>/.
# Never touches the network. Usage: Rscript collections/pce/scripts/build.R --run-id <run-id> [--charts id1,id2]
# Also writes contribution_table.csv (the table's numbers, both windows) and report.md.

suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(readr) })
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R")); for (f in c("snapshot", "calc", "charts", "checks")) source(file.path(root, "collections/pce/R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
run_id <- getarg("--run-id") %||% stop("--run-id is required")
t0 <- Sys.time()
run_dir <- file.path(root, "collections/pce/data/runs", run_id)
if (!dir.exists(run_dir)) stop("Run not found: ", run_id)
bad <- verify_run_hashes(run_dir); if (length(bad)) stop("Run integrity check FAILED for: ", paste(bad, collapse = ", "))
cfg <- yaml::read_yaml(file.path(root, "collections/pce/config.yml")); run <- load_run(root, run_id); man <- run$manifest
ref <- as.Date(paste0(man$reference_month, "-01"))
reg <- load_registry(root, "pce")
if (!is.null(getarg("--charts"))) { w <- strsplit(getarg("--charts"), ",")[[1]]; if (length(setdiff(w, names(reg)))) stop("Unknown chart(s): ", paste(setdiff(w, names(reg)), collapse = ", ")); reg <- reg[w] }

# Resolves every configured series by code + line + label and stops the build if any of them skips a month (calc.R::assert_contiguous).
ctx <- make_context(run$tables, cfg, root, ref, man$tables)

build_id <- new_id("build"); bdir <- file.path(root, "collections/pce/work/builds", build_id); create_immutable_dir(bdir)
ok <- FALSE; on.exit(if (!ok && dir.exists(bdir)) { Sys.chmod(bdir, "0755"); unlink(bdir, recursive = TRUE) }, add = TRUE)   # a failed build leaves nothing behind
results <- list()
for (id in names(reg)) {
  ch <- reg[[id]]
  if (!identical(ch$status, "migrated")) { results[[id]] <- list(status = "held", reason = ch$hold_reason %||% "not migrated"); next }
  if (is.null(BUILDERS[[ch$calc]])) stop("No builder for calc '", ch$calc, "' (", id, ")")
  out <- tryCatch(BUILDERS[[ch$calc]](ctx, ch), error = function(e) conditionMessage(e))
  if (is.character(out)) { results[[id]] <- list(status = "pending", reason = out); next }
  tx <- check_chart_text(out$spec, cfg$display$byline); if (length(tx)) stop("Chart text standard violated in ", id, ": ", paste(tx, collapse = "; "), call. = FALSE)
  cdir <- file.path(bdir, "charts", id); dir.create(cdir, recursive = TRUE)
  write_json_pretty(out$spec, file.path(cdir, "spec.json")); write.csv(out$csv, file.path(cdir, "data.csv"), row.names = FALSE)
  write_json_pretty(list(id = id, calc = ch$calc, params = ch$params, seasonal = ch$seasonal, units = ch$units, basket = ch$basket, denominator = ch$denominator,
    horizon = ch$horizon, weight_column = ch$weight_column, source = ch$source, series = as.list(series_for_chart(ctx, ch)), run_id = run_id, summary = out$summary), file.path(cdir, "metadata.json"))
  results[[id]] <- list(status = "built", summary = out$summary)
}

# The contribution table is also written as contribution_table.csv (both window variants, fractions; x100 for display). The figures themselves
# (pce-contribution-table, -12m) are built above through the shared renderer's table type.
tab <- tryCatch(contribution_table(ctx), error = function(e) conditionMessage(e))
if (is.list(tab) && tab$latest == ref) {
  out <- tab$table; names(out) <- c("row", "past_1_month", "past_3_months", "past_6_months", "past_12_months", "since_prior_december", "dec2023_to_dec2024", "dec2017_to_dec2019")
  out$latest_month <- format(tab$latest, "%Y-%m"); out$since_label <- tab$since_label
  write.csv(out, file.path(bdir, "contribution_table.csv"), row.names = FALSE)
  table_note <- sprintf("written (latest month %s)", format(tab$latest, "%Y-%m"))
} else table_note <- paste("NOT written:", if (is.character(tab)) tab else paste0("latest month ", format(tab$latest, "%Y-%m"), " is not the reference month"))

manifest <- list(build_id = build_id, run_id = run_id, reference_month = man$reference_month, built_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  run_status = man$status, rehearsal = isTRUE(man$rehearsal), run_note = man$note, retrieved_utc = man$retrieved_utc, r_version = R.version.string,
  packages = as.list(vapply(c("dplyr", "tidyr", "readr", "jsonlite", "yaml"), \(p) as.character(packageVersion(p)), character(1))),
  code_sha256 = as.list({ fs <- c(list.files(file.path(root, "collections/pce/R"), full.names = TRUE), list.files(file.path(root, "collections/pce/charts"), full.names = TRUE),
      file.path(root, "collections/pce/config.yml"), file.path(root, "public/site/renderer.js"))
    h <- vapply(fs, sha256_file, ""); names(h) <- sub(paste0(root, "/"), "", fs, fixed = TRUE); h }),
  contribution_table = table_note, results = results, build_seconds = round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1))
write_json_pretty(manifest, file.path(bdir, "manifest.json"))

rep <- c(sprintf("# Build %s", build_id), sprintf("Run: %s (reference %s, status %s%s)", run_id, man$reference_month, man$status, if (isTRUE(man$rehearsal)) ", REHEARSAL" else ""),
  if (!is.null(man$note)) paste("Note:", man$note), paste("Contribution table:", table_note), "")
for (id in names(results)) { r <- results[[id]]
  rep <- c(rep, if (r$status == "built") sprintf("- %s: built. %s", id, paste(names(r$summary), vapply(r$summary, \(x) paste(unlist(x), collapse = "/"), ""), sep = "=", collapse = ", "))
                else sprintf("- %s: %s (%s)", id, toupper(r$status), r$reason)) }
writeLines(rep, file.path(bdir, "report.md"))
hashes <- vapply(list.files(bdir, recursive = TRUE), \(p) sha256_file(file.path(bdir, p)), ""); writeLines(paste(hashes, names(hashes)), file.path(bdir, "SHA256SUMS")); lock_dir(bdir); ok <- TRUE
cat(sprintf("Build: %s\nRun: %s (reference %s%s)\nBuilt: %d  pending: %d  held: %d\nContribution table: %s\nReport: %s\nNext: collections/pce/scripts/preview.sh   (writes collections/pce/work/preview/index.html and library.html from the newest build)\n",
  build_id, run_id, man$reference_month, if (isTRUE(man$rehearsal)) ", REHEARSAL" else "", sum(vapply(results, \(r) r$status == "built", TRUE)),
  sum(vapply(results, \(r) r$status == "pending", TRUE)), sum(vapply(results, \(r) r$status == "held", TRUE)), table_note, file.path(bdir, "report.md")))
for (id in names(results)) if (results[[id]]$status == "pending") cat(sprintf("  %s: PENDING (%s)\n", id, results[[id]]$reason))
