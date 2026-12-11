# Offline build: Rscript collections/genderjobs/scripts/build.R
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")

root <- "collections/genderjobs"
panel_path <- file.path(root, "inputs/ces_l2_l4_panel.rds")
stopifnot(file.exists(panel_path))
ces <- readRDS(panel_path)
panel <- ces$panel
provenance_retrieved <- function(dir) {   # newest retrieved_utc in inputs/PROVENANCE.json (the input vintage, kept with the inputs)
  pv <- jsonlite::fromJSON(file.path(dir, "PROVENANCE.json"), simplifyVector = FALSE)$files
  stopifnot(length(pv) > 0, all(setdiff(list.files(dir), "PROVENANCE.json") %in% names(pv)))
  max(vapply(pv, \(x) x$retrieved_utc, ""))
}
# Coverage end of a level: the last month in which every industry used (all-employee and women series) has a value. L4 detail lags L2.
coverage_end <- function(level_name) {
  inds <- ces$level_industries[[level_name]] |> filter(has_women); ids <- unique(c(inds$series_all, inds$series_women))
  ok <- panel |> filter(series_id %in% ids, !is.na(value)) |> count(date) |> filter(n == length(ids))
  max(ok$date)
}
registry <- load_registry(getwd(), "genderjobs")

run_id <- new_id("run")
build_id <- new_id("build")
out <- file.path(root, "work/builds", build_id)
run <- file.path(root, "data/runs", run_id)
create_immutable_dir(out)
create_immutable_dir(run)
results <- list()
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")

