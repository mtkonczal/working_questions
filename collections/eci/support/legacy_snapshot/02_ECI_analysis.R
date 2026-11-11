# Mike Konczal
library(tidyverse)
library(ggtext)
library(ggrepel)
library(scales)
library(lubridate)
library(janitor)
library(seasonal)
library(xts)
library(ggh4x)
library(gt)

source("scripts/theme_esp.R") # ESP graphing standard (same as the jobs repo)
source("scripts/bls_api.R") # BLS API loader for unemployment rate, CPI, AHE


##### SET UP SOME THINGS #####
# theme_esp() plus the larger text sizes used for the monthly graphics.
theme_eci <- function() {
  theme_esp() +
    theme(
      legend.position = "none",
      panel.grid.major.x = element_blank(),
      plot.title = element_text(size = 22, face = "bold", color = "#2c3254"),
      plot.subtitle = element_text(size = 14, color = "#2c3254"),
      plot.caption = element_text(size = 10, color = "grey35"),
      axis.text = element_text(size = 12, color = "#2c3254"),
      legend.text = element_text(size = 13, color = "#2c3254"),
      strip.text = element_text(size = 13, face = "bold", color = "#2c3254"),
      plot.margin = margin(10, 15, 10, 10)
    )
}

# Caption standard from the jobs repo: source, author's calculations, byline.
# `note` adds an explanatory line above it.
eci_caption <- function(source = "BLS, ECI, seasonally adjusted", note = NULL) {
  paste0(
    if (!is.null(note)) paste0(note, "\n"),
    source, ". Author's calculations. Mike Konczal, Economic Security Project."
  )
}

load_eci_long_data <- function(location) {
  # Data is originally from here:
  # https://www.bls.gov/eci/data.htm
  eci_long <- read_csv(location) %>%
    filter(type == "ECI Wage Growth (SIC)") %>%
    mutate(date = date %m-% months(1))
  return(eci_long)
}


draw_eci_unemployment <- function(eci, graphic_title = "This is clearly not a demand shock, which leaves us with a supply one.", quarter_lag = 4, naming_threshold = -0.01){

  eci_long <- read_csv("data/sic_eci_yoy_long.csv") %>%
    select(date,value) %>%
    filter(date < "2002-03-01") %>%
    mutate(value = value/100)

  eci_full <- eci %>%
    filter(series_id == "CIS2020000000000I") %>%
    select(date, value) %>%
    mutate(value = (value/lag(value,quarter_lag)-1)) %>%
    na.omit() %>%
    rbind(eci_long) %>%
    arrange(date)

  # LNS14000000 is the BLS series behind FRED's UNRATE (monthly, SA, percent).
  unrate <- prep_BLS_data("LNS14000000", start_year = 1976) %>%
    transmute(date, unrate = value/100)

  eci_full_graphic <- eci_full %>%
    left_join(unrate, by="date") %>%
    rename(eci_wages = value) %>%
    mutate(eci_wagesP = eci_wages - lag(eci_wages,quarter_lag),
           unrateP = unrate - lag(unrate, quarter_lag),
           max_value = date < max(date) %m-% months(12),
           max_value = as.factor(max_value),
           name_value = if_else(eci_wagesP < naming_threshold | date == max(date), as.character(format(date, '%b\n%Y')), as.character(NA)))

  lm_model <- lm(eci_wagesP ~ unrate, data = eci_full_graphic)
  eci_full_graphic$predicted <- predict(lm_model, eci_full_graphic)

  year_range <- paste(format(min(eci_full_graphic$date), "%Y"), format(max(eci_full_graphic$date), "%Y"), sep = "-")

  eci_full_graphic %>%
    ggplot(aes(unrate, eci_wagesP, color=max_value, label=name_value)) +
    theme_eci() +
    geom_point(size = 2) +
    geom_text_repel(size = 4) +
    geom_line(aes(unrate, predicted), color="#2c3254") +
    labs(title = graphic_title,
         subtitle = paste0("Change in year-over-year private ECI nominal wage growth from a year ago, versus the unemployment rate. ", year_range, "."),
         caption = eci_caption("BLS, ECI and CPS, seasonally adjusted", note = "ECI data prior to 2002 from SIC, NAICS after."),
         x = "Unemployment Rate",
         y = "Change in ECI year-over-year private wage growth from one year ago") +
    theme(axis.title.x = element_text(size = 13, color = "#2c3254", margin = margin(t = 12)),
          axis.title.y = element_text(size = 13, color = "#2c3254", angle = 90, margin = margin(r = 12)),
          panel.grid.major.x = element_line(linewidth = 0.4)) +
    scale_x_continuous(label=percent, breaks = seq(.035,.11, .015)) +
    scale_y_continuous(label=percent) +
    # Last 12 months in warm red, history in blue.
    scale_color_manual(values = c("FALSE" = "#ff8361", "TRUE" = "#2D779C"))

}



