# BLS Public Data API v2 retrieval. Network access lives ONLY in sources/.
# Stores the raw JSON response verbatim (lossless). The API key is read from
# Sys.getenv("BLS_KEY") and is never written to disk, logged, or put in metadata.

BLS_URL <- "https://api.bls.gov/publicAPI/v2/timeseries/data/"
BLS_MAX_SERIES <- 50     # v2 limit per query
BLS_MAX_YEARS  <- 20     # v2 limit per query

# One POST. Bounded retries with backoff; failures are returned, not hidden.
bls_post <- function(series, start_year, end_year, max_tries = 3) {
  key <- Sys.getenv("BLS_KEY")
  if (!nzchar(key)) stop("BLS_KEY is not set in the environment.")
  body <- list(seriesid = as.list(series), startyear = as.character(start_year),
               endyear = as.character(end_year), registrationkey = key)
  last_err <- NULL
  for (i in seq_len(max_tries)) {
    resp <- tryCatch(
      httr2::request(BLS_URL) |>
        httr2::req_body_json(body) |>
        httr2::req_timeout(60) |>
        httr2::req_error(is_error = \(r) FALSE) |>
        httr2::req_perform(),
      error = function(e) e)
    if (inherits(resp, "error")) {
      last_err <- conditionMessage(resp)
    } else if (httr2::resp_status(resp) == 200) {
      txt <- httr2::resp_body_string(resp)
      parsed <- jsonlite::fromJSON(txt, simplifyVector = FALSE)
      if (identical(parsed$status, "REQUEST_SUCCEEDED")) {
        return(list(ok = TRUE, raw = txt, parsed = parsed, tries = i))
      }
      last_err <- paste("BLS status:", parsed$status, paste(unlist(parsed$message), collapse = " | "))
    } else {
      last_err <- paste("HTTP", httr2::resp_status(resp))
    }
    Sys.sleep(2^i)  # 2s, 4s, 8s
  }
  list(ok = FALSE, error = gsub(key, "<redacted>", last_err, fixed = TRUE), tries = max_tries)
}

# Plan queries: series grouped by start year, then chunked by series count and
# by year window. Each series is requested from ITS OWN required history start.
plan_bls_queries <- function(series_start, end_year) {
  # series_start: named integer vector, names = series IDs, values = start year
  plan <- list()
  for (sy in sort(unique(series_start))) {
    ids <- names(series_start)[series_start == sy]
    id_chunks <- split(ids, ceiling(seq_along(ids) / BLS_MAX_SERIES))
    windows <- seq(sy, end_year, by = BLS_MAX_YEARS)
    for (ws in windows) {
      we <- min(ws + BLS_MAX_YEARS - 1, end_year)
      for (ch in id_chunks) plan[[length(plan) + 1]] <- list(series = ch, start = ws, end = we)
    }
  }
  plan
}

# Normalize parsed responses to one long table: series_id, year, period, date,
# value (numeric, NA when non-numeric), value_raw, footnote codes.
normalize_bls <- function(parsed_list) {
  rows <- list()
  for (p in parsed_list) {
    for (s in p$Results$series) {
      for (d in s$data) {
        fn <- paste(unlist(lapply(d$footnotes, \(f) f$code)), collapse = ",")
        rows[[length(rows) + 1]] <- data.frame(
          series_id = s$seriesID, year = as.integer(d$year), period = d$period,
          value_raw = d$value, latest = identical(d$latest, "true"),
          footnote_codes = fn, stringsAsFactors = FALSE)
      }
    }
  }
  df <- dplyr::bind_rows(rows)
  df <- df[grepl("^M(0[1-9]|1[0-2])$", df$period), , drop = FALSE]  # monthly only; M13 = annual avg
  df$month <- as.integer(substr(df$period, 2, 3))
  df$date <- as.Date(sprintf("%d-%02d-01", df$year, df$month))
  df$value <- suppressWarnings(as.numeric(df$value_raw))
  df[order(df$series_id, df$date), ]
}
