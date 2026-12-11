# Release-morning polling: wait for an agency to post the target month before a refresh downloads anything.
#
# At 8:30 ET the agency's files can lag by seconds to minutes. A refresh that starts early downloads last month's data and saves a
# "stale" run. wait_for_release() polls a cheap canary instead and returns only when the target month is posted, so the expensive
# download runs once, on complete data. Nothing here writes to disk: a timeout leaves latest.txt, runs/ and builds/ untouched.
#
# check_fn() contract (the canary):
#   returns TRUE                    the target month is published: stop waiting
#   returns FALSE                   not posted yet: retry
#   signals release_transient       429/5xx/timeout/connection error: retry (honoring retry_after, seconds, when present)
#   signals release_fatal           400/401/403/404 or a configuration error: stop at once, no retry
#   signals any other error         treated as fatal (a bug in the canary must not be retried for five minutes)
# canary_get() below raises the right condition for an HTTP request, so most canaries are a few lines (see bls_series_canary()).
#
# The jitter uses R's RNG without setting a seed on purpose: new_id() (utils.R) draws run/build suffixes from the same RNG,
# and a fixed seed would make two runs started in the same second collide.

release_condition <- function(class, message, retry_after = NULL, status = NA_integer_) {
  structure(class = c(class, "release_poll", "error", "condition"),
            list(message = message, call = NULL, retry_after = retry_after, status = status))
}
release_transient <- function(message, retry_after = NULL, status = NA_integer_) stop(release_condition("release_transient", message, retry_after, status))
release_fatal <- function(message, status = NA_integer_) stop(release_condition("release_fatal", message, NULL, status))

TRANSIENT_HTTP <- c(429L, 500L, 502L, 503L, 504L)
FATAL_HTTP <- c(400L, 401L, 403L, 404L)

# Retry-After is either delta-seconds or an HTTP date (RFC 9110 10.2.3). Returns seconds from now, or NULL.
parse_retry_after <- function(x, now = Sys.time()) {
  if (is.null(x) || !nzchar(x)) return(NULL)
  x <- trimws(x)
  if (grepl("^[0-9]+$", x)) return(as.numeric(x))
  t <- suppressWarnings(as.POSIXct(strptime(x, "%a, %d %b %Y %H:%M:%S", tz = "GMT")))
  if (is.na(t)) return(NULL)
  max(0, as.numeric(difftime(t, now, units = "secs")))
}

# One HTTP request with explicit connect and read timeouts, classified for wait_for_release(). Returns the httr response on 200, 206 or 304.
# `body` (a list) is sent as JSON with POST. Error messages name the URL only, never the body (which may carry an API key).
canary_get <- function(url, user_agent, headers = character(), connect_timeout = 5, read_timeout = 20, body = NULL) {
  opts <- list(httr::user_agent(user_agent), httr::add_headers(.headers = headers),
               httr::config(connecttimeout = connect_timeout), httr::timeout(read_timeout))
  resp <- tryCatch(
    if (is.null(body)) do.call(httr::GET, c(list(url), opts))
    else do.call(httr::POST, c(list(url, body = jsonlite::toJSON(body, auto_unbox = TRUE), httr::content_type_json()), opts)),
    error = function(e) release_transient(paste0("network error for ", url, ": ", conditionMessage(e))))
  code <- httr::status_code(resp)
  if (code %in% c(200L, 206L, 304L)) return(resp)
  if (code %in% TRANSIENT_HTTP)
    release_transient(paste0("HTTP ", code, " for ", url), parse_retry_after(httr::headers(resp)[["retry-after"]]), code)
  if (code %in% FATAL_HTTP)
    release_fatal(paste0("HTTP ", code, " for ", url, if (code == 403) " (BLS rejects requests without a contact email in the User-Agent)" else ""), code)
  release_fatal(paste0("unexpected HTTP ", code, " for ", url), code)   # anything else is not a known transient: do not spin on it
}

