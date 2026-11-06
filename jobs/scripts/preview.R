#!/usr/bin/env Rscript
# OFFLINE. Assembles a local draft page from a build + an editable edition file.
# Usage: Rscript jobs/scripts/preview.R --build-id <build-id> [--edition jobs/work/editions/<release-id>.yml] [--out <dir>] [--home-url <relative-url>]
# --home-url adds a "Working Questions" return link to the page header (presentation only; omitted by default).
# With no --edition, a draft edition file is generated (all built charts, registry order).
# Editing titles/order in the edition file and re-running needs NO new data pull.

root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!(file.exists(file.path(d, "README.md")) && dir.exists(file.path(d, "jobs")))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
source(file.path(root, "shared/R/utils.R")); source(file.path(root, "jobs/R/registry.R"))
a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
build_id <- getarg("--build-id"); if (is.null(build_id)) stop("--build-id is required")
bdir <- file.path(root, "jobs/work/builds", build_id); if (!dir.exists(bdir)) stop("Build not found: ", build_id)
bm <- jsonlite::fromJSON(file.path(bdir, "manifest.json"), simplifyVector = FALSE)
cfg <- yaml::read_yaml(file.path(root, "jobs/config.yml")); reg <- load_registry(root)

esc <- function(x) { x <- gsub("&", "&amp;", x, fixed = TRUE); x <- gsub("<", "&lt;", x, fixed = TRUE); gsub(">", "&gt;", x, fixed = TRUE) }
esc_attr <- function(x) gsub("'", "&#39;", gsub('"', "&quot;", esc(x), fixed = TRUE), fixed = TRUE)
home_url <- getarg("--home-url")
home_link <- if (!is.null(home_url) && nzchar(home_url)) sprintf('<a class="home-link" href="%s">Working Questions</a>', esc_attr(home_url)) else ""
built <- names(Filter(\(r) identical(r$status, "built"), bm$results))

ed_path <- getarg("--edition")
if (is.null(ed_path)) {
  rel <- paste0("jobs-draft-", sub("^build-", "", build_id))
  ed_path <- file.path(root, "jobs/work/editions", paste0(rel, ".yml"))
  ed <- list(release_id = rel, status = "draft", build_id = build_id, run_id = bm$run_id,
    page_title = "Jobs report briefing", assessment = "", findings = list(),
    charts = lapply(built, \(id) list(id = id)))
  dir.create(dirname(ed_path), recursive = TRUE, showWarnings = FALSE); yaml::write_yaml(ed, ed_path); cat("Draft edition written:", ed_path, "\n")
} else { ed_path <- normalizePath(ed_path); ed <- yaml::read_yaml(ed_path) }
if (!identical(ed$build_id, build_id)) stop("Edition references build ", ed$build_id, ", not ", build_id)

out <- getarg("--out") %||% file.path(root, "jobs/work/preview"); out <- normalizePath(out, mustWork = FALSE); dir.create(file.path(out, "assets"), recursive = TRUE, showWarnings = FALSE)
for (f in c("renderer.js", "theme.css", "style.css", list.files(file.path(root, "site/vendor"), pattern = "\\.js$")))
  file.copy(file.path(root, "site", if (grepl("\\.js$", f) && !f %in% c("renderer.js")) "vendor" else "", f), file.path(out, "assets", f), overwrite = TRUE)

load_spec <- function(id) jsonlite::fromJSON(file.path(bdir, "charts", id, "spec.json"), simplifyVector = FALSE)
cards <- character(); specs <- list()
for (item in ed$charts) {
  id <- item$id; res <- bm$results[[id]]
  if (is.null(res) || !identical(res$status, "built")) {
    cards <- c(cards, sprintf('<section class="chart-card pending"><h2>%s<span class="status">%s</span></h2><p>%s</p></section>',
      esc(reg[[id]]$title_neutral %||% id), toupper(res$status %||% "unknown"), esc(res$reason %||% "Not built in this run."))); next }
  sp <- load_spec(id)
  # Release headline (Mike's editorial title) replaces the title; the neutral chart title moves into the
  # subtitle. Applied at preview time to the spec copy, so the page and the PNG download agree and no
  # data pull or rebuild is needed to change a headline.
  neutral <- sp$title
  if (!is.null(item$headline)) { sp$title <- item$headline; sp$subtitle <- paste0(neutral, ". ", sp$subtitle) }
  if (!is.null(item$title)) sp$title <- item$title          # explicit overrides still win
  if (!is.null(item$subtitle)) sp$subtitle <- item$subtitle
  tag <- if (!is.null(item$headline) && identical(item$headline_status %||% "proposed", "proposed"))
    '<span class="status">PROPOSED HEADLINE</span>' else ""
  specs[[id]] <- sp
  cards <- c(cards, sprintf('<section class="chart-card" id="c-%s"><h2>%s%s</h2><p class="sub">%s</p><div class="mount" data-id="%s"></div><p class="cap">%s</p></section>',
    id, esc(sp$title), tag, esc(sp$subtitle), id, esc(sp$caption)))
}
run_note <- bm$run_note
banner <- if (identical(ed$status, "draft")) sprintf('<div class="banner rehearsal">DRAFT preview, not reviewed or published.%s</div>',
  if (!is.null(run_note) && grepl("REHEARSAL", run_note)) " Built from a REHEARSAL run, not a release vintage." else "") else ""
