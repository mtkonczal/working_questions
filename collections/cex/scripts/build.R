#!/usr/bin/env Rscript
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")

args <- commandArgs(trailingOnly = TRUE)
stopifnot(length(args) == 1L)
source_dir <- "content/questions/doordash/data"
vintage <- str_match(basename(args), "^cex-([0-9]{4})-([0-9]{8}T[0-9]{6}Z)\\.csv$")
stopifnot(!anyNA(vintage))
retrieved <- strptime(vintage[1, 3], "%Y%m%dT%H%M%SZ", tz = "UTC")
retrieved_utc <- format(retrieved, "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
baseline_path <- file.path(source_dir, "cex-2024.csv")
cpi_path <- file.path(source_dir, "r-cpi-u-rs.csv")
baseline <- read_csv(baseline_path, show_col_types = FALSE)
recent <- read_csv(args, show_col_types = FALSE)
latest <- max(recent$year)
stopifnot(latest == as.integer(vintage[1, 2]), min(recent$year) > max(baseline$year),
          all(table(recent$year) == 75L), !anyDuplicated(recent[c("year", "series_id")]))
cex <- bind_rows(baseline, recent)
cpi <- read_csv(cpi_path, show_col_types = FALSE) %>% rename(year = Year, index = Value)

registry <- load_registry(getwd(), "cex")
food <- c("Food at home", "Food away from home", "Total food")
colors <- setNames(c("#1F5A7A", "#A54848", "#454545"), food)
age_groups <- c("Under 25", "25–34", "35–44", "45–54", "55–64", "65 or older")
income_groups <- c("Overall", "Lowest 20%", "Second 20%", "Third 20%", "Fourth 20%", "Highest 20%")
groups <- bind_rows(
  tibble(demographics_code = "LB01", characteristics_code = sprintf("%02d", 1:6), label = income_groups),
  tibble(demographics_code = "LB04", characteristics_code = sprintf("%02d", 2:7), label = age_groups)
)
keys <- c("year", "demographics_code", "characteristics_code")
income <- cex %>% filter(item_text == "Income before taxes") %>% distinct(across(all_of(keys)), income = value)
spending <- cex %>%
  filter(item_text %in% c(food[1:2], "Food")) %>%
  mutate(category = recode(item_text, "Food" = "Total food"),
         budget = 100 * percent_expenditure) %>%
  left_join(income, by = keys, relationship = "many-to-one") %>%
  mutate(income_share = 100 * value / income)
by_group <- spending %>% inner_join(groups, by = keys[-1], relationship = "many-to-one")
comparison <- by_group %>%
  filter(year %in% c(2015:2019, latest)) %>%
  group_by(demographics_code, label, category) %>%
  summarise(before = mean(budget[year %in% 2015:2019]),
            current = budget[year == latest], .groups = "drop") %>%
  mutate(change = current - before)
stopifnot(nrow(comparison) == 36L, all(is.finite(comparison$change)))

run_id <- new_id("run")
build_id <- new_id("build")
run_dir <- file.path("collections/cex/data/runs", run_id)
build_dir <- file.path("collections/cex/work/builds", build_id)
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
reference_month <- paste0(latest, "-12") # The editor uses a month key. The source label shows the annual reference year.
input_paths <- c(baseline_path, args, cpi_path)
run <- list(status = "complete", reference_month = reference_month, retrieved_utc = retrieved_utc,
            inputs_sha256 = as.list(setNames(vapply(input_paths, sha256_file, ""), basename(input_paths))))
create_immutable_dir(build_dir)
pct <- list(decimals = 1, suffix = "%")
results <- list()

emit <- function(id, type, subtitle, fields, data, observation = latest) {
  id <- paste0("cex-", id)
  title <- registry[[id]]$title_neutral
  stopifnot(length(title) == 1L, nchar(subtitle) <= 120L)
  spec <- c(list(schema = 1L, id = id, type = type, title = title, subtitle = subtitle,
                 caption = "BLS Consumer Expenditure Surveys. Mike Konczal."), fields)
  dir <- file.path(build_dir, "charts", id)
  dir.create(dir, recursive = TRUE)
  write_json_pretty(spec, file.path(dir, "spec.json"))
  write_csv(data, file.path(dir, "data.csv"))
  write_json_pretty(list(id = id, reference_year = observation), file.path(dir, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = list(latest_observation = as.character(observation)))
}

line_chart <- function(id, code, labels, measure, start_year) {
  rows <- by_group %>% filter(demographics_code == code, year >= start_year) %>%
    transmute(year, label, category, value = .data[[measure]],
              key = paste0("g", match(label, labels), "_", match(category, food)))
  wide <- rows %>% select(year, key, value) %>% pivot_wider(names_from = key, values_from = value) %>%
    arrange(year) %>% mutate(date = paste0(year, "-01-01")) %>% select(-year)
  legend <- map(food, ~ list(label = .x, color = unname(colors[.x])))
  facets <- map(seq_along(labels), function(i) {
    series <- map(seq_along(food), ~ c(list(key = paste0("g", i, "_", .x)), legend[[.x]]))
    average <- comparison %>% filter(demographics_code == code, label == labels[i])
    refs <- if (measure == "budget") map(seq_len(nrow(average)), function(j) {
      list(start = "2015-01-01", end = "2019-01-01", value = average$before[j],
           color = unname(colors[average$category[j]]))
    })
    list(id = paste0("g", i), label = labels[i], series = series, ref_lines = refs)
  })
  windows <- list(list(id = "max", label = "Full history", start = NULL),
                  list(id = "pre-pandemic", label = "Since 2015", start = "2015-01-01"))
  subtitle <- if (measure == "budget") "Percent of total expenditures." else "Percent of before-tax income."
  emit(id, "line", subtitle,
       list(series = unname(unlist(map(facets, "series"), recursive = FALSE)), facets = facets,
            legend = legend, annual = TRUE, facet_columns = if (measure == "budget") 3L else 2L,
            panel_height = 220L, y = pct, windows = windows, default_window = "max", data = wide),
       rows %>% arrange(year) %>% mutate(date = paste0(year, "-01-01"), .before = 1) %>% select(-key))
}

comparison_table <- function(id, code, labels, header) {
  rows <- comparison %>% filter(demographics_code == code) %>%
    arrange(match(label, labels), match(category, food)) %>%
    transmute(group = label, category, before, current, change)
  emit(id, "table", "Pre-pandemic and latest budget shares, with the change in percentage points.",
       list(row_key = "category", row_header = header, groups = as.list(labels),
            columns = list(list(key = "before", label = "2015–2019", decimals = 2, suffix = "%"),
                           list(key = "current", label = as.character(latest), decimals = 2, suffix = "%"),
                           list(key = "change", label = "Change (pp)", decimals = 2, signed = TRUE)),
            rows = rows), rows)
}

tryCatch({
  line_chart("budget-age", "LB04", age_groups, "budget", 1990)
  line_chart("budget-income", "LB01", income_groups, "budget", 1990)
  line_chart("income-age", "LB04", age_groups, "income_share", 2010)
  line_chart("income-quintile", "LB01", income_groups, "income_share", min(spending$year))
  comparison_table("comparison-age", "LB04", age_groups, "Food category")
  comparison_table("comparison-income", "LB01", income_groups, "Food category")

  bars <- comparison %>%
    filter(demographics_code == "LB01", category %in% food[1:2]) %>%
    pivot_longer(c(before, current), names_to = "period", values_to = "value") %>%
    mutate(period = recode(period, before = "2015–2019", current = as.character(latest)),
           group = paste(category, period, sep = " · "),
           name = label, order = match(label, income_groups),
           tip = sprintf("%s\n%s\n%.2f%% of total expenditures", label, group, value)) %>%
    select(group, name, value, order, tip)
  bar_groups <- expand_grid(category = food[1:2], period = c("2015–2019", as.character(latest))) %>%
    transmute(id = paste(category, period, sep = " · "), label = id)
  emit("comparison-bars", "category_bar", "Percent of total expenditures.",
       list(groups = bar_groups, panel_columns = 2L, y = pct, data = bars), bars)

  # The post's scatter includes every age and income classification in its
  # input, including overlapping age categories. Preserve its LOESS fits.
  scatter <- spending %>% filter(category %in% food[1:2], is.finite(budget)) %>%
    inner_join(cpi, by = "year", relationship = "many-to-one") %>%
    filter(is.finite(index), index > 0) %>%
    transmute(name = characteristics_text, demographic = demographics_text, year,
              x = total_expend / (index / 100), y = budget, group = category,
              tip = sprintf("%s\n%s · %s\nReal expenditures: $%s\nBudget share: %.2f%%",
                            name, group, year, format(round(x), big.mark = ",", trim = TRUE), y))
  curves <- scatter %>% group_by(group) %>% group_modify(function(rows, key) {
    x <- seq(min(rows$x), max(rows$x), length.out = 80)
    tibble(x, y = predict(loess(y ~ x, data = rows), newdata = data.frame(x)))
  }) %>% ungroup()
  emit("real-expenditures", "scatter", "Percent of total expenditures.",
       list(x = list(label = "Real expenditures (December 1977 dollars)", decimals = 0),
            y = pct, groups = tibble(id = food[1:2], label = food[1:2], color = unname(colors[1:2])),
            data = scatter, curves = curves), scatter, max(scatter$year))

  stopifnot(setequal(names(results), names(registry)))
  write_json_pretty(list(build_id = build_id, run_id = run_id, reference_month = reference_month,
                         built_at = stamp, run_status = "complete", retrieved_utc = retrieved_utc,
                         results = results), file.path(build_dir, "manifest.json"))
  files <- list.files(build_dir, recursive = TRUE)
  writeLines(paste(vapply(file.path(build_dir, files), sha256_file, ""), files), file.path(build_dir, "SHA256SUMS"))
  create_immutable_dir(run_dir)
  write_json_pretty(run, file.path(run_dir, "manifest.json"))
}, error = function(e) {
  unlink(c(build_dir, run_dir), recursive = TRUE)
  stop(conditionMessage(e), call. = FALSE)
})
cat(build_id, "\n")
