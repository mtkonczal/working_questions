# ------------------------------------------------------------
# 1.  Prep the data  (lines 2, 7, 15, 22)
# ------------------------------------------------------------
big_cut <- 0.003 # label if |contribution| ≥ 0.1 pp

contr_gdp <- nipa %>%
  filter(table_id == "T10102", line_no %in% c(2, 7, 15, 22)) %>%
  mutate(
    value = value / 100, # proportions
    series_label = case_when(
      line_no == 2 ~ "Consumption",
      line_no == 7 ~ "Investment",
      line_no == 15 ~ "Net exports",
      line_no == 22 ~ "Government"
    ),
    series_label = factor(
      series_label,
      levels = c("Consumption", "Investment", "Net exports", "Government")
    ),
    big_lbl = if_else(
      abs(value) >= big_cut, # number, no “%”
      number(value * 100, accuracy = 0.1),
      NA_character_
    )
  )

# ------------------------------------------------------------
# 2.  Plot
# ------------------------------------------------------------
dates <- date_breaks_n(n = 2, contr_gdp$date)

contr_gdp %>%
  filter(year(date) >= 2023) %>%
  ggplot(aes(date, value, fill = series_label)) +
  geom_col() +
  geom_hline(yintercept = 0, linewidth = 0.4, colour = "grey40") +
  geom_text(
    aes(label = big_lbl),
    position = position_stack(vjust = 0.5),
    na.rm = TRUE,
    size = 5,
    fontface = "bold",
    colour = "white"
  ) +
  scale_fill_viridis_d(option = "turbo", name = NULL) +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.1),
    expand = expansion(mult = c(0, .05))
  ) +
  scale_x_date(breaks = dates, date_labels = "%b\n%Y") +
  labs(
    title = g2_title_components,
    subtitle = "Components of real GDP growth by contribution, quarterly change annualised.",
    caption = "Source: BEA NIPA Table 1.1.2 · Mike Konczal",
    x = NULL,
    y = NULL
  ) +
  theme_esp() +
  facet_wrap(~series_label) +
  theme(strip.text = element_text(size = 22))

ggsave(
  "graphics/g2_components.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)

# ------------------------------------------------------------
# 3.  Annualized growth from quantity indexes (NIPA Table 1.1.3)
# ------------------------------------------------------------
# end_date defaults to the latest quarter in the data; override if needed:
# end_date <- as.Date("2025-09-01")
end_date   <- max(nipa$date[nipa$table_id == "T10103"])
start_date <- end_date %m-% years(1)

ann_line_nos <- c(2, 3, 6, 7, 8, 16, 17, 18, 19, 22)

ann_label_map <- c(
  "2"  = "Total Consumption",
  "3"  = "Goods",
  "6"  = "Services",
  "7"  = "Total Investment",
  "8"  = "Fixed Investment",
  "16" = "Exports",
  "17" = "Imports",
  "18" = "Total Government",
  "19" = "Federal",
  "22" = "State & Local"
)

ann_group_map <- c(
  "2"  = "Consumption",
  "3"  = "Consumption",
  "6"  = "Consumption",
  "7"  = "Investment",
  "8"  = "Investment",
  "16" = "Net Exports",
  "17" = "Net Exports",
  "18" = "Government",
  "19" = "Government",
  "22" = "Government"
)

ann_colours <- c(
  Consumption   = "#2d1b69",
  Investment    = "#00c9b1",
  "Net Exports" = "#f0b429",
  Government    = "#7b0d1e"
)

# Bottom-to-top order so the first item appears at the top after coord_flip
ann_bar_order <- c(
  "State & Local", "Federal", "Total Government",
  "Imports", "Exports",
  "Fixed Investment", "Total Investment",
  "Services", "Goods", "Total Consumption"
)

ann_df <- nipa %>%
  filter(table_id == "T10103", line_no %in% ann_line_nos) %>%
  group_by(line_no) %>%
  summarise(
    start_val = value[date == start_date],
    end_val   = value[date == end_date],
    .groups   = "drop"
  ) %>%
  mutate(
    bar_label = ann_label_map[as.character(line_no)],
    group     = ann_group_map[as.character(line_no)],
    growth    = end_val / start_val - 1,
    bar_label = factor(bar_label, levels = ann_bar_order)
  )

# Group section labels: x positions are row midpoints (1 = bottom = State & Local)
grp_labels_ann <- tibble(
  x_pos = c(9, 6.5, 4.5, 2),
  label = c("Consumption", "Investment", "Net Exports", "Government")
)

start_lbl <- format(start_date, "%b %Y")
end_lbl   <- format(end_date,   "%b %Y")

ann_df %>%
  ggplot(aes(x = bar_label, y = growth, fill = group)) +
  geom_col(width = 0.7) +
  geom_hline(yintercept = 0, linewidth = 0.5, colour = "grey40") +
  geom_text(
    aes(
      label = percent(growth, accuracy = 0.1),
      hjust = if_else(growth >= 0, -0.15, 1.15)
    ),
    size = 4.5, fontface = "bold"
  ) +
  annotate(
    "text",
    x     = grp_labels_ann$x_pos,
    y     = 0.058,
    label = grp_labels_ann$label,
    hjust = 0, size = 4.5, fontface = "bold"
  ) +
  scale_fill_manual(values = ann_colours, guide = "none") +
  scale_y_continuous(
    labels = percent_format(accuracy = 0.1),
    breaks = seq(-0.04, 0.04, by = 0.02),
    limits = c(-0.05, 0.05)
  ) +
  coord_flip(clip = "off") +
  labs(
    title    = glue("Annualized Growth Rates: {start_lbl} to {end_lbl}"),
    subtitle = "Year-over-year change from NIPA Table 1.1.3 Quantity Indexes (4 quarters).",
    caption  = "Source: BEA NIPA Table 1.1.3 · Manual Calculation",
    x = NULL, y = NULL
  ) +
  theme_esp() +
  theme(
    plot.title.position = "plot",
    plot.margin         = margin(t = 10, r = 90, b = 10, l = 10),
    panel.grid.major.y  = element_blank(),
    panel.grid.major.x  = element_line(colour = "grey80", linetype = "dotted", linewidth = 0.3)
  )

ggsave(
  "graphics/g2_annualized_growth.png",
  dpi = "retina",
  width = 12,
  height = 6.75,
  units = "in"
)
