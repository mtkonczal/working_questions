# The input bundle is frozen before this offline build starts.
build_macro_charts <- function(bundle, cutoff) {
  tmp <- tempfile()
  dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))
  unzip(bundle, exdir = tmp)
  read_fred <- function(member) {
    read_csv(unz(file.path(tmp, "fred.zip"), member), show_col_types = FALSE) |>
      rename(date = observation_date) |> filter(date <= cutoff)
  }
  market <- inner_join(read_fred("daily.csv"), read_fred("daily,_close.csv"), by = "date") |>
    drop_na() |> arrange(date)
  # The last common trading day in each completed Friday-ending week.
  weeks <- market |> mutate(friday = as.Date(lubridate::floor_date(date, "week", week_start=6)) + 6) |>
    filter(friday < cutoff) |> group_by(friday) |> slice_tail(n=1) |> ungroup()
  changes <- weeks |> transmute(date, gap = as.numeric(friday-lag(friday)),
    yield = 100*(DGS10-lag(DGS10)), credit = 100*(BAMLC0A0CM-lag(BAMLC0A0CM)),
    equity = 100*(SP500/lag(SP500)-1), dollar = 100*(DTWEXBGS/lag(DTWEXBGS)-1)) |>
    filter(gap == 7, date >= as.Date("2022-01-01")) |> select(-gap)
  titles <- c("10-year yield (bp)", "Corporate OAS (bp)", "S&P 500 (%)", "Broad dollar (%)")
  series <- map2(names(changes)[-1], titles, ~ list(key=.x,label=.y,color="#1F5A7A"))
  facets <- map(series, ~ list(label=.x$label,series=list(.x)))
  emit("conditions","line","Weekly yield and credit-spread changes in basis points. Equity and dollar returns in percent.",
       list(data=changes,series=series,facets=facets,facet_columns=2L,legend=list(),y=list(decimals=1)),
       changes,"Federal Reserve Board, ICE and S&P via FRED. Last common close each week. Mike Konczal.")

  contracts <- c("X26","Z26","G27","H27","K27")
  read_contract <- function(code) {
    raw <- jsonlite::fromJSON(file.path(tmp,paste0("ZQ",code,".CBT.json")),simplifyVector=FALSE)$chart$result[[1]]
    stopifnot(raw$meta$symbol == paste0("ZQ",code,".CBT"))
    date <- as.Date(as.POSIXct(unlist(raw$timestamp),origin="1970-01-01",tz="UTC"),tz="America/New_York")
    close <- map_dbl(raw$indicators$quote[[1]]$close, ~ if(is.null(.x)) NA_real_ else .x)
    tibble(date, !!code := 100-close) |> filter(date < cutoff) |> distinct(date,.keep_all=TRUE)
  }
  strip <- reduce(map(contracts,read_contract),inner_join,by="date") |>
    drop_na() |> filter(date > as.Date("2026-10-28"), date < as.Date("2026-12-09")) |> arrange(date)
  path <- strip |> transmute(date, dec=(31*Z26-9*X26)/22, jan=G27, mar=(31*H27-17*G27)/14, apr=K27)
  stopifnot(nrow(path)>1, all(is.finite(as.matrix(path[-1]))))
  meetings <- tibble(key=names(path)[-1],label=c("Dec 9","Jan 27","Mar 17","Apr 28"))
  emit("fed-path","yield_curve","Futures-implied effective federal funds rate after each scheduled meeting, percent.",
       list(data=path,maturities=meetings,level_label="Rate (%)",axis_key="meeting"),path,"CBOT fed funds futures via Yahoo Finance, daily closes. Mike Konczal.")

  # Match trailing four quarters of debt costs with four-quarter nominal growth.
  debt <- jsonlite::fromJSON(file.path(tmp,"treasury.json"))
  stopifnot(nrow(debt$data)==debt$meta$total.count)
  cost <- as_tibble(debt$data) |> transmute(date=as.Date(record_date),cost=as.numeric(avg_interest_rate_amt)) |>
    filter(date<=cutoff) |> arrange(date)
  stopifnot(!anyDuplicated(cost$date))
  gdp <- read_fred("quarterly.csv") |> arrange(date) |>
    mutate(end=as.Date(lubridate::ceiling_date(date,"quarter")-1), growth=100*(GDP/lag(GDP,4)-1))
  fiscal <- gdp |> rowwise() |> mutate(rate={
    months <- cost$cost[cost$date > end %m-% years(1) & cost$date <= end]
    if(length(months)==12) mean(months) else NA_real_
  }) |> ungroup() |> filter(date>=as.Date("2022-01-01")) |> drop_na(rate,growth) |>
    transmute(date=end, rate, growth)
  line("rg",fiscal,c("Treasury interest rate","Nominal GDP growth"),
       "Trailing-year average marketable debt rate and four-quarter nominal GDP growth, percent.","%",
       "U.S. Treasury Fiscal Data and BEA via FRED. Mike Konczal.")
}
