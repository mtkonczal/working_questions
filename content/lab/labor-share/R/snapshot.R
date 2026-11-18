# Snapshot layer: ONE network step (fetch_*) writes raw bytes into a run; everything after reads the run offline.
# BEA overwrites its flat files in place, so a run keeps its own copy with hashes. BLS responses are saved as returned.

# --- network -----------------------------------------------------------------------------------------------------------------------

fetch_bea_files <- function(raw_dir, base_url = BEA_BASE_URL, files = BEA_FILES, tries = 3) {
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE); log <- list()
  for (f in files) {
    url <- paste0(sub("/+$", "", base_url), "/", f); dest <- file.path(raw_dir, f); ok <- FALSE; err <- NULL
    for (i in seq_len(tries)) {
      res <- tryCatch(utils::download.file(url, dest, mode = "wb", quiet = TRUE, method = "libcurl"), error = function(e) e, warning = function(w) w)
      if (!inherits(res, "condition") && identical(res, 0L) && file.exists(dest) && file.size(dest) > 0) { ok <- TRUE; break }
      err <- if (inherits(res, "condition")) conditionMessage(res) else paste("download.file returned", res); Sys.sleep(2^i)
    }
    if (!ok) stop("Could not download ", url, " after ", tries, " tries: ", err, call. = FALSE)
    log[[length(log) + 1]] <- list(url = url, file = f, bytes = file.size(dest), sha256 = sha256_file(dest),
      retrieved_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    message(sprintf("  BEA %s: %.1f MB", f, file.size(dest) / 1e6))
  }
  log
}