# Poll check_fn() until it returns TRUE. Capped exponential backoff: initial_wait * 2^(attempt-1), capped at max_wait, times a uniform
# jitter in [1 - jitter, 1 + jitter]. A Retry-After from the server raises the wait to at least that long (still bounded by the deadline).
# Returns invisibly a list(attempts, waited_sec). On timeout signals release_timeout; on a fatal error re-signals release_fatal.
# `sleep` and `clock` are injectable for tests.
wait_for_release <- function(check_fn, timeout_sec = 300, initial_wait = 4, max_wait = 15, jitter = 0.2,
                             sleep = Sys.sleep, clock = Sys.time, log = function(...) message(...)) {
  stopifnot(is.function(check_fn), timeout_sec >= 0, initial_wait > 0, max_wait >= initial_wait, jitter >= 0, jitter < 1)
  t0 <- clock(); attempt <- 0L
  elapsed <- function() as.numeric(difftime(clock(), t0, units = "secs"))
  repeat {
    attempt <- attempt + 1L
    outcome <- tryCatch(
      if (isTRUE(check_fn())) "ready" else "not_ready",
      release_transient = function(e) e,
      release_fatal = function(e) stop(e),
      error = function(e) stop(release_condition("release_fatal", paste0("canary error: ", conditionMessage(e)))))
    if (identical(outcome, "ready")) {
      log(sprintf("poll: target month published (attempt %d, %.0fs waited)", attempt, elapsed()))
      return(invisible(list(attempts = attempt, waited_sec = elapsed())))
    }
    base <- min(max_wait, initial_wait * 2^(attempt - 1L))
    wait <- base * stats::runif(1, 1 - jitter, 1 + jitter)
    reason <- "target month not yet published"
    if (inherits(outcome, "release_transient")) {
      reason <- conditionMessage(outcome)
      if (!is.null(outcome$retry_after)) wait <- max(wait, outcome$retry_after)   # a floor: Retry-After 0 must not become a tight loop
    }
    remaining <- timeout_sec - elapsed()
    if (remaining <= 0)
      stop(release_condition("release_timeout", sprintf("gave up after %.0fs and %d attempt(s): %s", elapsed(), attempt, reason)))
    wait <- min(wait, remaining)
    log(sprintf("poll: attempt %d: %s; retrying in %.1fs (%.0fs left)", attempt, reason, wait, remaining))
    sleep(wait)
  }
}

# Canary for BLS LABSTAT flat-file databases (cu, ce, ...): the <db>.series file lists end_year/end_period for every series. Ready when
# each listed series ends at or after the target month. Uses a conditional GET (If-None-Match / If-Modified-Since) so an unchanged
# 1.3 MB file costs a 304, not a download. series_ids are matched at the start of a line followed by whitespace (BLS pads the column).
bls_series_canary <- function(db, series_ids, ref_month, email, connect_timeout = 5, read_timeout = 20) {
  if (!nzchar(email %||% "")) release_fatal("BLS_CONTACT_EMAIL is not set. BLS rejects downloads without a contact address.")
  if (!grepl("^[a-z]{2}$", db)) release_fatal(paste0("bad BLS database code: ", db))
  target <- month_index(ref_month)
  if (is.na(target)) release_fatal(paste0("bad reference month: ", ref_month))
  url <- sprintf("https://download.bls.gov/pub/time.series/%s/%s.series", db, db)
  etag <- NULL; last_mod <- NULL; last_ready <- FALSE
  function() {
    hdr <- c(`If-None-Match` = etag, `If-Modified-Since` = last_mod)
    resp <- canary_get(url, email, headers = hdr, connect_timeout = connect_timeout, read_timeout = read_timeout)
    if (httr::status_code(resp) == 304L) return(last_ready)        # unchanged since the last check: same answer
    h <- httr::headers(resp); etag <<- h[["etag"]]; last_mod <<- h[["last-modified"]]
    lines <- strsplit(httr::content(resp, as = "text", encoding = "UTF-8"), "\n", fixed = TRUE)[[1]]
    head <- strsplit(lines[1], "\t", fixed = TRUE)[[1]] |> trimws()
    iy <- match("end_year", head); ip <- match("end_period", head)
    if (is.na(iy) || is.na(ip)) release_fatal(paste0(url, " has no end_year/end_period columns; the canary needs updating"))
    ends <- vapply(series_ids, function(id) {
      row <- lines[startsWith(lines, id) & grepl(paste0("^", id, "\\s"), lines)]
      if (length(row) != 1L) release_fatal(paste0(id, " not found exactly once in ", url))
      f <- trimws(strsplit(row, "\t", fixed = TRUE)[[1]])
      as.integer(f[iy]) * 12L + as.integer(sub("^M", "", f[ip]))
    }, integer(1))
    if (anyNA(ends)) release_fatal(paste0(url, " has an unreadable end_year/end_period for ", paste(series_ids[is.na(ends)], collapse = ", ")))
    last_ready <<- all(ends >= target)
    last_ready
  }
}

# Period arithmetic for canaries: "2026-11" (monthly) or a quarter-end month "2026-09" -> comparable integers.
month_index <- function(ref_month) as.integer(substr(ref_month, 1, 4)) * 12L + as.integer(substr(ref_month, 6, 7))
# BLS API periods: "M11" monthly, "Q03" quarterly (quarter q ends in month 3q). Returns a month index comparable to month_index().
bls_period_index <- function(year, period) {
  n <- as.integer(sub("^[MQ]", "", period))
  as.integer(year) * 12L + ifelse(startsWith(period, "Q"), 3L * n, n)
}

