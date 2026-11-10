# jobs-native-unemployment-by-month. Legacy 08_immigration_unrate.R (sha256 06c9552a...).
# CPS LEVELS, NOT seasonally adjusted (thousands). Rate = unemployed / labor force (exact ratio, not the
# published one-decimal rate). One line per calendar year (2023..latest year) over the calendar months, so the
# comparison is the same month across years: the lack of seasonal adjustment is intentional and shown.
# Display departure (flagged in jobs/decisions/g3.md): legacy ggplot connects Sep->Nov 2025 across the missing
# October 2025 CPS month; here the line breaks at the gap. Values are unchanged.

native_calc <- function(wide, first_display_year = 2023L) {
  manual_rates <- wide |>
    dplyr::transmute(date, lf_nat = LNU01073413, unemp_nat = LNU03073413, lf_for = LNU01073395, unemp_for = LNU03073395) |>
    dplyr::arrange(date) |>
    dplyr::mutate(native_unrate_manual = unemp_nat / lf_nat, foreign_unrate_manual = unemp_for / lf_for)
  latest_year <- max(lubridate::year(manual_rates$date), na.rm = TRUE)
  display_years <- seq(first_display_year, latest_year)
  dfC <- manual_rates |>
    dplyr::mutate(yr = lubridate::year(date), m_num = lubridate::month(date)) |>
    dplyr::filter(yr %in% display_years) |>
    dplyr::group_by(yr, m_num) |>
    dplyr::summarise(native_unrate_manual = mean(native_unrate_manual, na.rm = TRUE), .groups = "drop")
  label_pt <- dfC |> dplyr::filter(yr == latest_year) |> dplyr::arrange(m_num) |> dplyr::slice_tail(n = 1)
  list(manual_rates = manual_rates, dfC = dfC |> dplyr::filter(!is.na(native_unrate_manual)), label_pt = label_pt,
       latest_year = latest_year, display_years = display_years)
}

build_chart <- function(long, chart, cfg, run) {
  ids <- vapply(chart$series, \(s) s$id, character(1))
  res <- native_calc(to_wide_calendar(long, ids))
  yrs <- res$display_years
  # Legacy palette: colorRampPalette(c("#70ad8f", "#ff8361", "#2c3254"))(n years)
  cols <- grDevices::colorRampPalette(c("#70ad8f", "#ff8361", "#2c3254"))(length(yrs))
  keys <- paste0("y", yrs)
  d <- res$dfC
  rows <- lapply(1:12, function(m) { r <- list(month = m)
    for (i in seq_along(yrs)) { v <- d$native_unrate_manual[d$yr == yrs[i] & d$m_num == m]
      r[[keys[i]]] <- if (length(v) == 1 && !is.na(v)) round(v * 100, 4) else NULL }
    r })
  lp <- res$label_pt
  spec <- list(schema = 1L, id = chart$id, type = "month_lines", title = chart$title_neutral,
    subtitle = sprintf("Seasonally unadjusted; calculated from CPS levels (unemployed / labor force) for extra digits. %s %d: %.2f%%.",
                       month.name[lp$m_num], lp$yr, lp$native_unrate_manual * 100),
    caption = paste0("BLS, CPS, native-born civilian labor force, NOT seasonally adjusted. Inspired by Ben Zipperer, EPI. ", cfg$display$byline, ". No observation for October 2025 (no household survey)."),
    series = lapply(seq_along(yrs), \(i) list(key = keys[i], label = as.character(yrs[i]), color = cols[i])),
    y = list(suffix = "%", decimals = 1, tip_decimals = 2), no_windows = TRUE,
    label_keys = list(paste0("y", res$latest_year)), data = rows)
  csv <- d |> dplyr::transmute(year = yr, month = m_num, native_unrate_pct = native_unrate_manual * 100)
  list(spec = spec, csv = as.data.frame(csv),
       summary = list(latest_observation = sprintf("%d-%02d", lp$yr, lp$m_num), native_unrate_pct = round(lp$native_unrate_manual * 100, 2)))
}