#### Graphic Long Term ####
draw_long_eci_graphic <- function(eci, eci_long, graphic_title, legend_length = 12) {
  eci_long <- eci %>%
    filter(series_id == "CIS2020000000000Q") %>%
    select(date, value) %>%
    mutate(type = "ECI Wage Growth (NAICS)") %>%
    rbind(eci_long) %>%
    group_by(type) %>%
    mutate(value = (1 + value / 100)^4 - 1) %>%
    ungroup() %>%
    arrange(date)

  date_breaks <- sort(unique(eci_long$date), decreasing = TRUE)
  date_breaks <- date_breaks[seq(1, length(date_breaks), legend_length)]
  final_value = eci_long[which.max(eci_long$date),2]

  eci_long %>%
    mutate(typeF = factor(type, levels = c("ECI Wage Growth (SIC)", "ECI Wage Growth (NAICS)"))) %>%
    mutate(last_value = value[date == max(date)]) %>%
    ggplot(aes(date, value, color = typeF)) +
    geom_line(linewidth = 1) +
    labs(
      x = "", y = "", title = graphic_title,
      subtitle = paste("ECI: 3-month percent change, annualized, nominal wages and salaries for private workers.", "\n",
        "Dashed red line reflects last quarter's value of ", label_percent(accuracy = 0.01)(as.numeric(final_value)),
        sep = ""
      ),
      caption = eci_caption(note = "(SIC) and (NAICS) refer to the Standard Industrial Classification and North American Industry Classification Systems.")
    ) +
    scale_x_date(date_labels = "%b\n%Y", breaks = date_breaks) +
    scale_y_continuous(labels = scales::percent) +
    theme_eci() +
    theme(legend.position = "inside", legend.position.inside = c(0.25, 0.8)) +
    scale_color_manual(values = c("#70ad8f", "#2c3254")) +
    # COMMENT OUT LAST LINE IF WE DON'T WANT LINE
    geom_line(aes(date, last_value), linewidth = 0.8, color = "#ff8361", alpha = 0.8, linetype = "dashed")
}

seasonal_adjustment <- function(eci, ts_series_id = "CIU2020000000710Q") {
  incentive_pay <- eci %>% filter(series_id == ts_series_id)
  incentive_pay_ts <- ts(incentive_pay$value, start = c(min(incentive_pay$year), 2), frequency = 4)
  m <- seas(incentive_pay_ts)
  incentive_pay_SA <- final(m)
  incentive_pay_ts <- data.frame(value = as.matrix(incentive_pay_SA), date = as.Date(as.yearmon(time(incentive_pay_SA)))) %>% mutate(type = "Seasonally-Adjusted, Author's Calculations")
  incentive_pay_ts$date <- incentive_pay_ts$date %m-% months(1)
  return(incentive_pay_ts)
}

