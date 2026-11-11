# Pull a single monthly series from the BLS API (replaces the old FRED pulls).
# Same approach as BLS-CPS-Jobs-Numbers: blsR, with the key in BLS_KEY (.Renviron).
#
# Series used in this repo (identical to the FRED series they replace; checked
# against FRED for 1976-2026 with zero differences):
#   LNS14000000  Unemployment rate, SA          (FRED: UNRATE)
#   CUSR0000SA0  CPI-U, all items, SA, 1982-84=100 (FRED: CPIAUCSL)
#   CES0500000003 Average hourly earnings, total private, SA (FRED: CES0500000003)
#
# Returns tibble(date, value). Every month from the first to the last observation
# is present, with NA where BLS published nothing (e.g. Oct 2025, the shutdown
# gap), so lag(value, k) is always k calendar months back.
library(blsR)
library(dplyr)
library(tidyr)

prep_BLS_data <- function(series_id,
                          start_year = 1976,
                          end_year = as.integer(format(Sys.Date(), "%Y"))) {
  key <- Sys.getenv("BLS_KEY")
  if (!nzchar(key)) stop("BLS_KEY is not set; add it to .Renviron.")
  bls_set_key(key)

  # blsR splits requests longer than the API's 20-year limit automatically.
  raw <- get_n_series_table(
    series_id,
    api_key = bls_get_key(),
    start_year = start_year,
    end_year = end_year,
    tidy = TRUE
  )
  if (is.null(raw) || nrow(raw) == 0 || !series_id %in% names(raw)) {
    stop("BLS API returned no data for ", series_id)
  }

  raw %>%
    transmute(
      date = as.Date(sprintf("%d-%02d-01", year, month)),
      value = suppressWarnings(as.numeric(.data[[series_id]]))
    ) %>%
    arrange(date) %>%
    complete(date = seq(min(date), max(date), by = "month"))
}
