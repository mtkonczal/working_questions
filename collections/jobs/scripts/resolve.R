#!/usr/bin/env Rscript
# OFFLINE batch resolver for the editor. Reads a request, writes effective specs. Never fetches, recalculates or edits a build.
# Usage: Rscript collections/jobs/scripts/resolve.R --request <request.json> --out <result.json>
# request: {"build_id": "...", "edition": "<path or null>", "placements": [{"occurrence": "o1", "chart_id": "...", "window": "12m"|null}],
#           "library": true|false}     (library=true also lists every registered chart with its status)
# result:  {"build_id","run_id","built_at","edition_id","edition_status","results":{occurrence:{status,reason,window_ok,window_reason,windows,spec}},"library":[...]}
# Title and window resolution lives in collections/jobs/R/story.R and is shared with preview.R.

root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "collections/_shared/R/utils.R")); source(file.path(root, "collections/jobs/R/registry.R")); source(file.path(root, "collections/jobs/R/story.R"))
a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
req <- jsonlite::fromJSON(getarg("--request") %||% stop("--request required"), simplifyVector = FALSE)
build_id <- req$build_id
if (!grepl("^build-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$", build_id %||% "")) stop("Invalid build id")   # never build a path from free text
bdir <- file.path(root, "collections/jobs/work/builds", build_id); if (!file.exists(file.path(bdir, "manifest.json"))) stop("Build not found: ", build_id)
bm <- jsonlite::fromJSON(file.path(bdir, "manifest.json"), simplifyVector = FALSE); reg <- load_registry(root)

ed <- NULL
if (!is.null(req$edition) && nzchar(req$edition)) {
  ed <- yaml::read_yaml(req$edition)
  if (!identical(ed$build_id, build_id)) stop("Edition references build ", ed$build_id, ", not ", build_id)   # preserved ID check
}
items <- setNames(ed$charts %||% list(), vapply(ed$charts %||% list(), \(x) x$id, character(1)))

resolve_one <- function(id, window) {
  res <- bm$results[[id]]
  if (is.null(id) || is.null(reg[[id]]) && is.null(res))
    return(list(status = "unknown", reason = "Chart ID is not in the registry or this build."))
  if (is.null(res)) return(list(status = "absent", reason = "Not in this build.", title = reg[[id]]$title_neutral))
  if (!identical(res$status, "built")) return(list(status = res$status, reason = res$reason %||% "Not built in this run.", title = reg[[id]]$title_neutral %||% id))
  sp <- jsonlite::fromJSON(file.path(bdir, "charts", id, "spec.json"), simplifyVector = FALSE)
  sp$caption <- jobs_credit(reg[[id]], sp$caption)
  if (length(sp$windows)) {
    sp$windows <- c(list(list(id = "dec2024", label = "Since December 2024", start = "2024-12-01")), sp$windows)
  }
  item <- items[[id]]
  sp <- apply_edition_item(sp, item)
  w <- apply_window(sp, window)
  list(status = "built", reason = NULL, title = w$spec$title, window_ok = w$ok, window_reason = w$reason,
       windows = lapply(w$spec$windows %||% list(), \(x) list(id = x$id, label = x$label)),
       default_window = w$spec$default_window,
       headline_status = if (!is.null(item$headline)) (item$headline_status %||% "proposed") else NULL,
       spec = w$spec)
}
results <- list()
for (p in req$placements %||% list()) results[[p$occurrence]] <- resolve_one(p$chart_id, p$window)
lib <- NULL
if (isTRUE(req$library)) lib <- lapply(names(reg), function(id) { r <- bm$results[[id]]; ch <- reg[[id]]
  sp <- if (!is.null(r) && identical(r$status, "built")) jsonlite::fromJSON(file.path(bdir, "charts", id, "spec.json"), simplifyVector = FALSE) else NULL
  list(id = id, title = ch$title_neutral, topics = as.list(unlist(ch$topics)), tier = ch$tier, status = r$status %||% "absent",
       reason = r$reason %||% ch$hold_reason, windows = lapply(sp$windows %||% list(), \(x) list(id = x$id, label = x$label)),
       latest_observation = r$summary$latest_observation) })
out <- list(build_id = build_id, run_id = bm$run_id, built_at = bm$built_at, run_status = bm$run_status, run_note = bm$run_note,
  edition_id = ed$release_id, edition_status = ed$status, results = results, library = lib)
if (isTRUE(req$chartbook)) {
  source(file.path(root, "collections/jobs/R/chartbook.R"))
  run <- jsonlite::fromJSON(file.path(root, "collections/jobs/data/runs", bm$run_id, "manifest.json"))
  out$chartbook <- chartbook_body(root, bm, reg, run$reference_month)
}
tmp <- paste0(getarg("--out"), ".tmp"); writeLines(jsonlite::toJSON(out, auto_unbox = TRUE, null = "null", na = "null", digits = NA), tmp)
invisible(file.rename(tmp, getarg("--out")))
