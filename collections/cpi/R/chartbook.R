# "All CPI graphics": every recurring figure in one page, grouped by topic. Reads only the selected build's frozen specs.
chartbook_body <- function(root, bm, reg, reference_month) {
  labels <- c("01" = "What is driving inflation", "02" = "Core momentum", "03" = "Goods and services components", "04" = "Food and energy",
              "05" = "Distribution and breadth", "06" = "Real wages")
  escape <- function(x) { x <- gsub("&", "&amp;", x, fixed = TRUE); x <- gsub("<", "&lt;", x, fixed = TRUE); gsub(">", "&gt;", x, fixed = TRUE) }
  sections <- list(); specs <- list(); unavailable <- character()
  for (id in names(bm$results)[order(vapply(names(bm$results), \(i) reg[[i]]$seq %||% 999, 0))]) {   # source-script order (collections/cpi/charts/*.yml seq)
    result <- bm$results[[id]]; chart <- reg[[id]]
    if (!identical(result$status, "built")) {
      unavailable <- c(unavailable, sprintf("<li><strong>%s</strong> (%s). %s</li>", escape(chart$title_neutral %||% id), escape(result$status), escape(result$reason %||% "Unavailable in this build."))); next }
    dir <- file.path(root, "collections/cpi/work/builds", bm$build_id, "charts", id)
    sp <- jsonlite::fromJSON(file.path(dir, "spec.json"), simplifyVector = FALSE)
    sp$csv <- paste(readLines(file.path(dir, "data.csv"), warn = FALSE), collapse = "\n"); specs[[id]] <- sp
    key <- if (chart$order %in% names(labels)) chart$order else "other"
    sections[[key]] <- c(sections[[key]], sprintf('<figure class="briefing-figure"><figcaption><h3>%s</h3><p class="sub">%s</p></figcaption><div class="mount" data-occ="%s"></div><p class="cap">%s</p></figure>',
      escape(sp$title), escape(sp$subtitle %||% ""), id, escape(sp$caption %||% "")))
  }
  labels <- c(labels, other = "Other graphics"); tags <- groups <- character()
  for (key in intersect(names(labels), names(sections))) { label <- labels[[key]]; anchor <- tolower(gsub(" ", "-", label, fixed = TRUE))
    tags <- c(tags, sprintf('<a href="#%s">%s</a>', anchor, label)); groups <- c(groups, sprintf('<section id="%s"><h2>%s</h2>%s</section>', anchor, label, paste(sections[[key]], collapse = "\n"))) }
  data <- jsonlite::toJSON(specs, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
  paste0('<article class="briefing chartbook"><h1>All CPI graphics</h1><p class="dateline">CPI · ', escape(reference_month), '</p>',
    if (length(tags)) paste0('<div class="chartbook-layout"><aside class="chartbook-rail"><button class="topic-toggle" type="button" aria-controls="chartbook-topics" aria-expanded="false">Topics</button>',
      '<nav id="chartbook-topics" aria-label="Chart topics">', paste(tags, collapse = ""), '</nav></aside><div class="chartbook-charts"><div class="chartbook-viewer" role="region" aria-label="Chart viewer">',
      '<div class="viewer-controls"><button type="button" data-step="-1" aria-label="Previous chart">←</button><span class="viewer-count" aria-live="polite"></span><button type="button" data-step="1" aria-label="Next chart">→</button></div>',
      '<figure class="briefing-figure"><figcaption><h2></h2><p class="sub"></p></figcaption><div class="viewer-mount"></div><p class="cap"></p></figure></div>', paste(groups, collapse = "\n"), '</div></div>')
    else '<p>No charts were built in this run.</p>',
    if (length(unavailable)) paste0('<details><summary>Unavailable in this run (', length(unavailable), ')</summary><ul>', paste(unavailable, collapse = ""), '</ul></details>'),
    '</article><script id="specs" type="application/json">', gsub("</", "<\\/", data, fixed = TRUE), '</script>')
}
