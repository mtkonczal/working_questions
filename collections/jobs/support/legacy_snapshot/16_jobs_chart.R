suppressMessages(library(tidyverse))
library(blsR)
library(gt)

bls_set_key(Sys.getenv("BLS_KEY"))

# make_jobs_chart() only needs 30 CES series (employment + AHE for total
# nonfarm/private and each supersector). Pulling them by series ID via the
# BLS API is far faster than downloading the ~350MB "all CES series" flat
# file 00_run_monthly.R otherwise uses (that file is still needed for
# 13_cyclical_industries.R, which scans many more industries).
jobs_chart_series <- tribble(
  ~series_id, ~industry_name, ~industry_display_level, ~data_type_code,
  "CES0000000001", "Total nonfarm", 0L, "01",
  "CES0500000001", "Total private", 1L, "01",
  "CES0500000003", "Total private", 1L, "03",
  "CES0600000001", "Goods-producing", 1L, "01",
  "CES0600000003", "Goods-producing", 1L, "03",
  "CES0800000001", "Private service-providing", 1L, "01",
  "CES0800000003", "Private service-providing", 1L, "03",
  "CES1000000001", "Mining and logging", 2L, "01",
  "CES1000000003", "Mining and logging", 2L, "03",
  "CES2000000001", "Construction", 2L, "01",
  "CES2000000003", "Construction", 2L, "03",
  "CES3000000001", "Manufacturing", 2L, "01",
  "CES3000000003", "Manufacturing", 2L, "03",
  "CES4000000001", "Trade, transportation, and utilities", 2L, "01",
  "CES4000000003", "Trade, transportation, and utilities", 2L, "03",
  "CES5000000001", "Information", 2L, "01",
  "CES5000000003", "Information", 2L, "03",
  "CES5500000001", "Financial activities", 2L, "01",
  "CES5500000003", "Financial activities", 2L, "03",
  "CES6000000001", "Professional and business services", 2L, "01",
  "CES6000000003", "Professional and business services", 2L, "03",
  "CES6500000001", "Private education and health services", 2L, "01",
  "CES6500000003", "Private education and health services", 2L, "03",
  "CES7000000001", "Leisure and hospitality", 2L, "01",
  "CES7000000003", "Leisure and hospitality", 2L, "03",
  "CES8000000001", "Other services", 2L, "01",
  "CES8000000003", "Other services", 2L, "03",
  "CES9091000001", "Federal", 3L, "01",
  "CES9092000001", "State government", 3L, "01",
  "CES9093000001", "Local government", 3L, "01"
)

jobs_chart_wide <- get_n_series_table(
  jobs_chart_series$series_id,
  api_key = bls_get_key(),
  start_year = 2011,
  end_year = year(Sys.Date()),
  tidy = TRUE
)

# Reshape into the same series_id/date/value/seasonal/data_type_code/
# industry_name/industry_display_level columns make_jobs_chart() expects
# from the flat-file ces_data, so the function body is unchanged below.
ces_data <- jobs_chart_wide %>%
  pivot_longer(-c(year, month), names_to = "series_id", values_to = "value") %>%
  mutate(date = as.Date(paste0(year, "/", month, "/", 1))) %>%
  left_join(jobs_chart_series, by = "series_id") %>%
  mutate(seasonal = "S")

