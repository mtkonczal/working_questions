# ------------------------------------------------------------
# 0.  Packages + optional font
# ------------------------------------------------------------
library(tidyverse)
library(govMacroTools)
library(lubridate)
library(janitor)
library(scales)
library(glue)

# ------------------------------------------------------------

# ------------------------------------------------------------
# 2.  Real GDP growth  (% at annual rate, table 1.1.1)
# ------------------------------------------------------------
real_gdp <- nipa |>
  filter(series_code == "A191RL", table_id == "T10401") |>
  select(date, value) |>
  mutate(series = "Real Gross Domestic Product")

# ------------------------------------------------------------
# 3.  Real final sales to private domestic purchasers
# ------------------------------------------------------------
pfdd <- nipa |>
  filter(table_id == "T10401", line_no %in% c(8)) %>%
  arrange(date) %>%
  select(date, value) |>
  mutate(series = "Final Sales to Private Domestic Purchasers")

# ------------------------------------------------------------
# 4.  Merge, keep quarters ≥ 2023, prep labels + highlight
# ------------------------------------------------------------
plot_df <- bind_rows(real_gdp, pfdd) |>
  filter(year(date) >= 2023) |>
  mutate(
    series = factor(
      series,
      levels = c(
        "Real Gross Domestic Product",
        "Final Sales to Private Domestic Purchasers"
      )
    ),
    value_pct = value / 100,
    label = 100 * round(value_pct, digits = 3),
    text_y = value_pct / 2, # mid-bar
    fill_flag = if_else(
      date == max(date), # latest quarter
      "highlight",
      "normal"
    )
  )

# ------------------------------------------------------------
# 5.  2023-24 CAGR for each series
# ------------------------------------------------------------
cagr_23_24 <- function(df) {
  df |>
    filter(year(date) %in% 2023:2024) |>
    mutate(qtr_factor = (1 + value / 100)^(1 / 4)) |>
    summarise(cagr = prod(qtr_factor)^(1 / 2) - 1) |>
    pull(cagr)
}

cagr_tbl <- tribble(
  ~series                                      , ~cagr                ,
  "Real Gross Domestic Product"                , cagr_23_24(real_gdp) ,
  "Final Sales to Private Domestic Purchasers" , cagr_23_24(pfdd)
) |>
  mutate(
    series = factor(
      series,
      levels = c(
        "Real Gross Domestic Product",
        "Final Sales to Private Domestic Purchasers"
      )
    )
  )

# ------------------------------------------------------------
# 6.  Colours
# ------------------------------------------------------------
bar_col <- "#394b76"
highlight_col <- "#ff8361"
trend_col <- "#c81d25"


dates <- date_breaks_n(n = 2, plot_df$date)
# ------------------------------------------------------------
# 7.  Plot
# ------------------------------------------------------------
ggplot(plot_df, aes(date, value_pct, fill = fill_flag)) +
  geom_col() +
  geom_text(aes(y = text_y, label = label), colour = "white", size = 7) +

  ## 2023-24 guide-line and label  (inherit.aes = FALSE avoids fill_flag error)
  geom_hline(
    data = cagr_tbl,
    aes(yintercept = cagr),
    colour = trend_col,
    linewidth = 1
  ) +
  geom_text(
    data = cagr_tbl,
    aes(
      x = max(plot_df$date) + 15,
      y = cagr,
      label = glue("Avg 2023-24:\n{percent(cagr, 0.1)}")
    ),
    hjust = 1,
    vjust = -0.4,
    colour = trend_col,
    size = 5,
    inherit.aes = FALSE
  ) +

  scale_fill_manual(
    values = c(normal = bar_col, highlight = highlight_col),
    guide = "none"
  ) +
  scale_x_date(breaks = dates, date_labels = "%b\n%Y") +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.5),
    expand = expansion(mult = c(0, .05))
  ) +
  facet_wrap(~series, ncol = 2) +

  labs(
    title = title_g1_overview,
    subtitle = "Quarterly growth annualized. Red line is compound-annual growth from 2023 to 24.",
    caption = "Source: BEA NIPA Tables 1.4.1. Chart: Mike Konczal",
    x = NULL,
    y = NULL
  ) +
  theme_esp() +
  theme(
    strip.text = element_text(size = 18),
    strip.background = element_blank(),
    panel.border = element_blank(),
    panel.grid.major.y = element_line(
      colour = "grey80",
      linetype = "dotted",
      linewidth = 0.3
    ),
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(vjust = 0.5),
    plot.title.position = "plot"
  )