# BLS API v2 allows 20 years per request. Each response is saved verbatim (raw/bls_<start>_<end>.json). The key is read from the
# environment and never written to disk: the saved file is the response body, which does not echo it.
fetch_bls <- function(raw_dir, ids, first = 1947L, last = as.integer(format(Sys.Date(), "%Y"))) {
  key <- Sys.getenv("BLS_KEY"); if (!nzchar(key)) stop("BLS_KEY is not set (.Renviron).", call. = FALSE)
  dir.create(raw_dir, recursive = TRUE, showWarnings = FALSE); log <- list()
  starts <- seq(first, last, by = 20L)
  for (s in starts) {
    e <- min(s + 19L, last)
    body <- jsonlite::toJSON(list(seriesid = ids, startyear = as.character(s), endyear = as.character(e), registrationkey = key,
                                  catalog = TRUE, annualaverage = TRUE), auto_unbox = TRUE)
    r <- httr::POST(BLS_URL, body = body, httr::content_type_json(), httr::timeout(60))
    if (httr::status_code(r) != 200) stop("BLS API HTTP ", httr::status_code(r), " for ", s, "-", e, call. = FALSE)
    txt <- httr::content(r, as = "text", encoding = "UTF-8")
    j <- jsonlite::fromJSON(txt, simplifyVector = FALSE)
    if (!identical(j$status, "REQUEST_SUCCEEDED")) stop("BLS API status ", j$status, ": ", paste(unlist(j$message), collapse = "; "), call. = FALSE)
    if (grepl(key, txt, fixed = TRUE)) stop("BLS response echoes the API key; refusing to save it.", call. = FALSE)
    dest <- file.path(raw_dir, sprintf("bls_%d_%d.json", s, e)); writeLines(txt, dest, useBytes = TRUE)
    log[[length(log) + 1]] <- list(url = BLS_URL, file = basename(dest), years = c(s, e), bytes = file.size(dest), sha256 = sha256_file(dest),
      messages = unlist(j$message), retrieved_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    message(sprintf("  BLS %d-%d: %d series", s, e, length(j$Results$series)))
  }
  log
}

# --- offline -----------------------------------------------------------------------------------------------------------------------

read_bea_raw <- function(raw_dir) {
  miss <- BEA_FILES[!file.exists(file.path(raw_dir, BEA_FILES))]
  if (length(miss)) stop("OFFLINE: missing ", paste(miss, collapse = ", "), " in ", raw_dir, call. = FALSE)
  series <- readr::read_csv(file.path(raw_dir, "SeriesRegister.txt"), col_types = readr::cols(.default = "c", DefaultScale = "d"), progress = FALSE)
  names(series)[names(series) == "%SeriesCode"] <- "SeriesCode"
  data <- readr::read_csv(file.path(raw_dir, "nipadataA.txt"), col_types = readr::cols(`%SeriesCode` = "c", Period = "c", Value = readr::col_number()), progress = FALSE)
  names(data)[names(data) == "%SeriesCode"] <- "SeriesCode"
  p <- readr::problems(data); if (nrow(p)) stop("nipadataA.txt has ", nrow(p), " unparseable value(s)", call. = FALSE)
  if (!all(grepl("^[0-9]{4}$", data$Period))) stop("nipadataA.txt carries a period that is not YYYY.", call. = FALSE)
  list(series = series, data = data)
}

# Wide table: one row per year, one column per BEA_SERIES key, in BILLIONS of current dollars. Stops on any identity mismatch.
extract_bea <- function(raw) {
  out <- NULL
  for (i in seq_len(nrow(BEA_SERIES))) {
    s <- BEA_SERIES[i, ]
    reg <- raw$series[raw$series$SeriesCode == s$code, ]
    if (nrow(reg) != 1) stop("BEA series ", s$code, " (", s$key, ") not found once in SeriesRegister.txt", call. = FALSE)
    tl <- strsplit(reg[["TableId:LineNo"]], "|", fixed = TRUE)[[1]]
    if (!s$where %in% tl) stop("BEA series ", s$code, " (", s$key, ") no longer sits on ", s$where, "; now: ", reg[["TableId:LineNo"]], call. = FALSE)
    if (!identical(reg$SeriesLabel, s$label)) stop("BEA series ", s$code, " label changed: '", reg$SeriesLabel, "' (expected '", s$label, "')", call. = FALSE)
    if (!identical(reg$MetricName, "Current Dollars") || reg$DefaultScale != -6) stop("BEA series ", s$code, " is not current dollars in millions", call. = FALSE)
    d <- raw$data[raw$data$SeriesCode == s$code, c("Period", "Value")]
    d <- data.frame(year = as.integer(d$Period), v = d$Value / 1000)
    names(d)[2] <- s$key
    out <- if (is.null(out)) d else merge(out, d, by = "year", all = TRUE)
  }
  out <- out[out$year >= FIRST_YEAR, ]
  out[order(out$year), ]
}

read_bls_raw <- function(raw_dir) {
  fs <- sort(list.files(raw_dir, pattern = "^bls_[0-9]+_[0-9]+\\.json$", full.names = TRUE))
  if (!length(fs)) stop("OFFLINE: no BLS responses in ", raw_dir, call. = FALSE)
  rows <- list(); titles <- list()
  for (f in fs) {
    j <- jsonlite::fromJSON(f, simplifyVector = FALSE)
    for (s in j$Results$series) {
      titles[[s$seriesID]] <- s$catalog$series_title
      for (d in s$data) if (d$period %in% c("M13", "Q05"))
        rows[[length(rows) + 1]] <- data.frame(id = s$seriesID, year = as.integer(d$year), value = as.numeric(d$value))
    }
  }
  list(data = do.call(rbind, rows), titles = titles)
}

extract_bls <- function(bls) {
  out <- data.frame(year = sort(unique(bls$data$year)))
  for (i in seq_len(nrow(BLS_SERIES))) {
    s <- BLS_SERIES[i, ]
    if (!identical(bls$titles[[s$id]], s$title)) stop("BLS series ", s$id, " title changed: '", bls$titles[[s$id]], "'", call. = FALSE)
    d <- bls$data[bls$data$id == s$id, c("year", "value")]
    if (anyDuplicated(d$year)) stop("BLS series ", s$id, " has duplicate annual values", call. = FALSE)
    names(d)[2] <- s$key
    out <- merge(out, d, by = "year", all.x = TRUE)
  }
  out
}
