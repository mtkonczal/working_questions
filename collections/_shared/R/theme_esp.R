# theme_esp and ESP palette. Copied verbatim from legacy graphic_scripts.R lines 14-49
# (working-tree copy, sha256 f13a2261...). See jobs/PROVENANCE.md.
library(ggplot2)
library(grid)
# 2. ESP color palette
esp_colors <- c(
  "Warm Navy" = "#2c3254",
  "Warm Red" = "#ff8361",
  "Soft Green" = "#70ad8f"
)

# 3. Discrete color scale
scale_color_esp <- function(...) {
  scale_color_manual(values = esp_colors, ...)
}

scale_fill_esp <- function(...) {
  scale_fill_manual(values = esp_colors, ...)
}

theme_esp <- function(base_size = 12) {
  theme_minimal(base_size = base_size, base_family = "sans") +
    theme(
      plot.background = element_rect(fill = "#f4f2e4", color = NA),
      panel.background = element_rect(fill = "#f4f2e4", color = NA),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(color = "grey85", linewidth = 0.4),
      plot.title.position = "plot",
      plot.title = element_text(face = "bold", color = "#2c3254"),
      plot.subtitle = element_text(color = "#2c3254"),
      plot.caption = element_text(color = "grey35"),
      axis.title = element_blank(),
      axis.text = element_text(color = "#2c3254"),
      legend.title = element_blank(),
      legend.background = element_rect(fill = "#f4f2e4", color = NA),
      legend.key = element_rect(fill = "#f4f2e4", color = NA),
      strip.background = element_rect(fill = "#e8e4d3", color = NA),
      strip.text = element_text(face = "bold", color = "#2c3254")
    )
}