make_jobs_chart <- function(ces_data) {
  ces_data <- ces_data %>%
    filter(year(date) > 2010) %>%
    mutate(data_type_code = as.numeric(data_type_code))

  pull_month_value <- function(values, dates, target_date) {
    matched_value <- values[dates == target_date]

    if (length(matched_value) == 0) {
      return(NA_real_)
    }

    matched_value[[1]]
  }

  # ---- dates based on latest month in the data ----
  last_month <- max(ces_data$date, na.rm = TRUE)

  ces_last <- ces_data %>%
    filter(series_id == "CES0000000001") %>%
    filter(date == max(date)) %>%
    pull(value)

  # Employment columns run most-recent-first (1-month, then rolling 3/6/12
  # month averages, each inclusive of the current month) so the acceleration
  # or deceleration of job growth reads left to right.
  jobs_chart <- ces_data %>%
    filter(seasonal == "S") %>%
    filter(data_type_code == 1) %>%
    filter(
      industry_display_level <= 2 |
        industry_display_level == 3 &
          industry_name %in%
            c("Federal", "State government", "Local government")
    ) %>%
    group_by(industry_name) %>%
    reframe(
      change = value[date == last_month] -
        value[date == last_month %m-% months(1)],
      change_3mo_avg = (value[date == last_month] -
        value[date == last_month %m-% months(3)]) / 3,
      change_6mo_avg = (value[date == last_month] -
        value[date == last_month %m-% months(6)]) / 6,
      change_12mo_avg = (value[date == last_month] -
        value[date == last_month %m-% months(12)]) / 12,
      series_id = series_id[date == last_month]
    ) %>%
    mutate(
      change_3mo_avg = round(change_3mo_avg),
      change_6mo_avg = round(change_6mo_avg),
      change_12mo_avg = round(change_12mo_avg)
    )

  wages_chart <- ces_data %>%
    filter(seasonal == "S") %>%
    filter(data_type_code == 3) %>%
    filter(
      industry_display_level <= 2 |
        industry_display_level == 3 &
          industry_name %in%
            c("Federal", "State government", "Local government")
    ) %>%
    group_by(industry_name) %>%
    summarize(
      wage_last = pull_month_value(value, date, last_month),
      wage_year_ago = pull_month_value(
        value,
        date,
        last_month %m-% months(12)
      ),
      wage_growth_yoy = wage_last / wage_year_ago - 1,
      .groups = "drop"
    ) %>%
    select(industry_name, wage_growth_yoy)

  jobs_chart <- jobs_chart %>%
    left_join(wages_chart, by = "industry_name") %>%
    filter(industry_name != "Government") %>%
    mutate(
      chart_type = case_when(
        industry_name %in%
          c(
            "Total nonfarm",
            "Goods-producing",
            "Private service-providing",
            "Total private"
          ) ~ "Total",
        industry_name %in%
          c("Mining and logging", "Construction", "Manufacturing") ~ "Goods",
        industry_name %in%
          c("Federal", "State government", "Local government") ~ "Government",
        TRUE ~ "Services"
      )
    ) %>%
    mutate(
      chart_type = factor(
        chart_type,
        levels = c("Total", "Goods", "Services", "Government")
      )
    ) %>%
    filter(industry_name != "Service-providing")

  chart_date <- format(last_month, "%B %Y")

  jobs_chart <- jobs_chart %>%
    mutate(
      industry_name = if_else(
        industry_name == "Total nonfarm",
        "All jobs",
        industry_name
      )
    ) %>%
    arrange(industry_name)

  # Shared color domain across all four employment columns so a reader can
  # compare shading across columns directly (e.g. a noisy 1-month swing vs.
  # a smoothed 12-month average), not just within a single column.
  emp_cols <- c("change", "change_3mo_avg", "change_6mo_avg", "change_12mo_avg")
  emp_domain_max <- jobs_chart %>%
    select(all_of(emp_cols)) %>%
    unlist() %>%
    abs() %>%
    max(na.rm = TRUE)
  wage_range <- range(jobs_chart$wage_growth_yoy, na.rm = TRUE)

  jobs_chart %>%
    select(
      industry_name,
      change,
      change_3mo_avg,
      change_6mo_avg,
      change_12mo_avg,
      wage_growth_yoy,
      chart_type
    ) %>%
    gt(groupname_col = "chart_type") %>%
    row_group_order(groups = c("Total", "Goods", "Services")) %>%
    tab_header(
      title = md(paste0("**Summary of the ", chart_date, " Jobs Number**")),
      subtitle = "Employment columns: avg. monthly job change in thousands, most recent period at left. Wage growth: year-over-year."
    ) %>%
    cols_label(
      change = "1-month",
      change_3mo_avg = "3m avg",
      change_6mo_avg = "6m avg",
      change_12mo_avg = "12m avg",
      wage_growth_yoy = "year-over-year",
      industry_name = ""
    ) %>%
    fmt_number(
      columns = all_of(emp_cols),
      decimals = 0
    ) %>%
    fmt_percent(columns = wage_growth_yoy, decimals = 1) %>%
    data_color(
      columns = all_of(emp_cols),
      method = "numeric",
      palette = c("#b2182b", "#f7f7f7", "#1a9850"),
      domain = c(-emp_domain_max, emp_domain_max),
      na_color = "white"
    ) %>%
    data_color(
      columns = wage_growth_yoy,
      method = "numeric",
      palette = c("#f7fbff", "#2171b5"),
      domain = wage_range,
      na_color = "white"
    ) %>%
    tab_source_note(
      source_note = "BLS data, author's calculations. All averaged. Mike Konczal, Economic Security Project."
    ) %>%
    tab_spanner(
      label = "employment change (avg. monthly, thousands)",
      columns = all_of(emp_cols)
    ) %>%
    tab_spanner(
      label = "wage growth",
      columns = wage_growth_yoy
    ) %>%
    # Warm Navy header with a Soft Green accent underline (ESP C3 palette),
    # kept out of the heatmap's own red/green so the two don't compete.
    tab_style(
      style = list(
        cell_fill(color = "#2c3254"),
        cell_text(color = "white", weight = "bold", font = "Neue Haas Grotesk Display Pro")
      ),
      locations = list(cells_column_labels(), cells_column_spanners())
    ) %>%
    tab_style(
      style = cell_text(
        color = "#2c3254",
        weight = "bold",
        font = "Neue Haas Grotesk Display Pro"
      ),
      locations = cells_row_groups()
    ) %>%
    tab_style(
      style = cell_text(font = "Publico Banner"),
      locations = cells_title(groups = "title")
    ) %>%
    tab_options(
      table.border.top.color = "#2c3254",
      table.border.top.width = px(3),
      table.border.bottom.color = "#2c3254",
      heading.border.bottom.color = "#2c3254",
      column_labels.border.top.color = "#2c3254",
      column_labels.border.bottom.color = "#70ad8f",
      column_labels.border.bottom.width = px(3),
      row_group.border.top.color = "#caccd4",
      row_group.border.bottom.color = "#caccd4",
      row_group.background.color = "#f4f2e4",
      table_body.hlines.color = "#e5e5e5",
      data_row.padding = px(6),
      row_group.padding = px(6),
      column_labels.padding = px(8)
    ) %>%
    opt_table_font(font = "Public Sans") %>%
    sub_missing(missing_text = "") %>%
    gtsave(., filename = "graphics/jobs_chart.png")
}

make_jobs_chart(ces_data)
