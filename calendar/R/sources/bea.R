# BEA adapter. The requested year is resolved explicitly: the page header ("Year 2026") must match.
# /news/schedule/ lists only upcoming releases, so the full-year listings are used:
#   current year  -> /news/schedule/full      next year -> /news/schedule/next-year
#   older years   -> /news/schedule/full-<year>  (404 is reported, never substituted)
# apps.bea.gov/API/signup/release_dates.json is captured as a cross-check.

BEA_PARSER_VERSION <- "bea-schedule-html/1"
BEA_BASE <- "https://www.bea.gov"

bea_candidate_urls <- function(year) {
  c(paste0(BEA_BASE, "/news/schedule/full"),
    paste0(BEA_BASE, "/news/schedule/next-year"),
    paste0(BEA_BASE, "/news/schedule/full-", year))
}
bea_json_url <- function() "https://apps.bea.gov/API/signup/release_dates.json"
bea_user_agent <- function() "WorkingQuestionsCalendar/0.1"

# Year named by the table header, or NA.
bea_page_year <- function(path) {
  doc <- xml2::read_html(path)
  th <- rvest::html_text2(rvest::html_elements(doc, "#release-schedule-table thead th"))
  y <- regmatches(th, regexec("^Year\\s+([0-9]{4})$", trimws(th)))
  y <- Filter(function(m) length(m) == 2, y)
  if (length(y)) as.integer(y[[1]][2]) else NA_integer_
}

bea_parse_schedule <- function(path, year, page_url) {
  html_text <- read_text(path)
  if (!grepl("</html>", html_text, ignore.case = TRUE)) stop("BEA schedule page looks truncated (no closing </html>)")
  doc <- xml2::read_html(path)
  py <- bea_page_year(path)
  if (is.na(py)) stop("BEA source layout changed: no 'Year YYYY' header on release-schedule-table")
  if (py != year) stop(sprintf("BEA page %s shows year %d, not the requested %d; refusing to use it", page_url, py, year))
  rows <- rvest::html_elements(doc, "#release-schedule-table tbody tr[class^='scheduled-releases-type-']")
  if (!length(rows)) stop("BEA source layout changed: no scheduled-releases rows found")
  out <- vector("list", length(rows))
  for (i in seq_along(rows)) {
    r <- rows[[i]]
    kind <- sub("^scheduled-releases-type-", "", sub("\\s.*$", "", xml2::xml_attr(r, "class")))
    d_el <- rvest::html_element(r, ".release-date"); t_el <- rvest::html_element(r, "small.text-muted")
    ti_el <- rvest::html_element(r, "td.release-title")
    time_txt <- if (inherits(t_el, "xml_missing")) "" else rvest::html_text2(t_el)
    # Undated rows (first seen on the 2027 page) have no .release-date div; the date cell holds only
    # "To Be Announced<br>November 2027". That month is BEA's target, not a date: it goes in target_month
    # (YYYY-MM) and release_date stays empty.
    undated_tba <- inherits(d_el, "xml_missing") &&
      grepl("^\\s*(tba|tbd|to be announced|to be determined)\\b", time_txt, ignore.case = TRUE)
    if ((inherits(d_el, "xml_missing") && !undated_tba) || inherits(ti_el, "xml_missing"))
      stop("BEA source layout changed: row ", i, " lacks release-date or release-title")
    date_txt <- if (undated_tba) "TBA" else trimws(gsub("\\s+", " ", rvest::html_text2(d_el)))
    title <- trimws(gsub("\\s+", " ", gsub(" ", " ", rvest::html_text2(ti_el))))
    m <- regmatches(date_txt, regexec("^([A-Za-z]+)\\s+([0-9]{1,2})$", date_txt))[[1]]
    date <- if (length(m) == 3) parse_month_day_year(m[2], m[3], year) else as.Date(NA)
    date_tba <- grepl("tba|tbd|to be announced", date_txt, ignore.case = TRUE)
    tm <- if (undated_tba) regmatches(time_txt, regexec(paste0("(", paste(month.name, collapse = "|"), ")\\s+([0-9]{4})"), time_txt))[[1]] else character()
    target_month <- if (length(tm) == 3) sprintf("%s-%02d", tm[3], match(tm[2], month.name)) else NA_character_
    clock <- if (undated_tba) list(time = NA_character_, tba = TRUE, issue = NA_character_) else parse_clock(time_txt)
    href <- xml2::xml_attr(rvest::html_element(r, "a"), "href")
    link <- if (is.na(href)) page_url else if (grepl("^https?://", href)) href else paste0(BEA_BASE, if (startsWith(href, "/")) "" else "/", href)
    issue <- c(if (is.na(date) && !date_tba) paste0("unparseable date: '", date_txt, "'"), clock$issue,
               if (!nzchar(title)) "empty title")
    issue <- issue[!is.na(issue)]
    out[[i]] <- tibble::tibble(
      agency = "BEA", official_title = title, reference_period = bea_reference_period(title), estimate_stage = bea_stage(title),
      release_date = date, release_time = clock$time, target_month = target_month,
      schedule_status = if (date_tba || clock$tba) "TBA" else status_from_text(paste(title, time_txt)),
      source_url = link, source_kind = kind, source_row = i,
      parse_issue = if (length(issue)) paste(issue, collapse = "; ") else NA_character_)
  }
  do.call(rbind, out)
}

# Reference period as stated in the title (quarter, month(s), year), else the text after the first comma.
bea_reference_period <- function(title) {
  t <- gsub("\\s*\\([^)]*\\)", "", title)   # drop "(Advance Estimate)" etc. for matching
  mon <- paste(month.name, collapse = "|")
  pats <- c("[0-9](?:st|nd|rd|th) Quarter(?: and (?:Year|Annual))? [0-9]{4}",
            paste0("(?:", mon, ")(?: and (?:", mon, "|Annual))? [0-9]{4}"))
  for (p in pats) { m <- regmatches(t, regexpr(p, t, perl = TRUE)); if (length(m)) return(m) }
  rest <- sub("^[^,]*,\\s*", "", title)
  if (identical(rest, title)) NA_character_ else rest
}

bea_stage <- function(title) {
  m <- regmatches(title, regexec("\\(([A-Za-z]+) Estimate\\)", title))[[1]]
  if (length(m) == 2) tolower(m[2]) else NA_character_
}

# Cross-check helper: UTC timestamps in the machine-readable feed for a year.
bea_json_stamps <- function(path, year) {
  j <- jsonlite::fromJSON(path, simplifyVector = FALSE)
  d <- unlist(lapply(j, function(x) if (is.list(x)) unlist(x$release_dates) else NULL))
  d <- d[startsWith(d, as.character(year))]
  unique(sub("\\+00:00$", "Z", d))
}