ggsave(
  "graphics/g1_overview.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)

# ------------------------------------------------------------
# 8.  Plot — no average line
# ------------------------------------------------------------
ggplot(plot_df, aes(date, value_pct, fill = fill_flag)) +
  geom_col() +
  geom_text(aes(y = text_y, label = label), colour = "white", size = 7) +
  scale_fill_manual(
    values = c(normal = bar_col, highlight = highlight_col),
    guide = "none"
  ) +
  scale_x_date(breaks = dates, date_labels = "%b\n%Y") +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.5),
    expand = expansion(mult = c(0, .05))
  ) +
  facet_wrap(~series, ncol = 2) +
  labs(
    title = title_g1_overview,
    subtitle = "Quarterly growth annualized.",
    caption = "Source: BEA NIPA Tables 1.4.1. Chart: Mike Konczal",
    x = NULL,
    y = NULL
  ) +
  theme_esp() +
  theme(
    strip.text = element_text(size = 18),
    strip.background = element_blank(),
    panel.border = element_blank(),
    panel.grid.major.y = element_line(
      colour = "grey80",
      linetype = "dotted",
      linewidth = 0.3
    ),
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(vjust = 0.5),
    plot.title.position = "plot"
  )

ggsave(
  "graphics/g1_overview_no_avg.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)

# ------------------------------------------------------------
# 9.  2025 CAGR (Q4 2024 → Q4 2025)
# ------------------------------------------------------------
cagr_2025 <- function(df) {
  df |>
    filter(year(date) == 2025) |>
    mutate(qtr_factor = (1 + value / 100)^(1 / 4)) |>
    summarise(cagr = prod(qtr_factor) - 1) |>
    pull(cagr)
}

trend_col_2025 <- "#2c7bb6"

cagr_tbl_both <- tribble(
  ~series                                      , ~period   , ~cagr                , ~colour        ,
  "Real Gross Domestic Product"                , "2023-24" , cagr_23_24(real_gdp) , trend_col      ,
  "Real Gross Domestic Product"                , "2025"    , cagr_2025(real_gdp)  , trend_col_2025 ,
  "Final Sales to Private Domestic Purchasers" , "2023-24" , cagr_23_24(pfdd)     , trend_col      ,
  "Final Sales to Private Domestic Purchasers" , "2025"    , cagr_2025(pfdd)      , trend_col_2025
) |>
  mutate(
    series = factor(
      series,
      levels = c(
        "Real Gross Domestic Product",
        "Final Sales to Private Domestic Purchasers"
      )
    ),
    label_text = glue("Avg {period}:\n{percent(cagr, 0.1)}")
  )

# ------------------------------------------------------------
# 10.  Plot — both average lines
# ------------------------------------------------------------
ggplot(plot_df, aes(date, value_pct, fill = fill_flag)) +
  geom_col() +
  geom_text(aes(y = text_y, label = label), colour = "white", size = 7) +
  geom_hline(
    data = cagr_tbl_both,
    aes(yintercept = cagr, colour = period),
    linewidth = 1,
    show.legend = FALSE
  ) +
  geom_text(
    data = cagr_tbl_both,
    aes(
      x = max(plot_df$date) + 15,
      y = cagr,
      label = label_text,
      colour = period
    ),
    hjust = 1,
    vjust = if_else(cagr_tbl_both$period == "2023-24", -0.4, 1.2),
    size = 5,
    inherit.aes = FALSE,
    show.legend = FALSE
  ) +
  scale_fill_manual(
    values = c(normal = bar_col, highlight = highlight_col),
    guide = "none"
  ) +
  scale_colour_manual(
    values = c("2023-24" = trend_col, "2025" = trend_col_2025),
    guide = "none"
  ) +
  scale_x_date(breaks = dates, date_labels = "%b\n%Y") +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.5),
    expand = expansion(mult = c(0, .05))
  ) +
  facet_wrap(~series, ncol = 2) +
  labs(
    title = title_g1_overview,
    subtitle = "Quarterly growth annualized. Red line is 2023-24 average; blue line is 2025 average.",
    caption = "Source: BEA NIPA Tables 1.4.1. Chart: Mike Konczal",
    x = NULL,
    y = NULL
  ) +
  theme_esp() +
  theme(
    strip.text = element_text(size = 18),
    strip.background = element_blank(),
    panel.border = element_blank(),
    panel.grid.major.y = element_line(
      colour = "grey80",
      linetype = "dotted",
      linewidth = 0.3
    ),
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(vjust = 0.5),
    plot.title.position = "plot"
  )

