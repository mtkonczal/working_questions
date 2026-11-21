# Run from the repository root. Supply a dated raw directory and an output directory.
# The raw directory must contain SeriesRegister.txt, TablesRegister.txt and nipadataQ.txt.
suppressPackageStartupMessages(library(dplyr))
args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 2)
raw <- args[1]
out <- args[2]
q <- tidyusmacro::getNIPAFiles(location = raw, type = "Q")
stopifnot(all(is.finite(q$Value)), all(grepl("^[0-9]{4}Q[1-4]$", q$Period)))
# A code shared with a monthly or annual table can still have quarterly observations.
# Preserve those mappings so users can see exactly what the package returns.
coverage <- q |>
  distinct(SeriesCode, Period, Value) |>
  summarise(first_quarter = min(Period), last_quarter = max(Period),
            last_value = Value[which(Period == last_quarter)[1]],
            quarters = n_distinct(Period), observations = n(), .by = SeriesCode)
stopifnot(all(coverage$quarters == coverage$observations))
reg <- readr::read_csv(file.path(raw, "SeriesRegister.txt"), show_col_types = FALSE) |>
  rename(SeriesCode = `%SeriesCode`) |>
  tidyr::separate_longer_delim(`TableId:LineNo`, delim = "|") |>
  tidyr::separate_wider_delim(`TableId:LineNo`, delim = ":", names = c("TableId", "LineNo")) |>
  mutate(LineNo = as.integer(LineNo))
tables <- readr::read_csv(file.path(raw, "TablesRegister.txt"), show_col_types = FALSE)
latest <- max(q$Period)
lab <- jsonlite::read_json("content/lab/gdp-gdi/data/accounts.json")
lab_codes <- vapply(lab, function(x) x$code, "")
catalog <- reg |>
  left_join(tables, by = "TableId") |>
  left_join(select(coverage, -observations), by = "SeriesCode") |>
  mutate(in_lab = SeriesCode %in% lab_codes) |>
  arrange(TableId, LineNo, SeriesCode)
stopifnot(all(coverage$SeriesCode %in% catalog$SeriesCode))
stopifnot(setequal(tables$TableId, catalog$TableId))
summary <- catalog |>
  summarise(registered = n(), with_quarterly_series = sum(!is.na(last_quarter)),
            through_latest = sum(last_quarter == latest, na.rm = TRUE),
            .by = c(TableId, TableTitle))
dir.create(out, showWarnings = FALSE, recursive = TRUE)
readr::write_csv(catalog, file.path(out, "series.csv"), na = "")
readr::write_csv(summary, file.path(out, "tables.csv"))
files <- file.path(raw, c("nipadataQ.txt", "SeriesRegister.txt", "TablesRegister.txt"))
readr::write_csv(tibble(file = basename(files), bytes = file.size(files),
                        downloaded_utc = format(file.mtime(files), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                        sha256 = vapply(files, digest::digest, "", algo = "sha256",
                                        file = TRUE, serialize = FALSE),
                        url = paste0("https://apps.bea.gov/national/Release/TXT/", file),
                        tidyusmacro = as.character(packageVersion("tidyusmacro"))),
                 file.path(out, "sources.csv"))
print(count(coverage, last_quarter), n = Inf)
