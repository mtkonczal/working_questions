# Shared helpers for the release calendar. No network access except fetch_raw().

`%||%` <- function(a, b) if (is.null(a) || length(a) == 0 || (length(a) == 1 && is.na(a))) b else a

utc_now     <- function() format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
utc_compact <- function() format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")

sha256_file <- function(path) digest::digest(file = path, algo = "sha256", serialize = FALSE)
sha256_chr  <- function(x) digest::digest(x, algo = "sha256", serialize = FALSE)

slugify <- function(x) {
  x <- tolower(x)
  x <- gsub("&", " and ", x, fixed = TRUE)
  x <- gsub("[^a-z0-9]+", "-", x)
  gsub("^-+|-+$", "", x)
}

# "--key value" and bare "--flag" arguments -> named list.
parse_args <- function(args = commandArgs(trailingOnly = TRUE)) {
  out <- list(); i <- 1
  while (i <= length(args)) {
    a <- args[i]
    if (!startsWith(a, "--")) stop("Unexpected argument: ", a)
    key <- sub("^--", "", a)
    if (i < length(args) && !startsWith(args[i + 1], "--")) { out[[key]] <- args[i + 1]; i <- i + 2 }
    else { out[[key]] <- TRUE; i <- i + 1 }
  }
  out
}

# calendar/ directory, found from the running script (calendar/scripts/*.R or calendar/tests/*.R).
calendar_dir <- function() {
  env <- Sys.getenv("CALENDAR_DIR")
  if (nzchar(env)) return(normalizePath(env))
  f <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
  if (!length(f)) stop("Cannot locate calendar/: run via Rscript or set CALENDAR_DIR")
  normalizePath(dirname(dirname(f[1])))
}
repo_root <- function() dirname(calendar_dir())

read_text <- function(path) paste(readLines(path, warn = FALSE, encoding = "UTF-8"), collapse = "\n")

MONTHS <- tolower(month.name)

# "January 8, 2026" -> Date (locale independent); NA if it does not parse.
parse_month_day_year <- function(month, day, year) {
  m <- match(tolower(month), MONTHS)
  if (is.na(m)) return(as.Date(NA))
  d <- suppressWarnings(as.Date(sprintf("%04d-%02d-%02d", as.integer(year), m, as.integer(day))))
  d
}

# Clock text -> list(time = "HH:MM" or NA, tba = logical, issue = NA or message). Never infers a missing time.
parse_clock <- function(x) {
  x <- gsub(" ", " ", x %||% "", fixed = TRUE)
  x <- trimws(x)
  if (!nzchar(x)) return(list(time = NA_character_, tba = FALSE, issue = NA_character_))
  if (grepl("^(tba|tbd|to be announced|to be determined)$", x, ignore.case = TRUE))
    return(list(time = NA_character_, tba = TRUE, issue = NA_character_))
  m <- regmatches(x, regexec("^([0-9]{1,2}):([0-9]{2})\\s*([AaPp])\\.?[Mm]\\.?$", x))[[1]]
  if (length(m) != 4) return(list(time = NA_character_, tba = FALSE, issue = paste0("unparseable time: '", x, "'")))
  h <- as.integer(m[2]); mi <- as.integer(m[3]); pm <- toupper(m[4]) == "P"
  if (h < 1 || h > 12 || mi > 59) return(list(time = NA_character_, tba = FALSE, issue = paste0("invalid time: '", x, "'")))
  h <- (h %% 12) + if (pm) 12 else 0
  list(time = sprintf("%02d:%02d", h, mi), tba = FALSE, issue = NA_character_)
}

status_from_text <- function(x) {
  x <- tolower(x %||% "")
  if (grepl("cancel+ed", x)) "canceled"
  else if (grepl("postponed", x)) "postponed"
  else "scheduled"
}

# Download one URL into dest_dir/name and describe it. Fails loudly on non-200 or an access-denied page.
# Raw files are never overwritten.
fetch_raw <- function(url, dest_dir, name, user_agent, delay = 0, allow_404 = FALSE) {
  if (delay > 0) Sys.sleep(delay)
  dir.create(dest_dir, recursive = TRUE, showWarnings = FALSE)
  file <- file.path(dest_dir, name)
  if (file.exists(file)) stop("Refusing to overwrite raw file: ", file)
  resp <- httr2::request(url) |>
    httr2::req_user_agent(user_agent) |>
    httr2::req_timeout(60) |>
    httr2::req_retry(max_tries = 2, is_transient = function(r) httr2::resp_status(r) %in% c(429, 500, 502, 503, 504)) |>
    httr2::req_error(is_error = function(r) FALSE) |>
    httr2::req_perform()
  status <- httr2::resp_status(resp)
  body <- httr2::resp_body_raw(resp)
  writeBin(body, file)
  rec <- list(name = name, url = url, final_url = resp$url, status = status, retrieved_at = utc_now(),
              bytes = length(body), sha256 = sha256_file(file), file = file)
  if (status == 404 && allow_404) return(rec)
  if (status != 200) stop(sprintf("HTTP %d from %s (raw response kept at %s)", status, url, file))
  if (grepl("Access Denied", rawToChar(body[seq_len(min(length(body), 2000))]), fixed = TRUE))
    stop("Access denied by ", url, " (raw response kept at ", file, ")")
  rec
}

load_calendar_json <- function(path) {
  if (!file.exists(path)) return(NULL)
  jsonlite::fromJSON(path, simplifyVector = TRUE)
}

EVENT_COLS <- c("event_id", "agency", "release_type", "official_title", "reference_period", "estimate_stage",
                "release_date", "release_time", "target_month", "timezone", "schedule_status", "source_url", "source_kind",
                "retrieved_at", "snapshot_id")
