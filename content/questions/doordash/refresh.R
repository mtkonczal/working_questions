library(tidyverse)

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L, grepl("^[0-9]{4}$", args))
target <- as.integer(args)
baseline <- read_csv("data/cex-2024.csv", show_col_types = FALSE)
stopifnot(target > max(baseline$year))

# Keep both published income series in the historical snapshot. For new years
# use the current, longer-running INCBEFTX series once per consumer-unit group.
series <- baseline %>%
  filter(year == max(year), !str_starts(series_id, "CXUINCBFTAX")) %>%
  select(-year, -value, -total_expend, -percent_expenditure)
stopifnot(!anyDuplicated(series$series_id))

fetch_batch <- function(ids) {
  endpoint <- "https://api.bls.gov/publicAPI/v2/timeseries/data/"
  query <- list(seriesid = ids, startyear = as.character(max(baseline$year) + 1L),
                endyear = as.character(target))
  key <- Sys.getenv("BLS_KEY")
  if (nzchar(key)) query$registrationkey <- key
  response <- httr::RETRY("POST", endpoint, body = query, encode = "json",
                          times = 3, httr::timeout(30))
  httr::stop_for_status(response)
  payload <- httr::content(response, as = "parsed", type = "application/json")
  if (!identical(payload$status, "REQUEST_SUCCEEDED")) {
    stop("BLS request failed: ", paste(payload$message, collapse = " "))
  }
  returned <- payload$Results$series
  stopifnot(setequal(map_chr(returned, "seriesID"), ids))
  map_dfr(returned, annual_rows)
}

annual_rows <- function(series_result) {
  id <- series_result$seriesID
  rows <- bind_rows(map(series_result$data, ~ tibble(
    year = as.integer(.x$year), period = .x$period, value = as.numeric(.x$value)
  ))) %>%
    filter(period == "A01", year %in% seq.int(max(baseline$year) + 1L, target)) %>%
    select(-period)
  if (!identical(sort(rows$year), seq.int(max(baseline$year) + 1L, target)) ||
      any(!is.finite(rows$value) | rows$value <= 0)) {
    stop("Missing or invalid annual CEX mean for ", id)
  }
  mutate(rows, series_id = id)
}

batches <- split(series$series_id, ceiling(seq_len(nrow(series)) / 25))
latest <- map_dfr(batches, fetch_batch) %>% inner_join(series, by = "series_id")
keys <- c("year", "demographics_code", "characteristics_code")
totals <- latest %>%
  filter(item_text == "Average annual expenditures") %>%
  select(all_of(keys), total_expend = value)
latest <- latest %>%
  left_join(totals, by = keys, relationship = "many-to-one") %>%
  mutate(percent_expenditure = if_else(item_text == "Income before taxes",
                                       NA_real_, value / total_expend))
stopifnot(all(is.finite(latest$total_expend)))
food_check <- latest %>%
  filter(item_text %in% c("Food", "Food at home", "Food away from home")) %>%
  pivot_wider(id_cols = all_of(keys), names_from = item_text, values_from = value)
stopifnot(all(abs(food_check$Food - food_check$`Food at home` -
                    food_check$`Food away from home`) <= 1))

stamp <- format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")
out <- sprintf("data/cex-%d-%s.csv", target, stamp)
write_csv(latest, out)
message("Wrote ", out, " with ", nrow(latest), " new annual means")
