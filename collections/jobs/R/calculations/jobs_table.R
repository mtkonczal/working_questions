# jobs-jobs-table. CES (establishment survey) employment change and wage growth by industry.
# Migrated from legacy 16_jobs_chart.R (sha256 e9593388...), the data preparation inside make_jobs_chart().
# Statements preserved: 1-month change; 3/6/12-month average monthly change = (level_t - level_{t-k}) / k,
# rounded to integer thousands AFTER averaging (as legacy; the 1-month change is not rounded);
# wage growth = AHE_t / AHE_{t-12} - 1 (NOMINAL average hourly earnings, CES...03); all CES series SA.
# Intended differences (jobs/decisions/g2.md): month lookups are explicit and return NA rather than
# silently dropping an industry (reframe would error or lose rows); an unexpectedly missing employment
# input is an ERROR, while a wage that does not exist for an industry (government levels have no AHE
# series) is a legitimate blank and reported separately. No global ces_data is read or overwritten.
# This is a TABLE; the renderer has no table type (see decisions). It is not a detailed-industry
# coverage panel: it holds ~30 supersector series only.

JOBS_TABLE_GOV <- c("Federal", "State government", "Local government")

# long: normalized run table. meta: data.frame(series_id, industry, level, data_type) from the registry.
jobs_table_calc <- function(long, meta, last_month = NULL) {
  p <- long[long$series_id %in% meta$series_id, c("series_id", "date", "value")]
  p <- merge(p, meta, by = "series_id")
  p$data_type <- as.character(p$data_type)
  get <- function(sid, dt) { v <- p$value[p$series_id == sid & p$date == dt]; if (length(v) == 0) NA_real_ else v[[1]] }
  if (is.null(last_month)) {   # latest month with a numeric total nonfarm employment level
    tn <- p[p$series_id == "CES0000000001" & !is.na(p$value), ]
    if (!nrow(tn)) stop("CES0000000001 (total nonfarm employment) has no numeric observations.")
    last_month <- max(tn$date)
  }
  back <- function(k) seq(last_month, by = paste0("-", k, " months"), length.out = 2)[2]
  emp <- unique(meta[meta$data_type == "01", c("series_id", "industry", "level")])
  rows <- lapply(seq_len(nrow(emp)), function(i) {
    s <- emp$series_id[i]; v0 <- get(s, last_month)
    data.frame(series_id = s, industry_name = emp$industry[i],
      change = v0 - get(s, back(1)),
      change_3mo_avg = round((v0 - get(s, back(3))) / 3),
      change_6mo_avg = round((v0 - get(s, back(6))) / 6),
      change_12mo_avg = round((v0 - get(s, back(12))) / 12), stringsAsFactors = FALSE) })
  tab <- do.call(rbind, rows)
  wsr <- unique(meta[meta$data_type == "03", c("series_id", "industry")])
  wage_unexpected <- character()
  tab$wage_growth_yoy <- vapply(seq_len(nrow(tab)), function(i) {
    ws <- wsr$series_id[wsr$industry == tab$industry_name[i]]
    if (!length(ws)) return(NA_real_)                       # no wage series exists: legitimate blank
    a <- get(ws, last_month); b <- get(ws, back(12))
    if (is.na(a) || is.na(b)) wage_unexpected <<- c(wage_unexpected, tab$industry_name[i])
    a / b - 1 }, numeric(1))
  tab$chart_type <- dplyr::case_when(
    tab$industry_name %in% c("Total nonfarm", "Goods-producing", "Private service-providing", "Total private") ~ "Total",
    tab$industry_name %in% c("Mining and logging", "Construction", "Manufacturing") ~ "Goods",
    tab$industry_name %in% JOBS_TABLE_GOV ~ "Government", TRUE ~ "Services")
  tab$chart_type <- factor(tab$chart_type, levels = c("Total", "Goods", "Services", "Government"))
  tab$industry_name <- ifelse(tab$industry_name == "Total nonfarm", "All jobs", tab$industry_name)
  tab <- dplyr::arrange(tab, industry_name)   # dplyr::arrange (C-locale) exactly as the legacy did
  emp_cols <- c("change", "change_3mo_avg", "change_6mo_avg", "change_12mo_avg")
  emp_missing <- tab$industry_name[!stats::complete.cases(tab[, emp_cols])]
  wage_structural <- tab$industry_name[is.na(tab$wage_growth_yoy) & !(tab$industry_name %in% wage_unexpected)]
  list(table = tab[, c("industry_name", emp_cols, "wage_growth_yoy", "chart_type", "series_id")], last_month = last_month,
       problems = list(employment_missing = emp_missing, wage_missing_unexpected = unique(wage_unexpected),
                       wage_blank_structural = wage_structural))
}

# Table spec (type "table"): PROPOSED schema for a future renderer, not supported by public/site/renderer.js today.
build_chart <- function(long, chart, cfg, run) {
  meta <- do.call(rbind, lapply(chart$series, function(s) data.frame(series_id = s$id, industry = s$industry,
    level = s$level, data_type = s$data_type, stringsAsFactors = FALSE)))
  res <- jobs_table_calc(long, meta)
  if (length(res$problems$employment_missing))
    stop("Unexpectedly missing employment inputs for: ", paste(res$problems$employment_missing, collapse = ", "))
  tab <- res$table
  cm <- format(res$last_month, "%B %Y")
  emp_cols <- c("change", "change_3mo_avg", "change_6mo_avg", "change_12mo_avg")
  emp_domain_max <- max(abs(unlist(tab[, emp_cols])), na.rm = TRUE)
  spec <- list(schema = 1L, id = chart$id, type = "table",
    title = paste0("Summary of the ", cm, " jobs number"),
    subtitle = "Employment columns: average monthly job change in thousands, most recent period at left. Wage growth: nominal average hourly earnings, year over year.",
    caption = paste0("BLS, CES, seasonally adjusted. Government levels have no average hourly earnings series (blank). ", cfg$display$byline, "."),
    banded = TRUE,
    heat = list(columns = emp_cols, max = emp_domain_max, key_label = "Monthly job change (thousands): pale amber = decline, darker teal = larger gain"),
    groups = c("Total", "Goods", "Services", "Government"),
    columns = list(list(key = "change", label = "1-month", signed = TRUE),
                   list(key = "change_3mo_avg", label = "3m avg", signed = TRUE),
                   list(key = "change_6mo_avg", label = "6m avg", signed = TRUE),
                   list(key = "change_12mo_avg", label = "12m avg", signed = TRUE),
                   list(key = "wage_growth_yoy", label = "Wages, YoY", format = "percent1")),
    rows = lapply(seq_len(nrow(tab)), function(i) list(industry = tab$industry_name[i], group = as.character(tab$chart_type[i]),
      emphasis = identical(tab$industry_name[i], "All jobs"),
      change = tab$change[i], change_3mo_avg = tab$change_3mo_avg[i], change_6mo_avg = tab$change_6mo_avg[i],
      change_12mo_avg = tab$change_12mo_avg[i],
      wage_growth_yoy = if (is.na(tab$wage_growth_yoy[i])) NULL else tab$wage_growth_yoy[i])))
  list(spec = spec, csv = tab[, setdiff(names(tab), "series_id")],
       summary = list(latest_observation = format(res$last_month, "%Y-%m"),
                      all_jobs_1mo_thousands = tab$change[tab$industry_name == "All jobs"],
                      wage_blank_structural = paste(res$problems$wage_blank_structural, collapse = "; ")))
}