draw_eci_SA_series <- function(eci, sa_title = "Default title", ts_series_id = "CIU2020000000710Q") {
  incentive_pay_ts <- seasonal_adjustment(eci)
  eci_ip_dates <- unique(incentive_pay_ts$date)
  eci_ip_dates <- sort(eci_ip_dates, decreasing = TRUE)
  eci_ip_dates <- eci_ip_dates[seq(1, length(eci_ip_dates), 2)]

  incentive_pay_graphic <- incentive_pay_ts %>%
    select(value, date) %>%
    mutate(value = (1 + value / 100)^4 - 1) %>%
    filter(date > "2018-01-01") %>%
    mutate(num_label = round(100 * value, 1)) %>%
    mutate(num_label2 = ifelse(date >= "2021-09-01", num_label, NA))

  ip_line <- incentive_pay_ts %>%
    filter(year(date)>=2018 & year(date) <=2019) %>%
    select(date, value) %>%
    mutate(ip_line = cumprod(1+value/100),
              ip_lineA = ip_line^(0.5)-1) %>%
    filter(date == max(date)) %>%
    pull(ip_lineA)

  incentive_pay_graphic %>%
    ggplot(aes(date, value)) +
    geom_col(linewidth = 0, fill = "#2D779C") +
    geom_hline(yintercept = ip_line, color = "#ff8361", linetype = "dashed", linewidth = 1.2) +
    labs(
      x = "", y = "", title = sa_title,
      subtitle = "Wages, private workers, excluding incentive paid occupations, 3-month percent change annualized.\nDotted line 2018-2019 average. Seasonal adjustment calculated with R's seasonal library, using X-13ARIMA-SEATS.",
      caption = eci_caption("BLS, ECI, seasonally adjusted")
    ) +
    scale_x_date(date_labels = "%b\n%Y", breaks = eci_ip_dates) +
    scale_y_continuous(labels = scales::percent) +
    theme_eci() +
    geom_text(aes(x = date, y = value, label = num_label2), nudge_y = 0.0017, size = 4.5, color = "#2c3254", show.legend = FALSE)
}


##### Real wages: ECI private wages versus CPI #####
# One plotting routine for both real-wage graphics (quarterly annualized and
# year over year). Lines are ECI private wages and headline CPI-U; the shaded
# area between them is green where wages beat CPI and red where CPI beats wages.
# `plot_data` has columns date, wages, cpi (both as decimal rates).
draw_real_wage_ribbon <- function(plot_data, graphic_title, subtitle, caption, x_scale, legend_position = c(0.25, 0.8)) {
  line_red <- "#ff8361"
  line_green <- "#70ad8f"

  plot_data %>%
    filter(!is.na(wages), !is.na(cpi)) %>%
    ggplot(aes(x = date)) +
    # stat_difference() from ggh4x shades by which of wages and cpi is larger.
    stat_difference(aes(ymin = wages, ymax = cpi), alpha = 0.3) +
    geom_line(aes(y = cpi, color = "CPI, Headline"), linewidth = 1.2) +
    geom_line(aes(y = wages, color = "ECI, Private Wages"), linewidth = 1.2) +
    x_scale +
    scale_y_continuous(labels = scales::percent) +
    scale_color_manual(values = c("CPI, Headline" = line_red, "ECI, Private Wages" = line_green)) +
    # Fill order is (cpi > wages, wages > cpi, equal); the third is required
    # because the lines are sometimes exactly equal.
    scale_fill_manual(
      values = c(line_red, line_green, "grey60"),
      labels = c("Real Wages Falling", "Real Wages Increasing")
    ) +
    guides(
      color = guide_legend(order = 1),
      fill = guide_legend(order = 2)
    ) +
    labs(title = graphic_title, subtitle = subtitle, caption = caption) +
    theme_eci() +
    theme(legend.position = "inside", legend.position.inside = legend_position)
}

