# GDP/PCE fact sheet for the October 29, 2026 TikTok script.
# Run: Rscript 8_gdp_release.r
# Replay: Rscript 8_gdp_release.r data/gdp_pce_RELEASE_TIMESTAMP
# Public BEA flat files need no API key. Never overwrite a prior vintage.
suppressPackageStartupMessages({
  library(tidyverse)
  library(tidyusmacro)
})
options(timeout = 300)
quarter <- "2026Q3"
month <- "2026M09"
base_url <- "https://apps.bea.gov/national/Release/TXT/"
args <- commandArgs(trailingOnly = TRUE)
if (length(args) > 1) stop("Supply at most one archived vintage directory.")
replay <- length(args) == 1
if (replay) {
  vintage <- args[[1]]
} else {
  stamp <- format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")
  vintage <- file.path("data", paste0("gdp_pce_", stamp))
  if (dir.exists(vintage)) stop("Vintage already exists: ", vintage)
  dir.create(vintage, recursive = TRUE)
  files <- c("SeriesRegister.txt", "TablesRegister.txt", "nipadataQ.txt", "nipadataM.txt")
  for (file in files) {
    message("Downloading ", file)
    download.file(paste0(base_url, file), file.path(vintage, file), mode = "wb")
  }
  write_csv(tibble(file = files, url = paste0(base_url, files),
                   retrieved_utc = stamp,
                   md5 = unname(tools::md5sum(file.path(vintage, files)))),
            file.path(vintage, "manifest.csv"))
  writeLines(c(paste("Target release: 2026-10-29;", quarter, month),
               capture.output(sessionInfo())), file.path(vintage, "sessionInfo.txt"))
}
q <- getNIPAFiles(location = vintage, type = "Q")
m <- getNIPAFiles(location = vintage, type = "M")
# Live files are revised in place. Refuse to silently use a later release.
if (max(q$Period) != quarter || max(m$Period) != month) {
  stop("Wrong release vintage: latest quarters/months are ",
       max(q$Period), "/", max(m$Period), "; use an archived October 29 vintage.")
}
q_keep <- c("T10101", "T10102", "T10106", "T10401", "T10502",
            "T50405", "T50406")
m_keep <- c("T20600", "T20304", "T20305", "T20306")
q <- filter(q, TableId %in% q_keep)
m <- filter(m, TableId %in% m_keep)
for (df in list(q, m)) {
  if (anyDuplicated(df[c("TableId", "LineNo", "Period")])) stop("Duplicate table cells.")
}
cell <- function(df, table, line, period) {
  x <- filter(df, TableId == table, LineNo == line, Period == period)$Value
  if (length(x) != 1 || !is.finite(x)) stop("Missing/invalid cell: ", table, ":", line, " ", period)
  x
}
pct <- function(new, old) 100 * (new / old - 1)
gdp_yoy <- pct(cell(q, "T10106", 1, quarter), cell(q, "T10106", 1, "2025Q3"))
gdp_saar <- 100 * ((cell(q, "T10106", 1, quarter) /
                     cell(q, "T10106", 1, "2026Q2"))^4 - 1)
# Explicit comparison: post-pandemic peak within 2020Q1 through the target quarter.
housing <- filter(q, TableId == "T10106", LineNo == 13, Period >= "2020Q1", Period <= quarter)
housing_peak <- housing %>% arrange(desc(Value), Period) %>% slice(1)
housing_change <- pct(cell(q, "T10106", 13, quarter), housing_peak$Value)
inflation <- m %>% filter(TableId == "T20304", LineNo %in% c(1, 25)) %>%
  group_by(LineNo) %>% arrange(date, .by_group = TRUE) %>%
  mutate(yoy_pct = 100 * (Value / lag(Value, 12) - 1)) %>% ungroup()
