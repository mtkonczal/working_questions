# Chart text standard (.claude/skills/chart-text), copied from collections/eci/R/checks.R: subtitle = what the axis measures; caption = source + caveats + byline.
# Returns a character vector of violations (empty = ok). Enforced at build time.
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