emit <- function(id, type, subtitle, caption, rows, latest, fields) {
  path <- file.path(out, "charts", id)
  dir.create(path, recursive = TRUE)
  spec <- c(list(schema = 1L, id = id, type = type, title = registry[[id]]$title_neutral,
                 subtitle = subtitle, caption = caption), fields)
  write_json_pretty(spec, file.path(path, "spec.json"))
  write_csv(rows, file.path(path, "data.csv"))
  write_json_pretty(list(id = id, latest_observation = as.character(latest)), file.path(path, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = list(latest_observation = as.character(latest)))
}

# Exact midpoint shift-share identity: dW_i = s_bar * dE_i (between) + E_bar * ds_i (within).
run_shift_share <- function(level_name, base_date, end_date) {
  inds <- ces$level_industries[[level_name]] |> filter(has_women)
  p0 <- panel |> filter(date == as.Date(base_date)) |> select(series_id, v0 = value)
  p1 <- panel |> filter(date == as.Date(end_date)) |> select(series_id, v1 = value)
  df <- inds |>
    left_join(p0, by = c("series_all" = "series_id")) |> rename(E0 = v0) |>
    left_join(p1, by = c("series_all" = "series_id")) |> rename(E1 = v1) |>
    left_join(p0, by = c("series_women" = "series_id")) |> rename(W0 = v0) |>
    left_join(p1, by = c("series_women" = "series_id")) |> rename(W1 = v1) |>
    drop_na(E0, E1, W0, W1) |>
    mutate(
      dE_i = E1 - E0,
      dW_i = W1 - W0,
      s0 = W0 / E0,
      s1 = W1 / E1,
      s_bar = (s0 + s1) / 2,
      E_bar = (E0 + E1) / 2,
      between_k = s_bar * dE_i,
      within_k = E_bar * (s1 - s0)
    )
  stopifnot(nrow(df) > 0, max(abs(df$dW_i - (df$between_k + df$within_k))) < 1e-6)
  dE <- sum(df$dE_i)
  dW <- sum(df$dW_i)
  list(
    detail = df,
    summary = tibble(
      level = level_name,
      base_date = as.Date(base_date),
      end_date = as.Date(end_date),
      n_industries = nrow(df),
      dE = round(dE, 1),
      dW = round(dW, 1),
      total_pct = round(100 * dW / dE, 1),
      between_pp = round(100 * sum(df$between_k) / dE, 1),
      within_pp = round(100 * sum(df$within_k) / dE, 1)
    )
  )
}

end_l2 <- coverage_end("L2"); end_l4 <- coverage_end("L4")
# The two "Since ..." windows run to the newest month each level covers; the historical windows are fixed comparisons.
win_specs <- tribble(
  ~id,            ~label,             ~base_date,    ~end_l2,       ~end_l4,
  "since_dec24",  "Since Dec 2024",   "2024-12-01",  format(end_l2), format(end_l4),
  "since_nov25",  "Since Nov 2025",   "2025-11-01",  format(end_l2), format(end_l4),
  "y2023_2024",   "2023–2024",        "2022-12-01",  "2024-12-01",  "2024-12-01",
  "y2021_2022",   "2021–2022",        "2020-12-01",  "2022-12-01",  "2022-12-01",
  "y2015_2019",   "2015–2019",        "2015-01-01",  "2019-12-01",  "2019-12-01"
)

build_window_rows <- function(level_name) {
  end_col <- if (level_name == "L2") "end_l2" else "end_l4"
  out_list <- vector("list", nrow(win_specs))
  for (i in seq_len(nrow(win_specs))) {
    w <- win_specs[i, ]
    res <- run_shift_share(level_name, w$base_date, w[[end_col]])$summary
    out_list[[i]] <- res |> mutate(window_id = w$id, window_label = w$label, order = i)
  }
  bind_rows(out_list)
}

ss_l2 <- build_window_rows("L2")
ss_l4 <- build_window_rows("L4")
ss_all <- bind_rows(ss_l2, ss_l4)

to_cat_bars <- function(df) {
  bind_rows(
    df |> transmute(group = "total", name = window_label, value = total_pct, order = order,
                    tip = sprintf("%s (%s to %s)\nWomen's share of net gains: %.1f%%\nWomen: %+.0fk | Total: %+.0fk",
                                  window_label, format(base_date, "%b %Y"), format(end_date, "%b %Y"), total_pct, dW, dE)),
    df |> transmute(group = "between", name = window_label, value = between_pp, order = order,
                    tip = sprintf("%s (%s to %s)\nBetween-industry (mix): %+.1f pp of net gains",
                                  window_label, format(base_date, "%b %Y"), format(end_date, "%b %Y"), between_pp)),
    df |> transmute(group = "within", name = window_label, value = within_pp, order = order,
                    tip = sprintf("%s (%s to %s)\nWithin-industry shifts: %+.1f pp of net gains",
                                  window_label, format(base_date, "%b %Y"), format(end_date, "%b %Y"), within_pp))
  )
}

ss_groups <- list(
  list(id = "total", label = "Women’s share of net gains"),
  list(id = "between", label = "Between-industry (mix)"),
  list(id = "within", label = "Within-industry")
)

emit(
  "gender-shift-share-windows", "category_bar",
  "Percent of total net payroll gains going to women, split into industry-mix and within-industry parts.",
  paste0("BLS CES, seasonally adjusted. 11 supersectors through ", format(end_l2, "%b %Y"), "; 98 industries through ",
         format(end_l4, "%b %Y"), ". Mike Konczal."),
  ss_all, end_l2,
  list(
    panel_columns = 3L,
    margin_left = 122L,
    row_height = 34L,
    bar_padding = 0.28,
    color = "#0f5c66",
    y = list(suffix = "%", decimals = 1L, signed = TRUE),
    groups = ss_groups,
    data = to_cat_bars(ss_l2),
    views = list(
      list(
        label = "11 supersectors",
        subtitle = "Percent of total net payroll gains going to women (11 CES supersectors).",
        groups = ss_groups,
        data = to_cat_bars(ss_l2)
      ),
      list(
        label = "98 detailed industries",
        subtitle = "Percent of total net payroll gains going to women (98 CES industries, 99.5% of payrolls).",
        groups = ss_groups,
        data = to_cat_bars(ss_l4)
      )
    )
  )
)

# Chart 2: Supersector contributions (thousands of women's jobs, between vs. within) across historical windows.
short_sector <- function(x) {
  recode(x,
    "Private education and health services" = "Educ. & health services",
    "Trade, transportation, and utilities" = "Trade, transp. & utilities",
    "Professional and business services" = "Prof. & business services",
    "Leisure and hospitality" = "Leisure & hospitality",
    "Financial activities" = "Financial activities",
    "Mining and logging" = "Mining & logging"
  )
}

super_windows <- win_specs |> filter(id %in% c("since_dec24", "since_nov25", "y2023_2024", "y2015_2019"))
super_csv_list <- list()
super_views <- list()
for (i in seq_len(nrow(super_windows))) {
  w <- super_windows[i, ]
  det <- run_shift_share("L2", w$base_date, w$end_l2)$detail |>
    mutate(short_name = short_sector(industry_name)) |>
    arrange(desc(dW_i)) |>
    mutate(order = row_number())
  super_csv_list[[i]] <- det |> transmute(
    window = w$label, base_date = w$base_date, end_date = w$end_l2,
    industry = industry_name, dE = round(dE_i, 1), dW = round(dW_i, 1),
    between_k = round(between_k, 1), within_k = round(within_k, 1)
  )
  bars <- bind_rows(
    det |> transmute(group = "between", name = short_name, value = round(between_k, 0), order = order,
                     tip = sprintf("%s (%s)\nBetween-industry (mix): %+.0fk women's jobs\nTotal sector change: %+.0fk",
                                   industry_name, w$label, between_k, dE_i)),
    det |> transmute(group = "within", name = short_name, value = round(within_k, 0), order = order,
                     tip = sprintf("%s (%s)\nWithin-industry shift: %+.0fk women's jobs\nFemale share: %.1f%% → %.1f%%",
                                   industry_name, w$label, within_k, 100 * s0, 100 * s1))
  )
  super_views[[i]] <- list(
    label = w$label,
    subtitle = paste0("Contribution to women’s employment change by supersector, thousands of jobs (", w$label, ")."),
    groups = list(
      list(id = "between", label = "Between-industry (mix)"),
      list(id = "within", label = "Within-industry")
    ),
    data = bars
  )
}

emit(
  "gender-supersector-contrib", "category_bar",
  "Contribution to women’s employment change by supersector, thousands of jobs.",
  "BLS CES, seasonally adjusted. Midpoint shift-share decomposition across 11 supersectors. Mike Konczal.",
  bind_rows(super_csv_list), end_l2,
  list(
    panel_columns = 2L,
    margin_left = 175L,
    row_height = 28L,
    bar_padding = 0.24,
    color = "#0f5c66",
    y = list(suffix = "k", decimals = 0L, signed = TRUE),
    groups = super_views[[1]]$groups,
    data = super_views[[1]]$data,
    views = super_views
  )
)

# Manifests and checksums
in_files <- list.files(file.path(root, "inputs"), full.names = TRUE)
stopifnot(all(file.copy(in_files, run)))
retrieved <- provenance_retrieved(file.path(root, "inputs"))
reference_month <- format(end_l2, "%Y-%m")
write_json_pretty(
  list(status = "complete", reference_month = reference_month, retrieved_utc = retrieved,
       inputs_sha256 = as.list(setNames(vapply(file.path(run, basename(in_files)), sha256_file, ""), basename(in_files)))),
  file.path(run, "manifest.json")
)
stopifnot(setequal(names(results), names(registry)))
write_json_pretty(
  list(build_id = build_id, run_id = run_id, reference_month = reference_month,
       built_at = stamp, retrieved_utc = retrieved, run_status = "complete", results = results),
  file.path(out, "manifest.json")
)
out_files <- list.files(out, recursive = TRUE)
writeLines(paste(vapply(file.path(out, out_files), sha256_file, ""), out_files), file.path(out, "SHA256SUMS"))
print(ss_l2 |> select(window_label, dE, dW, total_pct, between_pp, within_pp))
print(ss_l4 |> select(window_label, dE, dW, total_pct, between_pp, within_pp))
message(build_id)
