# jobs-unrate-change-by-group. Migrated from legacy 12_where_unrate_increased.R (sha256 e62fb45d...).
# Change in each group's unemployment rate: latest observation minus the baseline month (December 2024), in
# percentage points. SA series. The lookup table and sort rule are copied verbatim from the legacy script:
# Age and Education sort by rank; Gender, Race/Ethnicity and Overall sort by the change itself.

unrate_lookup <- tibble::tribble(
  ~series_id    , ~meta             , ~name                     , ~rank ,
  "LNS14000000" , "Overall"         , "Total"                   , NA    ,
  "LNS14000001" , "Gender"          , "Men"                     , NA    ,
  "LNS14000002" , "Gender"          , "Women"                   , NA    ,
  "LNS14000003" , "Race/Ethnicity"  , "White"                   , NA    ,
  "LNS14000006" , "Race/Ethnicity"  , "Black"                   , NA    ,
  "LNS14000009" , "Race/Ethnicity"  , "Hispanic or Latino"      , NA    ,
  "LNS14032183" , "Race/Ethnicity"  , "Asian"                   , NA    ,
  "LNS14000012" , "Age"             , "16–19"              ,     1 ,
  "LNS14000036" , "Age"             , "20–24"              ,     2 ,
  "LNS14000089" , "Age"             , "25–34"              ,     3 ,
  "LNS14000091" , "Age"             , "35–44"              ,     4 ,
  "LNS14000093" , "Age"             , "45–54"              ,     5 ,
  "LNS14024230" , "Age"             , "55+"                     ,     6 ,
  "LNS14027659" , "Education (25+)" , "< High school"           ,     1 ,
  "LNS14027660" , "Education (25+)" , "High school, no college" ,     2 ,
  "LNS14027689" , "Education (25+)" , "Some college / AA"       ,     3 ,
  "LNS14027662" , "Education (25+)" , "BA+"                     ,     4
)

reorder_within <- function(x, by, within, fun = mean, sep = "___", ...) {
  new_x <- paste(x, within, sep = sep)
  stats::reorder(new_x, by, FUN = fun)
}

# long: series_id, date, value (numeric; NA where BLS reports no data). Rows are the API rows, so the latest date
# is the last row the API returned for that series (legacy: max(date) over the series' rows, NA values included).
unrate_change_calc <- function(long, baseline = as.Date("2024-12-01")) {
  long |>
    dplyr::select(series_id, date, value) |>
    dplyr::left_join(unrate_lookup, by = "series_id") |>
    dplyr::filter(!is.na(meta)) |>
    dplyr::group_by(series_id, meta, name, rank) |>
    dplyr::summarize(
      latest_date = max(date, na.rm = TRUE),
      latest = value[date == latest_date][1],
      dec2024 = value[date == baseline][1],
      change_pp = latest - dec2024,
      .groups = "drop"
    ) |>
    dplyr::mutate(
      sorting_var = dplyr::case_when(meta %in% c("Age", "Education (25+)") ~ -rank, TRUE ~ change_pp),
      name_reord = reorder_within(name, sorting_var, meta)
    )
}

# DISPLAY labels (ASCII hyphen). The legacy names use an en dash; jsonlite writes non-ASCII text as "<U+2013>" when
# Rscript runs in the C locale, so emitted labels stay ASCII. The calculation itself keeps the legacy names.
ASCII_AGE_LABELS <- c(LNS14000012 = "16-19", LNS14000036 = "20-24", LNS14000089 = "25-34",
                      LNS14000091 = "35-44", LNS14000093 = "45-54")

build_chart <- function(long, chart, cfg, run) {
  ids <- vapply(chart$series, \(s) s$id, character(1))
  baseline <- as.Date(chart$params$baseline)
  ch <- unrate_change_calc(long[long$series_id %in% ids, ], baseline)
  # coord_flip draws the FIRST factor level at the bottom, so top-to-bottom = reversed levels.
  top_to_bottom <- rev(levels(ch$name_reord))
  ch$order <- match(as.character(ch$name_reord), top_to_bottom)
  ch$display <- dplyr::coalesce(unname(ASCII_AGE_LABELS[ch$series_id]), ch$name)
  groups <- sort(unique(ch$meta))                       # facet_wrap order: alphabetical by group
  latest_all <- max(ch$latest_date)
  mname <- format(latest_all, "%B %Y"); bname <- format(baseline, "%B %Y")
  rows <- lapply(seq_len(nrow(ch)), function(i) list(
    group = ch$meta[i], name = ch$display[i], order = ch$order[i],
    value = if (is.na(ch$change_pp[i])) NULL else round(ch$change_pp[i], 4),
    latest = if (is.na(ch$latest[i])) NULL else ch$latest[i],
    baseline = if (is.na(ch$dec2024[i])) NULL else ch$dec2024[i],
    latest_date = format(ch$latest_date[i]),
    tip = if (is.na(ch$change_pp[i])) paste0(ch$display[i], "\nNo data") else
      sprintf("%s\nChange: %+.1f pp\n%s: %.1f%%\n%s: %.1f%%", ch$display[i], ch$change_pp[i],
              format(ch$latest_date[i], "%B %Y"), ch$latest[i], bname, ch$dec2024[i])))
  spec <- list(
    schema = 1L, id = chart$id, type = "category_bar",
    title = paste("Unemployment rate change since", bname),
    subtitle = paste0(mname, " unemployment rate minus ", bname, " (percentage points). Seasonally adjusted."),
    caption = paste0("BLS, CPS, seasonally adjusted. Groups are ordered as in the original chart: age and education by group, others by size of change. ", cfg$display$byline, "."),
    groups = lapply(groups, \(g) list(id = g, label = g)),
    series = list(), color = "#28587B",
    y = list(suffix = " pp", decimals = 1, signed = TRUE),
    data = rows)
  csv <- data.frame(group = ch$meta, name = ch$display, series_id = ch$series_id, latest_date = ch$latest_date,
                    latest_rate_pct = ch$latest, baseline_rate_pct = ch$dec2024, change_pp = ch$change_pp, order_top_to_bottom = ch$order)
  tot <- ch[ch$name == "Total", ]
  list(spec = spec, csv = csv[order(csv$group, csv$order_top_to_bottom), ],
       summary = list(latest_observation = format(latest_all, "%Y-%m"), baseline = format(baseline, "%Y-%m"),
                      total_rate_pct = tot$latest, total_change_pp = round(tot$change_pp, 1),
                      n_groups = nrow(ch), max_change_pp = round(max(ch$change_pp, na.rm = TRUE), 1)))
}