ggsave(
  "graphics/g1_overview_two_avg.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)

# ------------------------------------------------------------
# 11.  Year-over-year growth, Real GDP (left) + Final Sales (right)
# ------------------------------------------------------------
yoy_both <- bind_rows(
  nipa %>%
    filter(table_id == "T10106", line_no == 1) %>%
    select(date, value) %>%
    arrange(date) %>%
    mutate(
      yoy = value / lag(value, 4) - 1,
      series = "Real Gross Domestic Product"
    ),
  nipa %>%
    filter(table_id == "T10403", line_no == 8) %>%
    select(date, value) %>%
    arrange(date) %>%
    mutate(
      yoy = value / lag(value, 4) - 1,
      series = "Final Sales to Private Domestic Purchasers"
    )
) %>%
  filter(year(date) >= 2022) %>%
  mutate(
    series = factor(
      series,
      levels = c(
        "Real Gross Domestic Product",
        "Final Sales to Private Domestic Purchasers"
      )
    )
  )

q4_dots <- yoy_both %>%
  filter(month(date) == 12, year(date) %in% c(2023, 2024, 2025), !is.na(yoy))

yoy_dates <- date_breaks_n(n = 2, yoy_both$date)

ggplot(yoy_both, aes(date, yoy)) +
  geom_line(colour = bar_col, linewidth = 1.2) +
  geom_point(data = q4_dots, colour = highlight_col, size = 4) +
  geom_text(
    data = q4_dots,
    aes(label = percent(yoy, accuracy = 0.1)),
    vjust = -0.9,
    size = 5,
    colour = highlight_col,
    fontface = "bold"
  ) +
  facet_wrap(~series, ncol = 2) +
  scale_x_date(breaks = yoy_dates, date_labels = "%b\n%Y") +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.1),
    expand = expansion(mult = c(0.05, 0.12))
  ) +
  labs(
    title = "Real Growth Values Slowed in 2025",
    subtitle = "Percent change from same quarter one year earlier. Q4 values highlighted.",
    caption = "Source: BEA NIPA Tables 1.1.6, 1.4.3. Chart: Mike Konczal",
    x = NULL,
    y = NULL
  ) +
  theme_esp() +
  theme(
    strip.text = element_text(size = 18),
    strip.background = element_blank(),
    panel.border = element_blank(),
    panel.grid.major.y = element_line(
      colour = "grey80",
      linetype = "dotted",
      linewidth = 0.3
    ),
    panel.grid.minor = element_blank(),
    axis.text.x = element_text(vjust = 0.5),
    plot.title.position = "plot"
  )

ggsave(
  "graphics/g1_yoy_gdp.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)
