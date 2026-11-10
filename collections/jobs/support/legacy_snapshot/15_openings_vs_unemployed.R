library(tidyverse)
library(ggtext)
library(blsR)
library(tidyusmacro)
library(scales)
library(lubridate)
source("scripts/graphic_scripts.R")

# Total unemployed workers (CPS) against total job openings (JOLTS), both as
# levels. Unlike most series pairs in this repo these are already on the same
# scale (millions of people / positions), so they can share one y-axis without
# an index or dual-axis trick.

positive_color <- "#2c3254" # Warm navy: unemployed workers
red_color <- "#ff8361" # Warm red: job openings

chart_start <- as.Date("2023-01-01")

unemployment_series <- "LNS13000000" # CPS, unemployment level, SA, thousands
openings_series <- "JTS000000000000000JOL" # JOLTS, total nonfarm job openings level, SA, thousands

pull_start_year <- year(chart_start) - 1 # a year of run-in so nothing starts on NA
pull_end_year <- as.integer(format(Sys.Date(), "%Y"))

openings_vs_unemployed <- NULL

# Try the BLS API first.
openings_vs_unemployed <- tryCatch(
  {
    bls_set_key(Sys.getenv("BLS_KEY"))
    get_n_series_table(
      c(unemployment_series, openings_series),
      api_key = bls_get_key(),
      start_year = pull_start_year,
      end_year = pull_end_year,
      tidy = TRUE
    ) %>%
      transmute(
        date = as.Date(paste0(year, "/", month, "/1")),
        unemployed = as.numeric(.data[[unemployment_series]]) / 1000,
        openings = as.numeric(.data[[openings_series]]) / 1000
      ) %>%
      arrange(date)
  },
  error = function(e) {
    message(
      "BLS API pull failed (",
      conditionMessage(e),
      "); falling back to FRED."
    )
    NULL
  }
)

# Fallback: FRED (UNEMPLOY = unemployment level, JTSJOL = job openings level).
# Requires FRED_API_KEY in .Renviron; series correspond to the same BLS data.
if (is.null(openings_vs_unemployed)) {
  library(fredr)
  fredr_set_key(Sys.getenv("FRED_API_KEY"))

  fred_series <- function(series_id, value_name) {
    fredr(
      series_id = series_id,
      observation_start = chart_start - months(12)
    ) %>%
      transmute(date, {{ value_name }} := value / 1000)
  }

  openings_vs_unemployed <- fred_series("UNEMPLOY", unemployed) %>%
    full_join(fred_series("JTSJOL", openings), by = "date") %>%
    arrange(date)
}

plot_df <- openings_vs_unemployed %>%
  filter(date >= chart_start) %>%
  pivot_longer(
    c(unemployed, openings),
    names_to = "series",
    values_to = "value"
  ) %>%
  drop_na(value) %>%
  mutate(
    series_label = if_else(
      series == "unemployed",
      "Unemployed Workers",
      "Job Openings"
    ),
    line_color = if_else(series == "unemployed", positive_color, red_color)
  )

latest_row <- openings_vs_unemployed %>%
  drop_na(unemployed, openings) %>%
  slice_max(date, n = 1)

latest_labels <- plot_df %>%
  group_by(series_label, line_color) %>%
  slice_max(date, n = 1, with_ties = FALSE) %>%
  ungroup() %>%
  mutate(label = paste0(series_label, ": ", number(value, accuracy = 0.1), "M"))

# Headline follows the data rather than being retyped each month.
openings_gap <- latest_row$openings / latest_row$unemployed
chart_title <- case_when(
  openings_gap >= 1.03 ~ "Job Openings Now Outnumber Unemployed Workers",
  openings_gap <= 0.97 ~ "Unemployed Workers Now Outnumber Job Openings",
  TRUE ~ "Job Openings and Unemployed Workers Are About Even"
)

chart_caption <- paste0(
  "BLS, CPS (unemployment level) and JOLTS (job openings level), seasonally adjusted. ",
  "Mike Konczal, Economic Security Project."
)

openings_vs_unemployed_plot <- ggplot(
  plot_df,
  aes(date, value, color = line_color)
) +
  geom_line(linewidth = 1.6, na.rm = TRUE) +
  geom_point(data = latest_labels, size = 3, show.legend = FALSE) +
  geom_text(
    data = latest_labels,
    aes(label = label),
    hjust = 0,
    nudge_x = 25,
    size = 4.6,
    fontface = "bold",
    show.legend = FALSE
  ) +
  scale_color_identity() +
  scale_y_continuous(
    labels = number_format(accuracy = 0.1, suffix = "M"),
    breaks = scales::breaks_pretty(n = 6)
  ) +
  scale_x_date(
    date_labels = "%b\n%Y",
    breaks = date_breaks_gg(6, max(plot_df$date)),
    expand = expansion(mult = c(0.02, 0.02))
  ) +
  coord_cartesian(clip = "off") +
  labs(
    title = chart_title,
    subtitle = sprintf(
      "Total unemployed workers vs. total job openings, levels, since %s. Through %s.",
      format(chart_start, "%B %Y"),
      format(latest_row$date, "%B %Y")
    ),
    x = NULL,
    y = NULL,
    caption = chart_caption
  ) +
  theme_esp(base_size = 14) +
  theme(
    plot.title = element_text(size = 22, face = "bold", color = positive_color),
    plot.subtitle = element_text(size = 13, color = positive_color),
    plot.caption = element_text(size = 10, color = "grey40"),
    panel.grid.major.x = element_blank(),
    panel.grid.major.y = element_line(color = "grey82"),
    plot.margin = margin(5.5, 175, 5.5, 5.5)
  )

openings_vs_unemployed_plot

ggsave(
  "graphics/15_openings_vs_unemployed.png",
  plot = openings_vs_unemployed_plot,
  dpi = "retina",
  width = 11,
  height = 6.5,
  units = "in"
)
