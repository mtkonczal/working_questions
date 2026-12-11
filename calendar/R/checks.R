# Validation of a candidate snapshot. Returns list(errors, warnings, stats). Errors block selection.

validate_events <- function(ev, agency, year, previous = NULL, months_found = NULL, cross = list(), loss_tolerance = 0.2) {
  err <- character(); warn <- character()
  if (is.null(ev) || !nrow(ev)) return(list(errors = "no events parsed", warnings = character(), stats = list(n = 0)))

  if (any(ev$agency != agency)) err <- c(err, "events from the wrong agency")
  if (any(!nzchar(trimws(ev$official_title)) | is.na(ev$official_title))) err <- c(err, "empty official_title present")
  bad <- !is.na(ev$parse_issue)
  if (any(bad)) err <- c(err, sprintf("%d rows with parse issues, e.g. row %d: %s", sum(bad), ev$source_row[bad][1], ev$parse_issue[bad][1]))

  dated <- !is.na(ev$release_date)
  yrs <- unique(substr(ev$release_date[dated], 1, 4))
  if (length(yrs) != 1 || yrs != as.character(year)) err <- c(err, sprintf("dates fall in %s, expected only %d", paste(yrs, collapse = ","), year))
  tba <- ev$schedule_status == "TBA"
  if (any(!dated & !tba)) err <- c(err, "undated events that are not marked TBA")
  if (any(tba & dated)) warn <- c(warn, "TBA events carry a date")
  if ("target_month" %in% names(ev)) {
    tm <- ev$target_month
    if (any(!is.na(tm) & dated)) err <- c(err, "target_month set on a dated event")
    if (any(!is.na(tm) & !grepl("^[0-9]{4}-(0[1-9]|1[0-2])$", tm))) err <- c(err, "target_month not in YYYY-MM form")
    off <- !is.na(tm) & substr(tm, 1, 4) != as.character(year)
    if (any(off)) warn <- c(warn, sprintf("%d TBA events target another year, e.g. %s", sum(off), tm[off][1]))
  }

  dup_rows <- duplicated(ev[c("release_date", "release_time", "official_title")])
  if (any(dup_rows)) err <- c(err, sprintf("%d duplicate source rows (same date, time, title), e.g. '%s' on %s", sum(dup_rows), ev$official_title[dup_rows][1], ev$release_date[dup_rows][1]))
  dup_ids <- unique(ev$event_id[duplicated(ev$event_id)])
  if (length(dup_ids)) err <- c(err, sprintf("%d non-unique event_ids (ambiguous identity), e.g. %s", length(dup_ids), dup_ids[1]))

  months <- sort(unique(substr(ev$release_date[dated], 6, 7)))
  missing_months <- setdiff(sprintf("%02d", 1:12), months)
  if (length(missing_months)) {
    msg <- sprintf("no events in months: %s", paste(missing_months, collapse = ","))
    if (agency == "BLS") err <- c(err, msg) else warn <- c(warn, msg)
  }
  if (!is.null(months_found) && agency == "BLS" && length(months_found) != 12)
    err <- c(err, sprintf("source lists %d of 12 month headings (truncated or incomplete schedule)", length(months_found)))

  if (!is.null(previous) && nrow(previous) > 0 && nrow(ev) < (1 - loss_tolerance) * nrow(previous))
    err <- c(err, sprintf("event count fell from %d to %d (more than %d%% loss)", nrow(previous), nrow(ev), round(loss_tolerance * 100)))

  # Cross-checks against the secondary feed are advisory: they report disagreement, never block.
  for (nm in names(cross)) if (length(cross[[nm]])) warn <- c(warn, cross[[nm]])

  list(errors = err, warnings = warn,
       stats = list(n = nrow(ev), tba = sum(tba), no_time = sum(is.na(ev$release_time) & !tba), months_with_events = length(months),
                    unmatched_types = sort(unique(ev$release_type))))
}

# BLS: compare annual-page rows with the ICS feed for the same year (date, time, title).
bls_cross_check <- function(ev, ics, year) {
  ics <- ics[!is.na(ics$date) & format(ics$date, "%Y") == as.character(year), ]
  strip <- function(x) sub("\\s*\\((P|R)\\)\\s*$", "", x)   # ICS omits the (P)/(R) stage marker
  key_ev <- paste(ev$release_date, ev$release_time, strip(ev$official_title))
  key_ics <- paste(format(ics$date, "%Y-%m-%d"), ics$time, ics$summary)
  a <- setdiff(key_ics, key_ev); b <- setdiff(key_ev, key_ics)
  c(if (length(a)) sprintf("ICS feed has %d %d-events not on the annual page, e.g. %s", length(a), year, a[1]),
    if (length(b)) sprintf("annual page has %d events not in the ICS feed, e.g. %s", length(b), b[1]))
}

# BEA: every scheduled date-time should also appear in the machine-readable feed (it may hold others).
bea_cross_check <- function(ev, stamps) {
  have <- ev$starts_at_utc[!is.na(ev$starts_at_utc)]
  miss <- setdiff(substr(have, 1, 16), substr(stamps, 1, 16))   # minute resolution, UTC
  if (length(miss)) sprintf("%d BEA schedule timestamps absent from release_dates.json, e.g. %s", length(miss), miss[1]) else character()
}
