# Read only the selected build. Registry filenames supply ordering metadata;
# all plotted values and descriptions come from that build's frozen specs.
chartbook_body <- function(root, bm, reg, reference_month) {
  labels <- c("01" = "Headline figures", "02" = "Breadth and recession indicators",
    "03" = "Participation", "04" = "Industry and gender", "05" = "Goods-producing jobs",
    "07" = "Youth unemployment", "08" = "Nativity", "09" = "Unemployment and earnings",
    "10" = "Worker flows", "10b" = "Gross flows", "10c" = "Unemployment dynamics",
    "10d" = "Labor force transitions", "10e" = "Transition probabilities",
    "11" = "Unemployment duration", "12" = "Unemployment by group",
    "13" = "Cyclical industries", "14" = "Wage dispersion", "15" = "Job openings",
    "16" = "Employment summary")
  escape <- function(x) {
    x <- gsub("&", "&amp;", x, fixed = TRUE)
    x <- gsub("<", "&lt;", x, fixed = TRUE)
    gsub(">", "&gt;", x, fixed = TRUE)
  }
  sections <- list()
  specs <- list()
  unavailable <- character()
  for (id in names(bm$results)) {
    result <- bm$results[[id]]
    chart <- reg[[id]]
    if (!identical(result$status, "built")) {
      unavailable <- c(unavailable, sprintf("<li><strong>%s</strong> (%s). %s</li>",
        escape(chart$title_neutral %||% id), escape(result$status), escape(result$reason %||% "Unavailable in this build.")))
      next
    }
    dir <- file.path(root, "collections/jobs/work/builds", bm$build_id, "charts", id)
    sp <- jsonlite::fromJSON(file.path(dir, "spec.json"), simplifyVector = FALSE)
    sp$caption <- jobs_credit(reg[[id]], sp$caption)
    sp$csv <- paste(readLines(file.path(dir, "data.csv"), warn = FALSE), collapse = "\n")
    specs[[id]] <- sp
    script <- chart$legacy$script %||% ""
    match <- regexpr("[0-9]{2}[a-z]?_", script)
    key <- if (match > 0) sub("_$", "", regmatches(script, match)) else ""
    topic <- if (key %in% names(labels)) key else "other"
    sections[[topic]] <- c(sections[[topic]], sprintf(
      '<figure class="briefing-figure"><figcaption><h3>%s</h3><p class="sub">%s</p></figcaption><div class="mount" data-occ="%s"></div><p class="cap">%s</p></figure>',
      escape(sp$title), escape(sp$subtitle %||% ""), id, escape(sp$caption %||% "")))
  }
  labels <- c(labels, other = "Other graphics")
  tags <- groups <- character()
  for (key in intersect(names(labels), names(sections))) {
    label <- labels[[key]]
    anchor <- tolower(gsub(" ", "-", label, fixed = TRUE))
    tags <- c(tags, sprintf('<a href="#%s">%s</a>', anchor, label))
    groups <- c(groups, sprintf('<section id="%s"><h2>%s</h2>%s</section>', anchor, label,
      paste(sections[[key]], collapse = "\n")))
  }
  data <- jsonlite::toJSON(specs, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
  paste0('<article class="briefing chartbook"><h1>All graphics</h1><p class="dateline">Jobs report · ',
    escape(reference_month), '</p>',
    if (length(tags)) paste0('<div class="chartbook-layout"><aside class="chartbook-rail">',
      '<button class="topic-toggle" type="button" aria-controls="chartbook-topics" aria-expanded="false">Topics</button>',
      '<nav id="chartbook-topics" aria-label="Chart topics">', paste(tags, collapse = ""), '</nav></aside>',
      '<div class="chartbook-charts"><div class="chartbook-viewer" role="region" aria-label="Chart viewer">',
      '<div class="viewer-controls"><button type="button" data-step="-1" aria-label="Previous chart">←</button>',
      '<span class="viewer-count" aria-live="polite"></span>',
      '<button type="button" data-step="1" aria-label="Next chart">→</button></div>',
      '<figure class="briefing-figure"><figcaption><h2></h2><p class="sub"></p></figcaption>',
      '<div class="viewer-mount"></div><p class="cap"></p></figure></div>',
      paste(groups, collapse = "\n"), '</div></div>')
    else '<p>No charts were built in this run.</p>',
    if (length(unavailable)) paste0('<details><summary>Unavailable in this run (', length(unavailable),
      ')</summary><ul>', paste(unavailable, collapse = ""), '</ul></details>'),
    '</article><script id="specs" type="application/json">', gsub("</", "<\\/", data, fixed = TRUE), '</script>')
}
