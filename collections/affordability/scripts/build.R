# Offline build. Pass the directory printed by refresh_michigan.R.
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")
args <- commandArgs(TRUE)
if (length(args) != 1) stop("Supply one dated Michigan vintage directory.")
input <- args[1]
read_input <- function(name) read_csv(file.path(input, name), show_col_types = FALSE)
sources <- read_input("sources.csv")
stopifnot(all(map_chr(file.path(input, sources$file), sha256_file) == sources$sha256))
indices <- read_input("indices.csv")
groups <- read_input("subgroup_indices.csv")
reasons <- read_input("finance_reasons.csv")
root <- "collections/affordability"
registry <- load_registry(getwd(), "affordability")
id <- new_id("build")
run_id <- new_id("run")
out <- file.path(root, "work/builds", id)
run <- file.path(root, "data/runs", run_id)
create_immutable_dir(out)
create_immutable_dir(run)
results <- list()
emit <- function(key, type, subtitle, caption, rows, latest, fields) {
  chart <- paste0("sentiment-", key)
  dir <- file.path(out, "charts", chart)
  dir.create(dir, recursive = TRUE)
  write_csv(rows, file.path(dir, "data.csv"))
  spec <- c(list(schema = 1L, id = chart, title = registry[[chart]]$title_neutral,
                 type = type, subtitle = subtitle, caption = caption), fields)
  write_json_pretty(spec, file.path(dir, "spec.json"))
  latest <- as.character(latest)
  write_json_pretty(list(id = chart, latest_observation = latest), file.path(dir, "metadata.json"))
  results[[chart]] <<- list(status = "built", summary = list(latest_observation = latest))
}
colors <- c("#243a50", "#24718c", "#a84b35", "#447449")
series <- function(keys, labels) map(seq_along(keys), function(i)
  list(key = keys[i], label = labels[i], color = colors[i]))
index_units <- list(suffix = "", decimals = 1L)
caption <- "University of Michigan Surveys of Consumers. Official monthly readings. Mike Konczal."
headline <- filter(indices, date >= as.Date("1978-01-01"))
windows <- list(list(id = "recent", label = "Since 2017", start = "2017-01-01"),
                list(id = "all", label = "Since 1978", start = "1978-01-01"))
emit("headline", "line", "Monthly sentiment index, 1966 Q1 = 100.", caption,
     headline, max(headline$date), list(data = headline, y = index_units, windows = windows,
     default_window = "recent", series = series(c("ICS_ALL","ICC","ICE"),
     c("Sentiment","Current conditions","Expectations"))))
# Monthly party identification starts in February 2017. Compare on common dates.
wide <- groups |> filter(date >= as.Date("2017-02-01")) |>
  select(date, group, ICS_ALL) |> pivot_wider(names_from = group, values_from = ICS_ALL) |>
  inner_join(select(indices, date, national = ICS_ALL), by = "date") |> arrange(date)
stopifnot(!anyNA(wide), !anyDuplicated(wide$date))
party <- series(c("national","DEM","REP","IND"), c("U.S.","Democrats","Republicans","Independents"))
age <- series(c("national","18-34","35-54","55+"), c("U.S.","18–34","35–54","55+"))
emit("groups", "line", "Monthly sentiment index by respondent group, 1966 Q1 = 100.", caption,
     wide, max(wide$date), list(data = wide, y = index_units, series = party,
       views = list(list(label = "By party", series = party), list(label = "By age", series = age))))
# Experimental web value from Michigan's July 10, 2026 report, page 1.
# The remaining two readings are directly observed in the headline CSV.
at <- function(month) indices$ICS_ALL[match(as.Date(month), indices$date)]
mode <- tibble(comparison = c("Official series", "Web interviews in both months"),
               june = c(at("2022-06-01"), 46.3), may = at("2026-05-01")) |>
  mutate(change = round(may - june, 1))
stopifnot(!anyNA(mode))
emit("mode", "table", "Consumer sentiment at two lows, index points.",
     "University of Michigan, July 2026 special report. Mike Konczal.", mode, "2026-05-01",
     list(row_key = "comparison", row_header = "Comparison", rows = mode,
          columns = map2(c("june","may","change"), c("June 2022","May 2026","Change"),
                         ~list(key = .x, label = .y, decimals = 1L))))
emit("reasons", "line", "Respondents citing each reason for worse household finances, percent.",
     "University of Michigan, Table 7. Respondents can give multiple reasons. Mike Konczal.",
     reasons, max(reasons$date), list(data = reasons, y = list(suffix = "%", decimals = 0L),
       series = series(c("higher_prices_pct","lower_income_pct"), c("Higher prices","Lower income"))))
stamp <- unique(sources$retrieved_utc)
stopifnot(length(stamp) == 1L, setequal(names(results), names(registry)))
retrieved <- format(as.POSIXct(stamp, format="%Y%m%dT%H%M%SZ", tz="UTC"), "%Y-%m-%dT%H:%M:%SZ", tz="UTC")
period <- format(max(headline$date), "%Y-%m")
inputs <- c(sources$file, "sources.csv","indices.csv","subgroup_indices.csv","finance_reasons.csv")
stopifnot(all(file.copy(file.path(input, inputs), run)))
write_json_pretty(list(status="complete", reference_month=period, retrieved_utc=retrieved,
  inputs_sha256=as.list(setNames(map_chr(file.path(run, inputs), sha256_file), inputs))),
  file.path(run,"manifest.json"))
write_json_pretty(list(build_id=id, run_id=run_id, reference_month=period,
  built_at=format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz="UTC"), retrieved_utc=retrieved,
  run_status="complete", results=results),file.path(out,"manifest.json"))
files <- list.files(out,recursive=TRUE)
writeLines(paste(map_chr(file.path(out,files),sha256_file),files), file.path(out,"SHA256SUMS"))
message(id)
