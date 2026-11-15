# Snapshot layer (copied from collections/pce/R/snapshot.R for the quarterly file; not sourced across collections).
# ONE explicit refresh talks to BEA; everything else reads a saved run.
#
# BEA publishes the NIPA flat files at fixed URLs and overwrites them in place, so a run keeps its own copy of the three files
# under raw/ with hashes. The table extract the build uses (GDP_TABLES_FILE) is derived from those raw bytes by read_nipa_raw()
# and extract_tables() below, and refresh proves it can be rebuilt from raw alone before the run is moved into place.
# The parsing mirrors tidyusmacro::getNIPAFiles (0.3.0): join data to the series register, split `TableId:LineNo` on "|" so a
# series appears once per table line it sits on. tests/run_tests.R compares the two on a saved run.

GDP_RAW_DIR <- "raw"
GDP_TABLES_FILE <- "gdp_tables.csv.gz"

# Download the flat files into raw_dir. Fails loudly: a partial download leaves nothing usable (refresh works in a staging directory).
fetch_bea_files <- function(raw_dir, base_url, files, tries = 3) {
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
      md5 = digest::digest(file = dest, algo = "md5", serialize = FALSE), retrieved_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
    message(sprintf("  %s: %.1f MB", f, file.size(dest) / 1e6))
  }
  log
}

# Read the three raw files exactly as saved. Value is parsed as a number ("22,068" -> 22068); anything unparseable is an error.
read_nipa_raw <- function(raw_dir) {
  need <- c("SeriesRegister.txt", "TablesRegister.txt", "nipadataQ.txt"); miss <- need[!file.exists(file.path(raw_dir, need))]
  if (length(miss)) stop("OFFLINE: raw file(s) missing from ", raw_dir, ": ", paste(miss, collapse = ", "), call. = FALSE)
  series <- readr::read_csv(file.path(raw_dir, "SeriesRegister.txt"), col_types = readr::cols(.default = "c", DefaultScale = "d"), progress = FALSE)
  names(series)[names(series) == "%SeriesCode"] <- "SeriesCode"
  tables <- readr::read_csv(file.path(raw_dir, "TablesRegister.txt"), col_types = readr::cols(.default = "c"), progress = FALSE)
  data <- readr::read_csv(file.path(raw_dir, "nipadataQ.txt"), col_types = readr::cols(`%SeriesCode` = "c", Period = "c", Value = readr::col_number()), progress = FALSE)
  names(data)[names(data) == "%SeriesCode"] <- "SeriesCode"
  p <- readr::problems(data); if (nrow(p)) stop("nipadataQ.txt has ", nrow(p), " unparseable value(s); first: row ", p$row[1], " '", p$actual[1], "'", call. = FALSE)
  if (!all(grepl("^[0-9]{4}Q[1-4]$", data$Period))) stop("nipadataQ.txt carries a period that is not YYYYQq.", call. = FALSE)
  list(series = series, tables = tables, data = data)
}

# One row per (table, line, month) for the requested tables. Columns: TableId, LineNo, SeriesCode, SeriesLabel, MetricName, DefaultScale, Period, date, Value.
extract_tables <- function(raw, table_ids) {
  s <- raw$series[, c("SeriesCode", "SeriesLabel", "MetricName", "DefaultScale", "TableId:LineNo")]
  s <- s |> dplyr::mutate(.tl = strsplit(.data[["TableId:LineNo"]], "|", fixed = TRUE)) |> tidyr::unnest(cols = ".tl") |>
    dplyr::filter(nzchar(.data$.tl)) |>
    dplyr::mutate(TableId = sub(":.*$", "", .data$.tl), LineNo = as.integer(sub("^.*:", "", .data$.tl))) |>
    dplyr::filter(.data$TableId %in% table_ids) |>
    dplyr::select("TableId", "LineNo", "SeriesCode", "SeriesLabel", "MetricName", "DefaultScale")
  miss <- setdiff(table_ids, s$TableId); if (length(miss)) stop("Table(s) not in SeriesRegister.txt: ", paste(miss, collapse = ", "), call. = FALSE)
  out <- dplyr::inner_join(s, raw$data, by = "SeriesCode", relationship = "many-to-many")
  # A quarter is dated by its LAST month, as tidyusmacro::getNIPAFiles does: Q1 -> March, Q2 -> June, Q3 -> September, Q4 -> December.
  out$date <- as.Date(sprintf("%s-%02d-01", substr(out$Period, 1, 4), 3L * as.integer(substr(out$Period, 6, 6))))
  out <- out[order(out$TableId, out$LineNo, out$SeriesCode, out$date), c("TableId", "LineNo", "SeriesCode", "SeriesLabel", "MetricName", "DefaultScale", "Period", "date", "Value")]
  tibble::as_tibble(out)
}

write_tables <- function(df, path) { readr::write_csv(df, path, na = ""); invisible(path) }
read_tables <- function(path) {
  d <- readr::read_csv(path, col_types = readr::cols(TableId = "c", LineNo = "i", SeriesCode = "c", SeriesLabel = "c", MetricName = "c", DefaultScale = "d",
    Period = "c", date = readr::col_date("%Y-%m-%d"), Value = "d"), na = "", progress = FALSE)
  d
}
same_tables <- function(x, y) {
  nrow(x) == nrow(y) && identical(x$TableId, y$TableId) && identical(x$LineNo, y$LineNo) && identical(x$SeriesCode, y$SeriesCode) &&
    identical(x$date, y$date) && identical(x$SeriesLabel, y$SeriesLabel) && isTRUE(all.equal(x$Value, y$Value, tolerance = 1e-12))
}

# Load a saved run's table extract. No package, no network.
load_run <- function(root, run_id) {
  dir <- file.path(root, "collections/gdp/data/runs", run_id)
  if (!dir.exists(dir)) stop("Run not found: ", run_id)
  list(dir = dir, manifest = jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE),
       tables = read_tables(file.path(dir, GDP_TABLES_FILE)))
}
verify_run_hashes <- function(dir) {
  sums <- readLines(file.path(dir, "SHA256SUMS")); bad <- character()
  for (ln in sums) { h <- sub(" .*", "", ln); p <- sub("^[^ ]+ ", "", ln)
    if (!file.exists(file.path(dir, p)) || sha256_file(file.path(dir, p)) != h) bad <- c(bad, p) }
  bad
}
