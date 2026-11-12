#!/usr/bin/env Rscript
# OFFLINE. Builds every migrated chart from ONE saved run into a new immutable build under collections/immigration/work/builds/<build-id>/.
# Usage: Rscript collections/immigration/scripts/build.R --run-id <run-id> [--charts id1,id2]
# The build stops if the shares file's SHA-256 changed, the run's hashes fail, or the run is not complete. A stale run can be built only with --rehearsal,
# and that build is marked rehearsal (previewable, never publishable). A failed build removes its own folder (top-level on.exit does not run in Rscript, hence tryCatch).
suppressPackageStartupMessages(library(dplyr))
root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/_shared/R/registry.R"))
for (f in c("shares", "ces", "checks", "calc", "charts")) source(file.path(root, "collections/immigration/R", paste0(f, ".R")))
a <- commandArgs(trailingOnly = TRUE); getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
run_id <- getarg("--run-id") %||% stop("--run-id is required"); t0 <- Sys.time()
run_dir <- file.path(root, "collections/immigration/data/runs", run_id); if (!dir.exists(run_dir)) stop("Run not found: ", run_id)
bad <- verify_run_hashes(run_dir); if (length(bad)) stop("Run integrity check FAILED for: ", paste(bad, collapse = ", "))
cfg <- yaml::read_yaml(file.path(root, "collections/immigration/config.yml")); run <- load_run(root, run_id); man <- run$manifest
reg <- load_registry(root, "immigration")
if (!is.null(getarg("--charts"))) { w <- strsplit(getarg("--charts"), ",")[[1]]; if (length(setdiff(w, names(reg)))) stop("Unknown chart(s): ", paste(setdiff(w, names(reg)), collapse = ", ")); reg <- reg[w] }
rehearsal <- assert_run_buildable(man, "--rehearsal" %in% a)
ctx <- make_context(run, cfg, root)     # verifies the shares hash and that every shares industry is in the data
build_id <- new_id("build"); bdir <- file.path(root, "collections/immigration/work/builds", build_id); create_immutable_dir(bdir)
ok <- FALSE
tryCatch({
results <- list()
for (id in names(reg)) {
  ch <- reg[[id]]
  if (!identical(ch$status, "migrated")) { results[[id]] <- list(status = "held", reason = ch$hold_reason %||% "not migrated"); next }
  if (is.null(BUILDERS[[ch$calc]])) stop("No builder for calc '", ch$calc, "' (", id, ")")
  out <- tryCatch(BUILDERS[[ch$calc]](ctx, ch), error = function(e) conditionMessage(e))
  if (is.character(out)) { results[[id]] <- list(status = "pending", reason = out); next }
  tx <- check_chart_text(out$spec, cfg$display$byline, caption_lines = 2); if (length(tx)) stop("Chart text standard violated in ", id, ": ", paste(tx, collapse = "; "), call. = FALSE)
  cdir <- file.path(bdir, "charts", id); dir.create(cdir, recursive = TRUE)
  write_json_pretty(out$spec, file.path(cdir, "spec.json")); write.csv(out$csv, file.path(cdir, "data.csv"), row.names = FALSE)
  write_json_pretty(list(id = id, calc = ch$calc, run_id = run_id, shares_sha256 = cfg$shares$sha256, latest_full_month = ym(ctx$lf), summary = out$summary), file.path(cdir, "metadata.json"))
  results[[id]] <- list(status = "built", summary = out$summary)
}
manifest <- list(build_id = build_id, run_id = run_id, reference_month = ym(ctx$lf), newest_month = man$newest_month, built_at = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  run_status = man$status, rehearsal = rehearsal, run_note = man$note, retrieved_utc = man$retrieved_utc, r_version = R.version.string, shares_sha256 = cfg$shares$sha256,
  packages = as.list(vapply(c("dplyr", "jsonlite", "yaml"), \(p) as.character(packageVersion(p)), character(1))),
  code_sha256 = as.list({ fs <- c(list.files(file.path(root, "collections/immigration/R"), full.names = TRUE), list.files(file.path(root, "collections/immigration/charts"), full.names = TRUE),
      file.path(root, "collections/immigration/config.yml"), file.path(root, "public/site/renderer.js")); h <- vapply(fs, sha256_file, ""); names(h) <- sub(paste0(root, "/"), "", fs, fixed = TRUE); h }),
  results = results, build_seconds = round(as.numeric(difftime(Sys.time(), t0, units = "secs")), 1))
write_json_pretty(manifest, file.path(bdir, "manifest.json"))
rep <- c(sprintf("# Build %s", build_id), sprintf("Run: %s (reference %s, newest CES month %s, status %s%s)", run_id, ym(ctx$lf), man$newest_month, man$status, if (rehearsal) ", REHEARSAL" else ""), "")
for (id in names(results)) { r <- results[[id]]
  rep <- c(rep, if (r$status == "built") sprintf("- %s: built. %s", id, paste(names(r$summary), vapply(r$summary, \(x) paste(unlist(x), collapse = "/"), ""), sep = "=", collapse = ", ")) else sprintf("- %s: %s (%s)", id, toupper(r$status), r$reason)) }
writeLines(rep, file.path(bdir, "report.md"))
hashes <- vapply(list.files(bdir, recursive = TRUE), \(p) sha256_file(file.path(bdir, p)), ""); writeLines(paste(hashes, names(hashes)), file.path(bdir, "SHA256SUMS")); lock_dir(bdir); ok <- TRUE
}, error = function(e) { if (!ok) remove_failed_build(bdir); stop(conditionMessage(e), call. = FALSE) })
cat(sprintf("Build: %s\nRun: %s (reference %s)\nBuilt: %d  pending: %d  held: %d\nReport: %s\n", build_id, run_id, ym(ctx$lf), sum(vapply(results, \(r) r$status == "built", TRUE)),
  sum(vapply(results, \(r) r$status == "pending", TRUE)), sum(vapply(results, \(r) r$status == "held", TRUE)), file.path(bdir, "report.md")))
for (id in names(results)) if (results[[id]]$status == "pending") cat(sprintf("  %s: PENDING (%s)\n", id, results[[id]]$reason))
