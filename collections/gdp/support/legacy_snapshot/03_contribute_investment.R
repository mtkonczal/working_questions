# ------------------------------------------------------------
# 1.  Prep the data
# ------------------------------------------------------------
big_cut <- 0.001   # label if |contribution| ≥ 0.1 pp

title_3 <- "Investments Broken Down"

contr_gdp <- nipa %>% 
  filter(table_id == "T10102",
         line_no  %in% c(9, 13, 14)) %>% 
  mutate(value = value / 100,
         series_label = case_when(
           line_no == 9  ~ "Non-residential",
           line_no == 13 ~ "Residential",
           line_no == 14 ~ "Inventories"
         ),
         series_label = factor(series_label,
                               levels = c("Non-residential",
                                          "Residential",
                                          "Inventories")),
         big_lbl = if_else(abs(value) >= big_cut,
                           100*round(value, digits = 3), NA))

break_dates <- generate_dates(contr_gdp$date, 6)
# ------------------------------------------------------------
# 2.  Plot
# ------------------------------------------------------------
contr_gdp %>% 
  filter(year(date) >= 2023) %>% 
  ggplot(aes(date, value, fill = series_label)) +
  geom_col() +
  geom_hline(yintercept = 0, linewidth = 0.4, colour = "grey40") +
  geom_text(aes(label = big_lbl),
            position = position_stack(vjust = 0.5),
            na.rm    = TRUE,
            size     = 4.5, fontface = "bold",
            colour   = "white") +
  scale_fill_manual(values = c("Non-residential" = "#1f78b4",
                               "Residential"     = "#ff9f1c",
                               "Inventories"     = "#2ca02c"),
                    guide = "none") +
  scale_y_continuous(labels = percent_format(accuracy = 0.1),
                     expand = expansion(mult = c(0, .05))) +
  scale_x_date(breaks = break_dates, date_labels = "%b\n%Y") +
  labs(title    = title_3,
       subtitle = "Quarterly contribution to real GDP growth (annual rate), components of Gross private domestic investment.",
       caption  = "Source: BEA NIPA Table 1.1.2. Mike Konczal",
       x = NULL, y = NULL) +
  theme_esp() +
  theme(strip.text = element_text(size = 20)) +
  facet_wrap(~series_label)

ggsave("graphics/g2a_investment_components.png", dpi="retina", width = 12, height=6.75, units = "in")
