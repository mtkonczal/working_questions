# Run from repository root: Rscript collections/inflation/scripts/refresh_extra.R
# Then rebuild: Rscript collections/inflation/scripts/build.R
#
# Re-downloads the six measures that the interactive inflation table adds to the FRED download in fred-<stamp>.zip, straight from their
# publishers, and saves each under a new dated name in collections/inflation/inputs/. build.R reads the newest file of each kind.
# This is the only network step for these series. It needs no credentials. A download is kept only if it passes a shape check, so a
# failed or changed source stops the run and leaves the previous files untouched.
#
#   FRED graph CSV     GDPDEF (quarterly), IA001260M (non-housing core PCE services index), STICKCPIM159SFRBATL, CORESTICKM159SFRBATL
#   SF Fed             cyclical and acyclical core PCE, chart 1 (12-month rates)
#   NY Fed             Multivariate Core Trend (MCT) chart data; the point estimate is the fourth column
suppressPackageStartupMessages(library(tidyverse))
inputs <- "collections/inflation/inputs"
stopifnot(dir.exists(inputs))
stamp <- format(Sys.Date(), "%Y%m%d")
today <- Sys.Date()

fetch <- function(url) {
  tmp <- tempfile(fileext = ".csv")
  # System curl, not download.file(): R's built-in downloader fails on these sites in some setups. -f makes an HTTP error a failure.
  # No custom user agent: FRED resets the connection for a browser-style one, and none of the three publishers needs it.
  status <- system2("curl", c("-fsSL", "--retry", "3", "--retry-delay", "2", "--max-time", "90", "-o", shQuote(tmp), shQuote(url)))
  if (status != 0 || !file.exists(tmp) || file.size(tmp) == 0) stop("download failed (curl exit ", status, "): ", url)
  tmp
}

# Each check returns the date of the newest observation so a stale or truncated file is caught before it replaces a good one.
check_fred <- function(id, max_age_days) function(path) {
  d <- read_csv(path, show_col_types = FALSE)
  stopifnot(identical(names(d), c("observation_date", id)), nrow(d) > 100)
  last <- max(d$observation_date[!is.na(d[[id]])]); stopifnot(today - last < max_age_days); last
}
check_sf <- function(path) {
  d <- read_csv(path, show_col_types = FALSE)
  stopifnot(identical(names(d), c("Year-month", "Cyclical inflation", "Acyclical inflation")), nrow(d) > 100)
  ym <- trimws(tail(d$`Year-month`, 1)); last <- as.Date(sprintf("%s-%02d-01", sub("m.*", "", ym), as.integer(sub(".*m", "", ym))))
  stopifnot(today - last < 150); last
}
check_ny <- function(path) {
  hdr <- read_csv(path, skip = 3, n_max = 1, col_names = FALSE, show_col_types = FALSE)
  stopifnot(identical(as.character(hdr$X2), "Date"), identical(as.character(hdr$X4), "MCT"))
  d <- read_csv(path, skip = 4, col_names = FALSE, show_col_types = FALSE)
  last <- max(as.Date(d$X2), na.rm = TRUE); stopifnot(nrow(d) > 100, today - last < 150); last
}

sources <- list(
  list(name = paste0("fred-extra-", stamp, "-GDPDEF.csv"), check = check_fred("GDPDEF", 200),
       url = "https://fred.stlouisfed.org/graph/fredgraph.csv?id=GDPDEF"),
  list(name = paste0("fred-extra-", stamp, "-IA001260M.csv"), check = check_fred("IA001260M", 150),
       url = "https://fred.stlouisfed.org/graph/fredgraph.csv?id=IA001260M"),
  list(name = paste0("fred-extra-", stamp, "-STICKCPIM159SFRBATL.csv"), check = check_fred("STICKCPIM159SFRBATL", 150),
       url = "https://fred.stlouisfed.org/graph/fredgraph.csv?id=STICKCPIM159SFRBATL"),
  list(name = paste0("fred-extra-", stamp, "-CORESTICKM159SFRBATL.csv"), check = check_fred("CORESTICKM159SFRBATL", 150),
       url = "https://fred.stlouisfed.org/graph/fredgraph.csv?id=CORESTICKM159SFRBATL"),
  list(name = paste0("sffed-cyclical-core-pce-", stamp, ".csv"), check = check_sf,
       url = "https://www.frbsf.org/wp-content/uploads/cyclical_acyclical_data_chart_1.csv"),
  list(name = paste0("nyfed-mct-", stamp, ".csv"), check = check_ny,
       url = "https://www.newyorkfed.org/medialibrary/Research/Interactives/Data/mct/mct-chart-data.csv"))

# Download and check everything first; save only when all six pass, so the inputs never mix a new file with a failed one.
staged <- map(sources, function(s) {
  path <- fetch(s$url)
  last <- s$check(path)
  cat(sprintf("%-52s newest observation %s\n", s$name, format(last)))
  path
})
walk2(staged, sources, ~ file.copy(.x, file.path(inputs, .y$name), overwrite = TRUE))
cat("Saved", length(sources), "files to", inputs, "\nNext: Rscript collections/inflation/scripts/build.R\n")