# Quarterly change, annualized. CPI-U (CUSR0000SA0) is the BLS series behind
# FRED's CPIAUCSL; its 3-month change is taken on the monthly series and joined
# to the ECI quarter-end month.
eci_versus_inflation_graph <- function(eci, graphic_title="This is a test title.", legend_length = 4){

  cpi <- prep_BLS_data("CUSR0000SA0", start_year = 2016) %>%
    mutate(cpi = (value/lag(value,3))^4-1) %>%
    select(date, cpi)

  date_breaks <- sort(unique(eci$date), decreasing = TRUE)
  date_breaks <- date_breaks[seq(1, length(date_breaks), legend_length)]

  wages <- eci %>% filter(series_id == "CIS2020000000000Q") %>%
    select(date, value) %>%
    mutate(wages = (1+value/100)^4-1) %>%
    select(date, wages)

  wages %>%
    left_join(cpi, by="date") %>%
    filter(year(date) > 2017) %>%
    draw_real_wage_ribbon(
      graphic_title,
      subtitle = "ECI wages and salaries for all private industry workers. Headline CPI. Quarterly change, annualized.",
      caption = eci_caption("BLS, ECI and CPI-U, seasonally adjusted"),
      x_scale = scale_x_date(date_labels = "%b\n%Y", breaks = date_breaks),
      legend_position = c(0.25, 0.8)
    )
}

# Year over year, same treatment. Wages are the 4-quarter change in the ECI
# private wages index; CPI is the 12-month change in CPI-U at the same month.
compare_cpi_eci <- function(eci, graphic_title = "Default title") {
  cpi <- prep_BLS_data("CUSR0000SA0", start_year = 1999) %>%
    mutate(cpi = value/lag(value, 12) - 1) %>%
    select(date, cpi)

  eci %>%
    filter(series_id == "CIS2020000000000I") %>%
    arrange(date) %>%
    select(date, wages = value) %>%
    mutate(wages = wages / lag(wages, 4) - 1) %>%
    left_join(cpi, by = "date") %>%
    draw_real_wage_ribbon(
      graphic_title,
      subtitle = "Year over year change, ECI private wages and headline CPI.",
      caption = eci_caption("BLS, ECI and CPI-U, seasonally adjusted"),
      x_scale = scale_x_date(date_labels = "%Y", date_breaks = "4 years"),
      legend_position = c(0.2, 0.85)
    )
}


##### GOOD #### Graphic 3 - Union and Nonunion:
## YEAR OVER YEAR VERSION
draw_union <- function(eci, graphic_title = "TKTKT"){
  eci %>%
    filter(series_id %in% c("CIU2020000000510A", "CIU2020000000520A")) %>% mutate(value = value/100) %>%
    ggplot(aes(date, value)) + geom_line(linewidth=1.2, color="#2D779C") + facet_wrap(~subcell_text) +
    labs(x="",y="", title=graphic_title,
         subtitle="ECI, 12-month percent change, wages and salaries for private workers",
         caption=eci_caption("BLS, ECI, not seasonally adjusted")) +
    scale_x_date(date_labels = "%b %y") +
    scale_y_continuous(labels = scales::percent) + theme_eci()
}



