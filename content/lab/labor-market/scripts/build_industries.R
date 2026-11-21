# Run from the repository root. Keep the release snapshot with its retrieval date.
library(tidyverse)
lab <- "content/lab/labor-market"
flows <- jsonlite::read_json(file.path(lab, "data/flows.json"))
month <- as.Date(paste0(flows$meta$reference_month, "-01"))
spec <- yaml::read_yaml("collections/jobs/charts/jobs-jobs-table.yml")
series <- bind_rows(spec$series) |>
  select(id, industry, data_type) |>
  add_row(id = "CES9000000001", industry = "Government", data_type = "01")
body <- list(seriesid = series$id, startyear = as.character(year(month) - 1),
             endyear = as.character(year(month)), registrationkey = Sys.getenv("BLS_KEY"))
response <- httr2::request("https://api.bls.gov/publicAPI/v2/timeseries/data/") |>
  httr2::req_body_json(body) |> httr2::req_perform() |> httr2::resp_body_json()
stopifnot(response$status == "REQUEST_SUCCEEDED")
levels <- map_dfr(response$Results$series, function(s) {
  bind_rows(s$data) |> filter(period != "M13") |>
    transmute(id = s$seriesID, date = make_date(as.integer(year), as.integer(sub("M", "", period))),
              value = as.numeric(value))
})
get_level <- function(id, lag) {
  value <- levels$value[levels$id == id & levels$date == month %m-% months(lag)]
  if (length(value) != 1 || !is.finite(value)) stop("Missing observation for ", id, " at lag ", lag)
  value
}
total <- get_level("CES0000000001", 0)
stopifnot(total == tail(unlist(flows$series$PAYROLLS), 1))
rows <- series |> filter(data_type == "01") |>
  arrange(match(substr(id, 4, 11), c("00000000","05000000","06000000","10000000","20000000",
    "30000000","08000000","40000000","50000000","55000000","60000000","65000000","70000000",
    "80000000","90000000","90910000","90920000","90930000"))) |>
  rowwise() |>
  mutate(code = substr(id, 4, 5), level = get_level(id, 0),
         change = level - get_level(id, 1), avg3 = (level - get_level(id, 3)) / 3,
         change12 = level - get_level(id, 12), share = 100 * level / total,
         wage_id = sub("01$", "03", id),
         wage = if (wage_id %in% series$id) 100 * (get_level(wage_id, 0) / get_level(wage_id, 12) - 1) else NA_real_) |>
  ungroup() |> select(-data_type, -wage_id)
out <- list(month = format(month, "%Y-%m"), retrieved = format(Sys.time(), tz = "UTC", usetz = TRUE), rows = rows)
jsonlite::write_json(out, file.path(lab, "data/industries.json"), auto_unbox = TRUE, pretty = TRUE, digits = 8, na = "null")
