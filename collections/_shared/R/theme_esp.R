# Working Questions shared R palette and ggplot theme (System 2: Deep Teal & Amber, accessibility-first).
library(ggplot2)
library(grid)

wq_colors <- c(
  "Deep Teal" = "#0f5c66",
  "Burnt Amber" = "#d55e00",
  "Marigold" = "#e0a81e",
  "Sky Steel" = "#2f7eb2",
  "Deep Violet" = "#7c4d8b",
  "Pewter Gray" = "#8b95a0"
)

# Backwards-compatible alias used by legacy R chart scripts
esp_colors <- c(
  "Warm Navy" = "#0f5c66",
  "Warm Red" = "#d55e00",
  "Soft Green" = "#2f7eb2"
)

scale_color_esp <- function(...) {
  scale_color_manual(values = esp_colors, ...)
}

scale_fill_esp <- function(...) {
  scale_fill_manual(values = esp_colors, ...)
}

theme_esp <- function(base_size = 12) {
  theme_minimal(base_size = base_size, base_family = "sans") +
    theme(
      plot.background = element_rect(fill = "#ffffff", color = NA),
      panel.background = element_rect(fill = "#ffffff", color = NA),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "#dde3ea", linewidth = 0.4),
      plot.title.position = "plot",
      plot.title = element_text(face = "bold", color = "#16191d"),
      plot.subtitle = element_text(color = "#4e5c5e"),
      plot.caption = element_text(color = "#4e5c5e"),
      axis.title = element_blank(),
      axis.text = element_text(color = "#16191d"),
      legend.title = element_blank(),
      legend.background = element_rect(fill = "#ffffff", color = NA),
      legend.key = element_rect(fill = "#ffffff", color = NA),
      strip.background = element_rect(fill = "#f2f6f6", color = NA),
      strip.text = element_text(face = "bold", color = "#16191d")
    )
}
