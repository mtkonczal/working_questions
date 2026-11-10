# Shared CPI transforms. Pure functions of a saved weighted table: no network, no files, no globals.
#
# Source of truth for each rule is the sibling repo BLS-CPI-Inflation-Analysis (see collections/cpi/INVENTORY.md):
#   * Pchange*/Wchange*  <- scripts/02_general_graphic_scripts.R::create_cpi_changes
#   * 3/6 and 5-part onion <- 01_three_six_and_onion.R
# One intended departure, flagged in collections/cpi/DECISIONS.md: horizons are matched BY CALENDAR MONTH (a missing month yields NA),
# never by row position. BLS omits rows for intermittently priced items and for months not collected (October 2025), so a
# positional lag() silently reaches across the hole.

us_series <- function(cpi, seasonal = c("S", "U")) {
  seasonal <- match.arg(seasonal)
  cpi[cpi$area_code == "0000" & cpi$periodicity_code == "R" & cpi$period != "M13" & cpi$seasonal == seasonal, ]
}

# Rows exist only where BLS published a row. Join the value k months earlier by (item, date) instead of lag().
.shift_value <- function(df, k, nm) {
  s <- df[, c("item_code", "date", "value")]
  s$date <- seq_months(s$date, k)
  names(s)[3] <- nm
  s
}
seq_months <- function(d, k) { lt <- as.POSIXlt(d); lt$mon <- lt$mon + k; as.Date(lt) }

add_changes <- function(df) {
  for (k in c(1, 3, 6, 12)) df <- dplyr::left_join(df, .shift_value(df, k, paste0("v_l", k)), by = c("item_code", "date"), relationship = "many-to-one")
  df |> dplyr::mutate(
    Pchange1 = value / v_l1 - 1, Pchange1a = (1 + Pchange1)^12 - 1,
    Wchange1 = Pchange1 * weight / 100, Wchange1a = (1 + Wchange1)^12 - 1,
    Pchange3 = value / v_l3 - 1, Pchange3a = (1 + Pchange3)^4 - 1,
    Pchange6 = value / v_l6 - 1, Pchange6a = (1 + Pchange6)^2 - 1,
    Pchange12 = value / v_l12 - 1)
}

# Source rule (0_run_analysis.R::fill_single_na_geomean): a series with exactly ONE missing observation among rows present,
# with positive neighbours on both sides, gets the geometric mean of its neighbours. Applied only where the source script applied it.
fill_single_na_geomean <- function(df) {
  df |> dplyr::arrange(series_id, date) |> dplyr::group_by(series_id) |>
    dplyr::mutate(.prev = dplyr::lag(value), .next = dplyr::lead(value), .n_na = sum(is.na(value)),
      filled = is.na(value) & .n_na == 1L & !is.na(.prev) & !is.na(.next) & .prev > 0 & .next > 0,
      value = dplyr::if_else(filled, sqrt(.prev * .next), as.numeric(value))) |>
    dplyr::select(-.prev, -.next, -.n_na) |> dplyr::ungroup()
}

item_rows <- function(df, name) df[df$item_name == name, ]
latest_date <- function(df, col = "value") max(df$date[!is.na(df[[col]])])

# ---- store-stage interpolation ----------------------------------------------------------------------------------------------------------
# Applies the source rule (fill_single_na_geomean above) to every monthly series in the saved table and records the result NEXT TO the
# published value: `value` stays exactly what BLS published; `value_interp` is `value` with isolated missing months filled by the geometric
# mean of the neighbouring months; `interpolated` flags the filled rows. Annual-average rows (M13) are left alone.
# Rule (unchanged from the source): the series has exactly ONE missing observation among its published rows, and both neighbours are positive.
interpolate_index <- function(cpi) {
  cpi$value_interp <- cpi$value; cpi$interpolated <- FALSE
  idx <- which(cpi$period != "M13" & !is.na(cpi$date))
  sub <- cpi[idx, c("series_id", "date", "value")]; sub$.i <- idx
  filled <- fill_single_na_geomean(sub)
  cpi$value_interp[filled$.i] <- filled$value; cpi$interpolated[filled$.i] <- filled$filled
  cpi
}
interpolation_summary <- function(cpi) {
  f <- cpi[cpi$interpolated %in% TRUE & cpi$area_code == "0000", ]
  list(rule = "geometric mean of the neighbouring months, only where a series has exactly one missing published observation and both neighbours are positive (source: 0_run_analysis.R::fill_single_na_geomean)",
       values_filled = sum(cpi$interpolated %in% TRUE), series_filled = length(unique(cpi$series_id[cpi$interpolated %in% TRUE])),
       us_city_average_values_filled = nrow(f), months = as.list(sort(unique(format(cpi$date[cpi$interpolated %in% TRUE], "%Y-%m")))))
}
