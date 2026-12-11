# Parsed rows -> normalized event table. Pure functions; no network, no file I/O.

TIMEZONE <- "America/New_York"

bls_release_type <- function(title) slugify(sub("\\s*\\((P|R)\\)\\s*$", "", title))

# Ordered rules; first match wins. Unmatched titles keep a stable slug of their leading phrase, so they stay visible.
BEA_TYPE_RULES <- c(
  "^gross domestic product by state"                         = "gdp-by-state-personal-income-by-state",
  "^(gross domestic product|gdp) by county"                  = "gdp-by-county-personal-income-by-county",
  "^real personal consumption expenditures by state"         = "real-pce-by-state",
  "^(gdp|gross domestic product)( \\(|,)"                    = "gdp",
  "^personal income and outlays"                             = "personal-income-outlays",
  "^u\\.s\\. international trade in goods and services"      = "trade-goods-services",
  "^u\\.s\\. international transactions and investment position" = "international-transactions-iip",
  "^u\\.s\\. international transactions"                     = "international-transactions",
  "^u\\.s\\. international investment position"              = "international-investment-position"
)

bea_release_type <- function(title) {
  lt <- tolower(title)
  for (i in seq_along(BEA_TYPE_RULES)) if (grepl(names(BEA_TYPE_RULES)[i], lt)) return(unname(BEA_TYPE_RULES[i]))
  slugify(sub(",.*$", "", title))
}

# starts_at_utc for rows with both date and time; DST handled by the America/New_York zone database.
eastern_to_utc <- function(date, time) {
  out <- rep(NA_character_, length(date))
  ok <- !is.na(date) & !is.na(time)
  if (any(ok)) {
    local <- as.POSIXct(paste(format(date[ok], "%Y-%m-%d"), time[ok]), format = "%Y-%m-%d %H:%M", tz = TIMEZONE)
    out[ok] <- format(local, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
  }
  out
}

# `raw` carries agency, official_title, reference_period, estimate_stage, release_date, release_time,
# schedule_status, source_url, source_kind, source_row, parse_issue.
normalize_events <- function(raw, retrieved_at, snapshot_id) {
  if (!nrow(raw)) stop("normalize_events: no rows")
  type <- ifelse(raw$agency == "BLS", vapply(raw$official_title, bls_release_type, ""), vapply(raw$official_title, bea_release_type, ""))
  ref  <- ifelse(is.na(raw$reference_period), "no-period", slugify(raw$reference_period))
  # Identity ignores the scheduled date so a rescheduled release keeps its id.
  id <- paste0(tolower(raw$agency), ":", type, ":", ref, ifelse(is.na(raw$estimate_stage), "", paste0(":", raw$estimate_stage)))
  ev <- tibble::tibble(
    event_id = unname(id), agency = raw$agency, release_type = unname(type), official_title = raw$official_title,
    reference_period = raw$reference_period, estimate_stage = raw$estimate_stage,
    release_date = format(raw$release_date, "%Y-%m-%d"), release_time = raw$release_time,
    target_month = if ("target_month" %in% names(raw)) raw$target_month else NA_character_, timezone = TIMEZONE,
    schedule_status = raw$schedule_status, source_url = raw$source_url, source_kind = raw$source_kind,
    retrieved_at = retrieved_at, snapshot_id = snapshot_id)
  ev$starts_at_utc <- eastern_to_utc(raw$release_date, raw$release_time)
  ev$parse_issue <- raw$parse_issue
  ev$source_row <- raw$source_row
  ev[order(ev$release_date, ev$release_time, ev$agency, ev$official_title, method = "radix"), ]
}

# Compare a candidate with the previous accepted events for the same agency/year.
# Matching is by event_id; ids that repeat on either side are ambiguous and never silently merged.
diff_events <- function(new, old) {
  empty <- function() tibble::tibble(event_id = character(), official_title = character(), release_date = character(), release_time = character())
  if (is.null(old) || !nrow(old))
    return(list(has_previous = FALSE, added = new[, names(empty())], changed = tibble::tibble(event_id = character(), field = character(), old = character(), new = character()),
                missing = empty(), ambiguous = character()))
  ambiguous <- union(new$event_id[duplicated(new$event_id)], old$event_id[duplicated(old$event_id)])
  common <- setdiff(intersect(new$event_id, old$event_id), ambiguous)
  fields <- c("official_title", "release_date", "release_time", "schedule_status")
  ch <- list()
  for (id in common) {
    n <- new[new$event_id == id, ][1, ]; o <- old[old$event_id == id, ][1, ]
    for (f in fields) {
      a <- as.character(o[[f]]); b <- as.character(n[[f]])
      a <- if (is.na(a)) "" else a; b <- if (is.na(b)) "" else b
      if (!identical(a, b)) ch[[length(ch) + 1]] <- tibble::tibble(event_id = id, field = f, old = a, new = b)
    }
  }
  changed <- if (length(ch)) do.call(rbind, ch) else tibble::tibble(event_id = character(), field = character(), old = character(), new = character())
  keep <- function(d) { d <- tibble::as_tibble(d); for (c in names(empty())) if (!c %in% names(d)) d[[c]] <- NA_character_; d[, names(empty())] }
  list(has_previous = TRUE,
       added = keep(new[!new$event_id %in% old$event_id & !new$event_id %in% ambiguous, ]),
       changed = changed,
       missing = keep(old[!old$event_id %in% new$event_id & !old$event_id %in% ambiguous, ]),
       ambiguous = ambiguous)
}

format_diff <- function(d, label) {
  if (!d$has_previous) return(paste0(label, ": no previous calendar data for this agency/year; all ", nrow(d$added), " events are new."))
  line <- function(x) sprintf("  %s | %s %s | %s", x$event_id, x$release_date, x$release_time %||% "--", x$official_title)
  c(sprintf("%s: %d added, %d changed fields, %d missing from new response (missing does not mean canceled), %d ambiguous",
            label, nrow(d$added), nrow(d$changed), nrow(d$missing), length(d$ambiguous)),
    if (nrow(d$added)) c("Added:", vapply(seq_len(nrow(d$added)), function(i) line(d$added[i, ]), "")),
    if (nrow(d$changed)) c("Changed:", sprintf("  %s | %s: '%s' -> '%s'", d$changed$event_id, d$changed$field, d$changed$old, d$changed$new)),
    if (nrow(d$missing)) c("Missing:", vapply(seq_len(nrow(d$missing)), function(i) line(d$missing[i, ]), "")),
    if (length(d$ambiguous)) c("Ambiguous ids (review required):", paste0("  ", d$ambiguous)))
}