#### TOPLINES ####
draw_toplines_graphic_quick <- function(eci, graphic_title = "Hello World!") {

  toplines <- c("CIS1010000000000Q", "CIS1020000000000Q", "CIS2010000000000Q", "CIS2020000000000Q")

  esp_four <- c("#2c3254", "#2D779C", "#ff8361", "#70ad8f")

  eci %>%
    filter(series_id %in% toplines) %>%
    # Key on series_id, not series_title: BLS has reworded the titles before and a text match silently returns all NA.
    mutate(typeF = factor(series_id,
      levels = c("CIS2020000000000Q", "CIS1020000000000Q", "CIS2010000000000Q", "CIS1010000000000Q"),
      labels = c(
        "Wages and salaries for Private industry workers", "Wages and salaries for All Civilian workers",
        "Total compensation for Private industry workers", "Total compensation for All Civilian workers"
      )
    )) %>%
    filter(date >= "2019-01-01") %>%
    mutate(value = (1 + value / 100)^4 - 1) %>%
    mutate(num_label = round(100 * value, 1)) %>%
    mutate(num_label2 = ifelse(date >= "2021-09-01", num_label, NA)) %>%
    ggplot(aes(date, value, label = num_label2, color=typeF, fill=typeF)) +
    geom_col(linewidth = 0) +
    facet_wrap(~typeF) +
    labs(
      x = "", y = "", title = graphic_title,
      subtitle = "Wages, private workers, 3 month percent change annualized.",
      caption = eci_caption("BLS, ECI, seasonally adjusted")
    ) +
    scale_x_date(date_labels = "%b\n%Y") +
    scale_y_continuous(labels = scales::percent) +
    theme_eci() +
    geom_text(aes(x = date, y = value, label = num_label2), nudge_y = 0.0025, size = 3, show.legend = FALSE) +
    scale_fill_manual(values = esp_four) +
    scale_color_manual(values = esp_four)

}

draw_chart <- function(eci, start_date, graphic_title = "TKTKT"){
  start_date <- as.Date("2018-12-01")
  interval_since_2019 <- interval(start_date, max(eci$date)) / months(1)
  cpi <- prep_BLS_data("CUSR0000SA0", start_year = 2018) %>%
    rename(cpi = value) %>%
    mutate(this = (cpi[date==max(date)]/cpi[date==start_date])^(12/interval_since_2019) -1) %>%
    filter(date == max(date)) %>%
    pull(this)

  ahe <- prep_BLS_data("CES0500000003", start_year = 2018) %>%
    mutate(series_title = "Average Hourly Earnings, CES") %>%
    select(series_title, date, value)

  cpi <- prep_BLS_data("CUSR0000SA0", start_year = 2018) %>%
    rename(cpi = value)

#  eci_tester <- eci %>% left_join(cpi, by="date")
  toplines <- c("CIS1010000000000I","CIS1020000000000I","CIS2010000000000I","CIS2020000000000I")

#  a <- eci %>% filter(date == max(date), seasonal == "S", periodicity_code == "I", occupation_code == "000000",
#                      estimate_text == "Wages and salaries", owner_text == "Private industry workers") %>% pull(series_id)
  #toplines <- a

  b <- eci  %>% filter(series_id %in% toplines) %>%
    select(series_title, date, value) %>%
    rbind(ahe) %>%
    left_join(cpi, by="date")

  c <- b %>%
    mutate(real_value = value/cpi) %>%
    group_by(series_title) %>%
    summarize(month3_change = (value[date==max(date)]/value[date == max(date) %m-% months(3)])^4-1,
              month6_change = (value[date==max(date)]/value[date == max(date) %m-% months(6)])^2-1,
              change_since_2019 = (value[date==max(date)]/value[date=="2018-12-01"])^(12/interval_since_2019) -1,
              real_change_since_2019 = (real_value[date==max(date)]/real_value[date==start_date])^(12/interval_since_2019) -1,
              real_change_since_2022 = (real_value[date==max(date)]/real_value[date=="2022-12-01"])^(12/interval_since_2019) -1)


  c %>%
    mutate(series_title = str_remove(series_title, ", Index"),
           series_title = str_remove(series_title, " Civilian"),
           series_title = str_remove(series_title, " and occupations"),
           series_title = str_remove(series_title, " industry"),) %>%
    gt() %>%
#    gt(groupname_col = "chart_type") %>%
    tab_header(title=md("**What are the ranges of current wage growth?**"),
               subtitle = "A list of wage growth from multiple sources.") %>%
    fmt_percent(decimals = 1)


  return(b)
  #tail(eci %>% filter(series_id == "CIS1010000000000I") %>% select(date, series_title, value))
}