# Canary for the BLS Public Data API v2 (collections that pull through the API: jobs, JOLTS, ECI). One POST for a few headline series;
# ready when every series has an observation at or after the target month (quarterly ECI: the quarter ending in ref_month).
# The key travels in the POST body and never appears in a message. A "daily threshold" refusal is fatal: retrying cannot help.
bls_api_canary <- function(series_ids, ref_month, key, connect_timeout = 5, read_timeout = 30) {
  if (!nzchar(key %||% "")) release_fatal("BLS_KEY is not set (environment or ~/.Renviron).")
  target <- month_index(ref_month); if (is.na(target)) release_fatal(paste0("bad reference month: ", ref_month))
  url <- "https://api.bls.gov/publicAPI/v2/timeseries/data/"
  yr <- substr(ref_month, 1, 4)
  function() {
    resp <- canary_get(url, "WorkingQuestions-release-canary", connect_timeout = connect_timeout, read_timeout = read_timeout,
                       body = list(seriesid = as.list(series_ids), startyear = yr, endyear = yr, registrationkey = key))
    js <- jsonlite::fromJSON(httr::content(resp, as = "text", encoding = "UTF-8"), simplifyVector = FALSE)
    msg <- paste(unlist(js$message), collapse = "; ")
    if (!identical(js$status, "REQUEST_SUCCEEDED")) {
      if (grepl("threshold|invalid key|key is invalid", msg, ignore.case = TRUE)) release_fatal(paste0("BLS API refused the canary: ", msg))
      release_transient(paste0("BLS API status ", js$status %||% "missing", ": ", msg))
    }
    ser <- js$Results$series %||% list()
    got <- setNames(vapply(ser, function(s) {
      d <- s$data %||% list(); if (!length(d)) return(NA_integer_)
      max(vapply(d, function(o) bls_period_index(o$year, o$period), integer(1)))
    }, integer(1)), vapply(ser, function(s) s$seriesID %||% "", ""))
    if (length(setdiff(series_ids, names(got)))) release_fatal(paste0("BLS API returned no entry for ", paste(setdiff(series_ids, names(got)), collapse = ", ")))
    all(!is.na(got[series_ids]) & got[series_ids] >= target)
  }
}

# Canary for BEA NIPA flat files (nipadataM.txt / nipadataQ.txt, sorted by series code, then period). A Range request reads only the last
# `tail_bytes` and takes the newest Period among those rows: the release is posted when it reaches the target month (2026M11) or quarter
# (2026Q3 for a quarter-end ref_month). For later GDP estimates the quarter is already there, so `modified_after` (UTC POSIXct, e.g. when
# the previous estimate's run was saved) also requires the file's Last-Modified to be newer.
bea_tail_canary <- function(file_url, ref_month, modified_after = NULL, tail_bytes = 4096, connect_timeout = 5, read_timeout = 20) {
  target <- month_index(ref_month); if (is.na(target)) release_fatal(paste0("bad reference month: ", ref_month))
  function() {
    resp <- canary_get(file_url, "WorkingQuestions-release-canary", headers = c(Range = paste0("bytes=-", tail_bytes)),
                       connect_timeout = connect_timeout, read_timeout = read_timeout)
    txt <- httr::content(resp, as = "text", encoding = "UTF-8")
    rows <- strsplit(txt, "\n", fixed = FALSE)[[1]]
    if (httr::status_code(resp) == 206L) rows <- rows[-1]                     # the first row of a byte range is usually cut
    per <- regmatches(rows, regexpr("[0-9]{4}[MQ][0-9]{1,2}", rows))
    if (!length(per)) release_fatal(paste0("no Period values in the tail of ", file_url, "; the canary needs updating"))
    idx <- vapply(per, function(p) { y <- as.integer(substr(p, 1, 4)); n <- as.integer(substr(p, 6, 7))
      y * 12L + if (substr(p, 5, 5) == "Q") 3L * n else n }, integer(1))
    ready <- max(idx) >= target
    if (ready && !is.null(modified_after)) {
      lm <- httr::headers(resp)[["last-modified"]]
      t <- if (is.null(lm)) NA else as.POSIXct(strptime(lm, "%a, %d %b %Y %H:%M:%S", tz = "GMT"))
      if (is.na(t)) release_fatal(paste0(file_url, " sent no usable Last-Modified header"))
      ready <- t > modified_after
    }
    ready
  }
}

# The one call a refresh script makes. Skipped for a rehearsal or --no-wait. make_check is a FUNCTION returning the canary, so a
# configuration error inside it (missing key, bad month) is reported the same way. --wait-timeout SEC overrides the 300-second default.
# Exits 75 on timeout and 2 on a fatal error, before the caller has created any run directory.
release_wait <- function(args, rehearsal, make_check, label = "release") {
  if (rehearsal || "--no-wait" %in% args) return(invisible(NULL))
  i <- which(args == "--wait-timeout"); timeout <- if (length(i)) suppressWarnings(as.numeric(args[i + 1])) else 300
  if (is.na(timeout) || timeout < 0) { message("Bad --wait-timeout"); quit(status = 2) }
  tryCatch(wait_for_release(make_check(), timeout_sec = timeout),
    release_timeout = function(e) { message("WAIT TIMED OUT (", label, "): ", conditionMessage(e), ". Nothing was downloaded or saved."); quit(status = 75) },
    release_fatal = function(e) { message("WAIT FAILED (", label, "): ", conditionMessage(e), ". Nothing was downloaded or saved."); quit(status = 2) })
  invisible(NULL)
}

`%||%` <- function(a, b) if (is.null(a)) b else a
