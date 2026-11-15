# Input presence checks against the reference quarter. Each configured series must CONTAIN the reference quarter, not merely exist.
check_inputs <- function(tables, cfg, ref) {
  rows <- list()
  for (grp in names(cfg$series)) for (k in names(cfg$series[[grp]])) { s <- cfg$series[[grp]][[k]]
    v <- tables$Value[tables$TableId == s$table & tables$SeriesCode == s$code & tables$LineNo == s$line & tables$date == ref]
    rows[[length(rows) + 1]] <- list(input = paste(grp, k, sep = "_"), description = sprintf("%s (%s:%d %s)", s$label, s$table, s$line, s$code), present = length(v) == 1 && !is.na(v)) }
  tibble::tibble(input = vapply(rows, \(x) x$input, ""), description = vapply(rows, \(x) x$description, ""), required = TRUE, present = vapply(rows, \(x) x$present, TRUE))
}

# Chart text standard (.claude/skills/chart-text/SKILL.md), ported from collections/cpi/R/checks.R: subtitle = what the axis measures;
# caption = source + caveats + byline; one line each. Returns a character vector of violations (empty = ok). Enforced at build time and in tests.
check_chart_text <- function(spec, byline, max_chars = 120, caption_lines = 1) {
  month_re <- "\\b(January|February|March|April|May|June|July|August|September|October|November|December)\\b|\\b(19|20)[0-9]{2}\\b"
  sub <- spec$subtitle %||% ""; cap <- spec$caption %||% ""; v <- character()
  if (nchar(sub) > max_chars) v <- c(v, sprintf("subtitle is %d characters (max %d)", nchar(sub), max_chars))
  if (nchar(cap) > max_chars * caption_lines) v <- c(v, sprintf("caption is %d characters (max %d)", nchar(cap), max_chars * caption_lines))
  if (grepl(month_re, sub)) v <- c(v, "subtitle names a month or year (the x-axis carries dates)")
  if (grepl("[0-9]+\\.[0-9]+ ?(%|pp)", sub)) v <- c(v, "subtitle states a data value (end labels carry values)")
  if (!grepl(byline, cap, fixed = TRUE)) v <- c(v, "caption lacks the byline")
  v
}
