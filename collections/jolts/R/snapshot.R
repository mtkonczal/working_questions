# Snapshot layer. ONE explicit refresh talks to the BLS API; everything else reads a saved run.
# A run keeps the raw JSON responses verbatim under raw/ and the normalized long table (SERIES_FILE) derived from them.
# replay_raw() rebuilds that table from the raw bytes alone, offline; refresh proves the two agree before the run is moved into place.

JOLTS_RAW_DIR <- "raw"
SERIES_FILE <- "series_long.csv"

# Every pinned series: id, family (jolts | cps), key. Industries repeat the total nonfarm rates; IDs are de-duplicated.
# The hires and quits rates by industry swap the data-element suffix of each pinned openings ID (JOR -> HIR, QUR).
INDUSTRY_MEASURES <- c(JOR = "job openings", HIR = "hires", QUR = "quits")
industry_ids <- function(cfg, measure = "JOR") sub("JOR$", measure, vapply(cfg$series$industries, \(s) s$id, ""))
all_series <- function(cfg) {
  j <- cfg$series$jolts; ind <- cfg$series$industries; c <- cfg$series$cps
  lab <- vapply(ind, \(s) s$label, "")
  by_industry <- do.call(rbind, lapply(names(INDUSTRY_MEASURES), \(m)
    data.frame(id = industry_ids(cfg, m), family = "jolts", key = paste0("industry ", INDUSTRY_MEASURES[[m]], ": ", lab))))
  d <- rbind(data.frame(id = vapply(j, \(s) s$id, ""), family = "jolts", key = names(j)), by_industry,
             data.frame(id = vapply(c, \(s) s$id, ""), family = "cps", key = names(c)))
  rownames(d) <- NULL; d[!duplicated(d$id), ]
}

write_series <- function(df, path) { write.csv(df, path, row.names = FALSE); invisible(path) }
read_series <- function(path) {
  d <- read.csv(path, stringsAsFactors = FALSE, colClasses = c(series_id = "character", period = "character", value_raw = "character", footnote_codes = "character"))
  d$date <- as.Date(d$date); d$value <- suppressWarnings(as.numeric(d$value_raw)); d$latest <- as.logical(d$latest); d
}
same_series <- function(x, y) {
  nrow(x) == nrow(y) && identical(x$series_id, y$series_id) && identical(x$date, y$date) && identical(x$value_raw, y$value_raw) &&
    identical(x$footnote_codes, y$footnote_codes) && isTRUE(all.equal(x$value, y$value))
}
# Rebuild the long table from the saved raw JSON. A missing raw directory is an error, so a rebuild can never reach the network.
replay_raw <- function(run_dir) {
  files <- sort(list.files(file.path(run_dir, JOLTS_RAW_DIR), pattern = "\\.json$", full.names = TRUE))
  if (!length(files)) stop("OFFLINE: no saved API responses under ", file.path(run_dir, JOLTS_RAW_DIR), call. = FALSE)
  normalize_bls(lapply(files, \(f) jsonlite::fromJSON(paste(readLines(f, warn = FALSE, encoding = "UTF-8"), collapse = "\n"), simplifyVector = FALSE)))
}

load_run <- function(root, run_id) {
  dir <- file.path(root, "collections/jolts/data/runs", run_id)
  if (!dir.exists(dir)) stop("Run not found: ", run_id)
  list(dir = dir, manifest = jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE), long = read_series(file.path(dir, SERIES_FILE)))
}
verify_run_hashes <- function(dir) {
  sums <- readLines(file.path(dir, "SHA256SUMS")); bad <- character()
  for (ln in sums) { h <- sub(" .*", "", ln); p <- sub("^[^ ]+ ", "", ln)
    if (!file.exists(file.path(dir, p)) || sha256_file(file.path(dir, p)) != h) bad <- c(bad, p) }
  bad
}
