# BLS adapter. Primary source: the annual "entire year" list view (carries the reference period).
# The ICS feed is captured too and used only as a cross-check (it carries no reference period).
# BLS rejects scripted requests that do not identify a contact: the User-Agent must include an email,
# supplied through the CALENDAR_CONTACT_EMAIL environment variable (never stored in this repo).

BLS_PARSER_VERSION <- "bls-annual-html/1"

bls_sources <- function(year) {
  list(annual = sprintf("https://www.bls.gov/schedule/%d/home.htm", year),
       ics    = "https://www.bls.gov/schedule/news_release/bls.ics")
}

bls_user_agent <- function() {
  email <- Sys.getenv("CALENDAR_CONTACT_EMAIL")
  if (!nzchar(email)) stop("BLS requires a contact email in the User-Agent. Set CALENDAR_CONTACT_EMAIL for this command.")
  paste0("WorkingQuestionsCalendar/0.1 (", email, ")")
}

bls_month_url <- function(year, month) sprintf("https://www.bls.gov/schedule/%d/%02d_sched.htm", year, month)

# Raw HTML text -> tibble of release rows (holidays excluded) with attributes months/holidays.
bls_parse_annual <- function(path, year) {
  doc <- xml2::read_html(path)
  html_text <- read_text(path)
  if (!grepl("</html>", html_text, ignore.case = TRUE)) stop("BLS annual page looks truncated (no closing </html>)")
  heads <- rvest::html_text2(rvest::html_elements(doc, "h1"))
  months <- heads[grepl(paste0("^(", paste(month.name, collapse = "|"), ") ", year, "$"), heads)]
  tables <- rvest::html_elements(doc, "table.release-list")
  if (!length(tables)) stop("BLS source layout changed: no table.release-list found")
  rows <- rvest::html_elements(tables, "tbody tr")
  if (!length(rows)) stop("BLS source layout changed: release-list tables have no rows")

  out <- vector("list", length(rows)); holidays <- character()
  for (i in seq_along(rows)) {
    r <- rows[[i]]
    date_td <- rvest::html_element(r, "td.date-cell"); time_td <- rvest::html_element(r, "td.time-cell")
    desc_td <- rvest::html_element(r, "td.desc-cell")
    if (inherits(date_td, "xml_missing") || inherits(time_td, "xml_missing") || inherits(desc_td, "xml_missing"))
      stop("BLS source layout changed: row ", i, " lacks date/time/description cells")
    date_txt <- gsub("\\s+", " ", gsub(" ", " ", rvest::html_text2(date_td)))
    m <- regmatches(date_txt, regexec("^[A-Za-z]+,\\s+([A-Za-z]+)\\s+([0-9]{1,2}),\\s+([0-9]{4})$", trimws(date_txt)))[[1]]
    date <- if (length(m) == 4) parse_month_day_year(m[2], m[3], m[4]) else as.Date(NA)
    clock <- parse_clock(rvest::html_text2(time_td))
    strong <- rvest::html_element(desc_td, "strong")
    full <- trimws(gsub("\\s+", " ", gsub(" ", " ", rvest::html_text2(desc_td))))
    title <- if (inherits(strong, "xml_missing")) full else trimws(gsub("\\s+", " ", rvest::html_text2(strong)))
    rem <- trimws(substring(full, nchar(title) + 1))
    ref <- regmatches(rem, regexec("^for\\s+(.+)$", rem))[[1]]
    ref <- if (length(ref) == 2) ref[2] else NA_character_
    # Holidays: no reference period and no time. Anything else, however unfamiliar, stays visible.
    if (is.na(ref) && is.na(clock$time) && !clock$tba) { holidays <- c(holidays, title); next }
    stage <- if (grepl("\\(P\\)\\s*$", title)) "preliminary" else if (grepl("\\(R\\)\\s*$", title)) "revised" else NA_character_
    issue <- c(if (is.na(date)) paste0("unparseable date: '", date_txt, "'"), clock$issue)
    issue <- issue[!is.na(issue)]
    out[[i]] <- tibble::tibble(
      agency = "BLS", official_title = title, reference_period = ref, estimate_stage = stage,
      release_date = date, release_time = clock$time, schedule_status = if (clock$tba) "TBA" else status_from_text(full),
      source_url = if (!is.na(date)) bls_month_url(as.integer(format(date, "%Y")), as.integer(format(date, "%m"))) else sprintf("https://www.bls.gov/schedule/%d/home.htm", year),
      source_kind = "release", source_row = i, parse_issue = if (length(issue)) paste(issue, collapse = "; ") else NA_character_)
  }
  ev <- do.call(rbind, out)
  if (is.null(ev)) ev <- tibble::tibble()
  attr(ev, "months") <- months; attr(ev, "holidays") <- holidays; attr(ev, "rows_total") <- length(rows)
  ev
}

# ICS -> tibble(uid, date, time, summary). Handles line folding; ignores timezone definitions.
bls_parse_ics <- function(path) {
  lines <- readLines(path, warn = FALSE, encoding = "UTF-8"); lines <- sub("\r$", "", lines)
  if (!length(lines) || !any(lines == "BEGIN:VCALENDAR") || !any(lines == "END:VCALENDAR"))
    stop("BLS ICS feed is not a complete VCALENDAR")
  unfolded <- character(); for (l in lines) { if (startsWith(l, " ") && length(unfolded)) unfolded[length(unfolded)] <- paste0(unfolded[length(unfolded)], substring(l, 2)) else unfolded <- c(unfolded, l) }
  starts <- which(unfolded == "BEGIN:VEVENT"); ends <- which(unfolded == "END:VEVENT")
  if (length(starts) != length(ends)) stop("BLS ICS feed has unbalanced VEVENT blocks")
  ev <- lapply(seq_along(starts), function(k) {
    b <- unfolded[starts[k]:ends[k]]
    get <- function(prefix) { v <- b[startsWith(b, prefix)]; if (length(v)) sub("^[^:]*:", "", v[1]) else NA_character_ }
    dt <- get("DTSTART")
    tibble::tibble(uid = get("UID"), date = as.Date(substr(dt, 1, 8), format = "%Y%m%d"),
                   time = if (!is.na(dt) && nchar(dt) >= 13) paste0(substr(dt, 10, 11), ":", substr(dt, 12, 13)) else NA_character_,
                   summary = trimws(gsub("\\\\,", ",", get("SUMMARY"))))
  })
  ev <- do.call(rbind, ev)
  ev[!duplicated(ev[c("uid", "date", "time")]), ]
}
