# --- Libraries ---
library(tidyverse)
library(govMacroTools)
library(lubridate)
library(gt)
library(readr)
library(webshot2)

chart_title <- "Durable Goods Seeing a Supply Shock"


cc <- inner_join(nipa %>%
  filter(table_id == "T20303",
         series_code == "DDURRA") %>%
  select(date, goods_quantity = value),
  nipa %>%
  filter(table_id == "T20304",
         series_code == "DDURRG") %>%
  select(date, goods_price = value),
  by = "date"
)

# Pivot longer for ggplot
cc_long <- cc %>%
  pivot_longer(cols = -date,
               names_to = c("type", "measure"),
               names_pattern = "(.*)_(quantity|price)") %>%
  pivot_wider(names_from = measure, values_from = value) %>%
  mutate(type = str_to_title(type),
         type = "Durable Goods")  # Capitalize for nice facet labels

library(ggrepel)

# Define ESP navy if not already defined
esp_navy <- "#0A2F5A"

# Identify label dates
label_dates <- cc_long %>%
  filter(year(date) >= 2023) %>%
  pull(date) %>%
  unique() %>%
  sort()

label_dates <- c(label_dates[1], tail(label_dates, 4))

# Updated plot
cc_long %>%
  filter(year(date) >= 2023) %>%
  mutate(
    date_label = if_else(date %in% label_dates, format(date, '%b\n%Y'), NA)
  ) %>%
  ggplot(aes(x = quantity, y = price)) +
  theme_esp() +
  geom_path(size = 1.2, color = esp_navy) +
  geom_point(size = 4, shape = 21, stroke = 1.2, fill = "white", color = esp_navy) +
  geom_text_repel(
    aes(label = date_label),
    na.rm = TRUE,
    size = 4,
    color = esp_navy,
    family = "sans",
    force = 5,
    max.overlaps = Inf,
    max.iter = 3000,
    box.padding = 0.5,
    point.padding = 0.4,
    segment.color = esp_navy,
    nudge_y = 0.75
  ) +
  facet_wrap(~type, ncol = 1, scales = "free") +
  labs(
    x = "Quantity (Real Index)",
    y = "Price Index",
    title = chart_title,
    subtitle = "Quantity versus Price for Supply and Demand Changes",
    caption = "BEA, NIPA Table 2.3.3 and 2.3.4. 2017 = 100. Mike Konczal."
  ) +
  theme(
    axis.title.x = element_text(size = 16, face = "bold", margin = margin(t = 10)),
    axis.title.y = element_text(size = 16, face = "bold", margin = margin(r = 10)),
    strip.text = element_text(size = 16, face = "bold"),
    plot.title.position = "plot"
  )

# Save
ggsave("graphics/g6_supply_demand.png", dpi = "retina", width = 12, height = 6.75, units = "in")
