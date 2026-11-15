# Input presence checks against the reference month. Each configured series must CONTAIN the reference month, not merely exist.
check_inputs <- function(tables, cfg, ref) {
  one <- function(table_id, code, line) { v <- tables$Value[tables$TableId == table_id & tables$SeriesCode == code & tables$LineNo == line & tables$date == ref]; length(v) == 1 && !is.na(v) }
  p <- cfg$series$price; r <- cfg$series$real
  rows <- c(
    lapply(names(p), \(k) list(input = paste0("price_", k), description = paste0(p[[k]]$label, " price index (", cfg$tables$price, ":", p[[k]]$line, " ", p[[k]]$code, ")"), present = one(cfg$tables$price, p[[k]]$code, p[[k]]$line))),
    lapply(names(p), \(k) list(input = paste0("nominal_", k), description = paste0(p[[k]]$label, " nominal PCE (", cfg$tables$nominal, ":", p[[k]]$line, " ", p[[k]]$nominal_code, ")"), present = one(cfg$tables$nominal, p[[k]]$nominal_code, p[[k]]$line))),
    lapply(names(r), \(k) list(input = paste0("real_", k), description = paste0(r[[k]]$label, " real PCE (", cfg$tables$real, ":", r[[k]]$line, " ", r[[k]]$code, ")"), present = one(cfg$tables$real, r[[k]]$code, r[[k]]$line))))
  tibble::tibble(input = vapply(rows, \(x) x$input, ""), description = vapply(rows, \(x) x$description, ""), required = TRUE, present = vapply(rows, \(x) x$present, TRUE))
}

# Chart text standard (.claude/skills/chart-text/SKILL.md), ported from collections/cpi/R/checks.R: subtitle = what the axis measures;
# caption = source + caveats + byline; one line each. Returns a character vector of violations (empty = ok). Enforced at build time and in tests.
check_chart_text <- function(spec, byline, max_chars = 120) {
  month_re <- "\\b(January|February|March|April|May|June|July|August|September|October|November|December)\\b|\\b(19|20)[0-9]{2}\\b"
  sub <- spec$subtitle %||% ""; cap <- spec$caption %||% ""; v <- character()
  if (nchar(sub) > max_chars) v <- c(v, sprintf("subtitle is %d characters (max %d)", nchar(sub), max_chars))
  if (nchar(cap) > max_chars) v <- c(v, sprintf("caption is %d characters (max %d)", nchar(cap), max_chars))
  if (grepl(month_re, sub)) v <- c(v, "subtitle names a month or year (the x-axis carries dates)")
  if (grepl("[0-9]+\\.[0-9]+ ?(%|pp)", sub)) v <- c(v, "subtitle states a data value (end labels carry values)")
  if (!grepl(byline, cap, fixed = TRUE)) v <- c(v, "caption lacks the byline")
  v
}