findings <- if (length(ed$findings)) paste0("<ul class='findings'>", paste0("<li>", esc(unlist(ed$findings)), "</li>", collapse = ""), "</ul>") else ""
assess <- if (nzchar(ed$assessment %||% "")) sprintf("<p class='assessment'>%s</p>", esc(ed$assessment)) else
  "<p class='assessment draft'>Assessment not written yet. Charts below are neutral proposals pending review.</p>"
json <- jsonlite::toJSON(specs, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
json <- gsub("</", "<\\/", json, fixed = TRUE)   # never let data close the script tag

# Cache-busting: stamp every asset URL with a short content hash, so a browser that cached an older renderer.js or style.css
# (e.g. from a previous release) always fetches the current file.
stamp_assets <- function(html) {
  for (f in list.files(file.path(out, "assets"))) {
    h <- substr(sha256_file(file.path(out, "assets", f)), 1, 10)
    html <- gsub(paste0('assets/', f, '"'), paste0('assets/', f, '?v=', h, '"'), html, fixed = TRUE)
  }
  html
}
page <- function(title, body, extra_js = "") stamp_assets(sprintf('<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex"><title>%s</title><link rel="stylesheet" href="assets/theme.css"><link rel="stylesheet" href="assets/style.css"></head><body>%s<header class="site"><div class="wrap"><a class="brand" href="index.html">Mike Konczal</a><nav>%s<a href="index.html">Latest briefing</a><a href="library.html">Chart library</a></nav></div></header><main class="wrap">%s</main><footer class="site"><div class="wrap">Data: BLS. Run <code>%s</code> (reference %s). Build <code>%s</code>. Edition %s (%s).</div></footer><script src="assets/d3-7.9.0.min.js"></script><script src="assets/plot-0.6.16.umd.min.js"></script><script src="assets/renderer.js"></script>%s</body></html>',
  esc(title), banner, home_link, body, bm$run_id, "see manifest", build_id, esc(ed$release_id), esc(ed$status), extra_js))
mount_js <- sprintf('<script id="specs" type="application/json">%s</script><script>(function(){var S=JSON.parse(document.getElementById("specs").textContent);document.querySelectorAll(".mount").forEach(function(m){var s=S[m.dataset.id];if(s)JobsChart.render(m,s)})})()</script>', json)
writeLines(page(ed$page_title, sprintf("<h1>%s</h1><p class='dateline'>Release %s. Draft edition; data reference from run %s.</p>%s%s%s", esc(ed$page_title), esc(ed$release_id), esc(bm$run_id), assess, findings, paste(cards, collapse = "\n")), mount_js), file.path(out, "index.html"))

# Library: every registered chart with its status; built charts render on demand.
lib <- character()
for (id in names(reg)) { ch <- reg[[id]]; res <- bm$results[[id]]
  st <- if (!is.null(res)) res$status else "not in build"
  last <- if (identical(st, "built")) res$summary$latest_observation else "n/a"
  lib <- c(lib, sprintf('<section class="chart-card%s" data-topics="%s" data-status="%s"><h2>%s<span class="status">%s</span></h2><p class="sub">Last observation: %s. Tier: %s.</p>%s</section>',
    if (st == "built") "" else " pending", esc(paste(unlist(ch$topics), collapse = " ")), st, esc(ch$title_neutral), toupper(st), last, ch$tier,
    if (st == "built") sprintf('<div class="mount" data-id="%s"></div>', id) else sprintf("<p>%s</p>", esc(res$reason %||% ch$hold_reason %||% "Not built.")))) }
lib_specs <- setNames(lapply(built, load_spec), built)
lj <- gsub("</", "<\\/", jsonlite::toJSON(lib_specs, auto_unbox = TRUE, null = "null", na = "null", digits = NA), fixed = TRUE)
topics <- sort(unique(unlist(lapply(reg, \(x) x$topics))))
filters <- sprintf('<div class="library-filters"><select id="ft" aria-label="Filter by topic"><option value="">All topics</option>%s</select><select id="fs" aria-label="Filter by status"><option value="">All statuses</option><option>built</option><option>pending</option><option>held</option></select></div>',
  paste0("<option>", esc(topics), "</option>", collapse = ""))
lib_js <- sprintf('<script id="specs" type="application/json">%s</script><script>(function(){var S=JSON.parse(document.getElementById("specs").textContent);document.querySelectorAll(".mount").forEach(function(m){var s=S[m.dataset.id];if(s)JobsChart.render(m,s)});function f(){var t=document.getElementById("ft").value,s=document.getElementById("fs").value;document.querySelectorAll(".chart-card").forEach(function(c){var ok=(!t||c.dataset.topics.split(" ").indexOf(t)>-1)&&(!s||c.dataset.status===s);c.style.display=ok?"":"none"})}document.getElementById("ft").onchange=f;document.getElementById("fs").onchange=f})()</script>', lj)
writeLines(page("Chart library", paste0("<h1>Chart library</h1><p class='dateline'>Every registered jobs chart and its status in this build.</p>", filters, paste(lib, collapse = "\n")), lib_js), file.path(out, "library.html"))
cat("Preview written:", file.path(out, "index.html"), "\n")