headline <- filter(inflation, LineNo == 1, Period == month)$yoy_pct
core <- filter(inflation, LineNo == 25, Period == month)$yoy_pct
avg_2010s <- inflation %>% filter(LineNo == 1, date >= as.Date("2010-01-01"),
                                 date < as.Date("2020-01-01")) %>%
  summarise(value = mean(yoy_pct)) %>% pull(value)
headline_sep24 <- filter(inflation, LineNo == 1, Period == "2024M09")$yoy_pct
nominal_pce <- pct(cell(m, "T20305", 1, month), cell(m, "T20305", 1, "2026M08"))
real_pce <- pct(cell(m, "T20306", 1, month), cell(m, "T20306", 1, "2026M08"))
real_dpi <- pct(cell(m, "T20600", 37, month), cell(m, "T20600", 37, "2026M08"))
metrics <- tribble(
  ~metric, ~value, ~units, ~source,
  "Real GDP quarterly growth", cell(q,"T10101",1,quarter), "percent SAAR", "T10101:1",
  "Real GDP year-over-year", gdp_yoy, "percent", "T10106:1; 2026Q3 / 2025Q3",
  "Real PCE quarterly growth", cell(q,"T10101",2,quarter), "percent SAAR", "T10101:2",
  "PCE contribution", cell(q,"T10102",2,quarter), "pp of GDP SAAR growth", "T10102:2",
  "Computers contribution", cell(q,"T10502",32,quarter), "pp of GDP SAAR growth", "T10502:32",
  "Software contribution", cell(q,"T10502",38,quarter), "pp of GDP SAAR growth", "T10502:38",
  "R&D contribution", cell(q,"T10502",39,quarter), "pp of GDP SAAR growth", "T10502:39",
  "Private final demand growth", cell(q,"T10401",8,quarter), "percent SAAR", "T10401:8",
  "Residential investment growth", cell(q,"T10101",13,quarter), "percent SAAR", "T10101:13",
  "Residential investment since peak", housing_change, "percent", paste0("T10106:13; baseline ", housing_peak$Period),
  "Headline PCE inflation", headline, "percent year-over-year", "T20304:1",
  "Core PCE inflation", core, "percent year-over-year", "T20304:25",
  "September 2024 headline PCE inflation", headline_sep24, "percent year-over-year", "T20304:1",
  "2010-2019 mean monthly year-over-year PCE inflation", avg_2010s, "percent", "T20304:1",
  "September real DPI change", real_dpi, "percent month-over-month", "T20600:37",
  "September nominal PCE change", nominal_pce, "percent month-over-month", "T20305:1",
  "September real PCE change", real_pce, "percent month-over-month", "T20306:1",
  "September saving rate", cell(m,"T20600",35,month), "percent of DPI", "T20600:35",
  "August saving rate", cell(m,"T20600",35,"2026M08"), "percent of DPI", "T20600:35"
)
# Contributions must use BEA's additive contribution series, not chained-dollar sums.
parts <- filter(q, TableId == "T10102", Period == quarter,
                LineNo %in% c(2, 7, 15, 22))
contribution_sum <- sum(parts$Value)
stopifnot(abs(gdp_saar - cell(q,"T10101",1,quarter)) < 0.06,
          abs(contribution_sum - cell(q,"T10101",1,quarter)) < 0.06,
          abs(real_dpi - cell(m,"T20600",43,month)) < 0.06,
          all(is.finite(metrics$value)))
message("GDP from levels: ", round(gdp_saar, 4),
        "; contribution sum: ", contribution_sum,
        "; housing baseline: ", housing_peak$Period)
print(metrics, n = Inf, width = Inf)
if (!replay) {
  write_csv(metrics, file.path(vintage, "script_metrics.csv"))
  write_csv(q, file.path(vintage, "quarterly_chart_data.csv"))
  write_csv(m, file.path(vintage, "monthly_chart_data.csv"))
  write_csv(inflation, file.path(vintage, "inflation_chart_data.csv"))
}
message("Verified vintage: ", normalizePath(vintage))
