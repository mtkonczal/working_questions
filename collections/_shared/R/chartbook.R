# "All graphics": every recurring figure of a collection in one page, grouped by section. Reads only the selected build's frozen specs.
# Per-collection inputs: config.yml  library: {title, dateline_label, sections: {<key>: <label>}}  (quote numeric-looking keys, e.g. '01'),
# and each chart YAML's `section` (a key of that map; anything else lands in "Other graphics") and `seq` (order in the library).
# `bdir` defaults to the build under collections/<collection>/work/builds; callers with a frozen build elsewhere pass its directory.
chartbook_body <- function(root, bm, reg, reference_month, collection, bdir = file.path(root, "collections", collection, "work/builds", bm$build_id)) {
  cfg <- yaml::read_yaml(file.path(root, "collections", collection, "config.yml"))$library
  labels <- unlist(cfg$sections)
  hook <- load_hooks(root, collection)$library
  escape <- function(x) { x <- gsub("&", "&amp;", x, fixed = TRUE); x <- gsub("<", "&lt;", x, fixed = TRUE); gsub(">", "&gt;", x, fixed = TRUE) }
  sections <- list(); specs <- list(); unavailable <- character()
  for (id in names(bm$results)[order(vapply(names(bm$results), \(i) reg[[i]]$seq %||% 999, 0))]) {   # registry `seq`; ties keep manifest order
    result <- bm$results[[id]]; chart <- reg[[id]]
    if (!identical(result$status, "built")) {
      unavailable <- c(unavailable, sprintf("<li><strong>%s</strong> (%s). %s</li>", escape(chart$title_neutral %||% id), escape(result$status), escape(result$reason %||% "Unavailable in this build."))); next }
    dir <- file.path(bdir, "charts", id)
    sp <- jsonlite::fromJSON(file.path(dir, "spec.json"), simplifyVector = FALSE)
    if (!is.null(hook)) sp <- hook(sp, chart)
    sp$csv <- paste(readLines(file.path(dir, "data.csv"), warn = FALSE), collapse = "\n"); specs[[id]] <- sp
    key <- if (isTRUE(chart$section %in% names(labels))) chart$section else "other"
    figure_class <- if (length(sp$facets) > 2L) "briefing-figure wide" else "briefing-figure"
    sections[[key]] <- c(sections[[key]], sprintf('<figure class="%s"><figcaption><h3>%s</h3><p class="sub">%s</p></figcaption><div class="mount" data-occ="%s"></div><p class="cap">%s</p></figure>',
      figure_class, escape(sp$title), escape(sp$subtitle %||% ""), id, escape(sp$caption %||% "")))
  }
  labels <- c(labels, other = "Other graphics"); tags <- groups <- character()
  for (key in intersect(names(labels), names(sections))) { label <- labels[[key]]; anchor <- tolower(gsub(" ", "-", label, fixed = TRUE))
    tags <- c(tags, sprintf('<a href="#%s">%s</a>', anchor, label)); groups <- c(groups, sprintf('<section id="%s"><h2>%s</h2>%s</section>', anchor, label, paste(sections[[key]], collapse = "\n"))) }
  data <- jsonlite::toJSON(specs, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
  paste0('<article class="briefing chartbook"><h1>', escape(cfg$title), '</h1><p class="dateline">', escape(cfg$dateline_label), ' · ', escape(reference_month), '</p>',
    if (length(tags)) paste0('<div class="chartbook-layout"><aside class="chartbook-rail"><button class="topic-toggle" type="button" aria-controls="chartbook-topics" aria-expanded="false">Topics</button>',
      '<nav id="chartbook-topics" aria-label="Chart topics">', paste(tags, collapse = ""), '</nav></aside><div class="chartbook-charts"><div class="chartbook-viewer" role="region" aria-label="Chart viewer">',
      '<div class="viewer-controls"><button type="button" data-step="-1" aria-label="Previous chart">←</button><span class="viewer-count" aria-live="polite"></span><button type="button" data-step="1" aria-label="Next chart">→</button></div>',
      '<figure class="briefing-figure"><figcaption><h2></h2><p class="sub"></p></figcaption><div class="viewer-mount"></div><p class="cap"></p></figure></div>', paste(groups, collapse = "\n"), '</div></div>')
    else '<p>No charts were built in this run.</p>',
    if (length(unavailable)) paste0('<details><summary>Unavailable in this run (', length(unavailable), ')</summary><ul>', paste(unavailable, collapse = ""), '</ul></details>'),
    '</article><script id="specs" type="application/json">', gsub("</", "<\\/", data, fixed = TRUE), '</script>')
}
