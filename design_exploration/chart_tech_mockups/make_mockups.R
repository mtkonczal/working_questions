# SYNTHETIC DATA. Random-walk "unemployment rates" for comparing three ways to
# build hover tooltips, date windows and PNG download. Not BLS data.
# Never reuse these numbers in production.
# Run from anywhere:  Rscript design_exploration/chart_tech_mockups/make_mockups.R

suppressPackageStartupMessages({
  library(tidyverse); library(ggiraph); library(plotly); library(htmlwidgets)
  library(htmltools); library(jsonlite)
})

args <- commandArgs(trailingOnly = FALSE)
f <- sub("^--file=", "", args[grepl("^--file=", args)])
out <- if (length(f) == 1) dirname(normalizePath(f)) else getwd()
source(file.path(out, "..", "..", "shared", "R", "theme_esp.R"))

set.seed(20261105)
dates <- seq(as.Date("2022-01-01"), as.Date("2026-09-01"), by = "month")
walk <- function(start, sd) round(pmax(start + cumsum(rnorm(length(dates), 0, sd)), 2.5), 1)
wide <- tibble(date = dates, overall = walk(3.6, 0.08), prime = walk(3.1, 0.07))
wide$overall[wide$date == as.Date("2025-10-01")] <- NA  # mimic the missing CPS month
wide$prime[wide$date == as.Date("2025-10-01")]   <- NA

NAVY <- "#2c3254"; GREEN <- "#70ad8f"
long <- wide |>
  pivot_longer(c(overall, prime), names_to = "series", values_to = "rate") |>
  mutate(series = recode(series, overall = "Overall", prime = "Prime-age (25-54)"))

# One tooltip per date listing both series, so hovering either shows both.
tips <- wide |>
  mutate(tip = sprintf("%s\nOverall: %s\nPrime-age: %s", format(date, "%B %Y"),
                       ifelse(is.na(overall), "No data", sprintf("%.1f%%", overall)),
                       ifelse(is.na(prime),   "No data", sprintf("%.1f%%", prime)))) |>
  select(date, tip)
long <- left_join(long, tips, by = "date")
last_date <- max(dates)

make_plot <- function(d, label, interactive = TRUE) {
  p <- ggplot(d, aes(date, rate, color = series, group = series)) +
    geom_hline(yintercept = 3.7, linetype = "dotted", color = "grey40") +
    geom_line(linewidth = 1.5, na.rm = TRUE) +
    scale_color_manual(values = c("Overall" = NAVY, "Prime-age (25-54)" = GREEN)) +
    scale_y_continuous(labels = \(x) paste0(x, "%"), limits = c(2.5, 5)) +
    scale_x_date(date_labels = "%b\n%Y", expand = expansion(mult = c(0.02, 0.04))) +
    labs(title = "Unemployment rate (SYNTHETIC DATA)",
         subtitle = paste0(label, ". Random walk, not BLS data."), x = NULL, y = NULL,
         caption = "Synthetic. Dotted line is an arbitrary 3.7% reference.") +
    theme_esp(base_size = 13) + theme(legend.position = "top")
  if (interactive) {
    p <- p + geom_point_interactive(
      data = filter(d, !is.na(rate)),
      aes(tooltip = tip, data_id = format(date)), size = 4, alpha = 0.01)
  }
  p
}

# ---- A: ggiraph. Pre-rendered windows (the SVG cannot re-window in the browser).
# Each window also gets a ggsave PNG: the exact ggplot image is the download.
windows <- list(
  list(id = "1y",   label = "1 Year",         start = seq(last_date, by = "-11 months", length.out = 2)[2]),
  list(id = "2025", label = "Since Jan 2025", start = as.Date("2025-01-01")),
  list(id = "max",  label = "Max",            start = min(dates))
)
for (y in 2022:2026) windows[[length(windows) + 1]] <- list(
  id = paste0("y", y), label = paste("Since", y), start = as.Date(paste0(y, "-01-01")))

dir.create(file.path(out, "png_a"), showWarnings = FALSE)
widgets <- lapply(windows, function(w) {
  d <- filter(long, date >= w$start)
  ggsave(file.path(out, "png_a", paste0("unemployment_", w$id, ".png")),
         make_plot(d, w$label, interactive = FALSE), width = 10, height = 5.5, dpi = 150)
  girafe(ggobj = make_plot(d, w$label), width_svg = 10, height_svg = 5.5,
    options = list(
      opts_tooltip(css = paste0("background:", NAVY, ";color:#fff;padding:8px 10px;",
        "border-radius:4px;font:13px sans-serif;white-space:pre;"), opacity = 1),
      opts_hover(css = "fill-opacity:1;stroke-width:2px;"),
      opts_toolbar(saveaspng = FALSE)))
})
btns <- lapply(windows[1:3], \(w) tags$button(w$label, `data-w` = w$id, class = "pre"))
sel  <- tags$select(id = "yr", `aria-label` = "Start year",
  tags$option("Start year", value = ""),
  lapply(2022:2026, \(y) tags$option(y, value = paste0("y", y))))
panels <- Map(\(w, g) tags$div(class = "panel", id = paste0("p-", w$id),
                               style = if (w$id == "2025") "" else "display:none", g),
              windows, widgets)
page <- tagList(
  tags$head(tags$meta(charset = "utf-8"),
    tags$meta(name = "viewport", content = "width=device-width,initial-scale=1"),
    tags$title("A: ggiraph (SYNTHETIC)"),
    tags$style(HTML(paste0("body{margin:0;padding:24px 16px;background:#f4f2e4;color:", NAVY,
      ";font:15px/1.4 -apple-system,Helvetica,Arial,sans-serif}main{max-width:1000px;margin:0 auto}",
      "h1{font-size:22px;margin:0 0 4px}p{margin:0 0 12px;color:#555}",
      ".bar{display:flex;flex-wrap:wrap;gap:8px;margin:12px 0}",
      "button,select,.dl{font:600 14px inherit;padding:7px 12px;border:1px solid ", NAVY,
      ";background:#fff;color:", NAVY, ";border-radius:6px;cursor:pointer;text-decoration:none}",
      "button.on{background:", NAVY, ";color:#fff}button:focus-visible,select:focus-visible,.dl:focus-visible{outline:3px solid ", GREEN, "}",
      "small{color:#666}")))),
  tags$main(
    tags$h1("Mockup A: ggiraph (SYNTHETIC DATA)"),
    tags$p("One ggplot definition. Hover a month for date and values. Windows are pre-rendered in R."),
    tags$div(class = "bar", btns, sel,
             tags$a(class = "dl", id = "dl", href = "png_a/unemployment_2025.png",
                    download = "unemployment_2025.png", "Download PNG")),
    panels,
    tags$small("Download PNG is the exact ggplot image for the selected window. Dotted line is an arbitrary 3.7% reference.")),
  tags$script(HTML("
    function show(id){document.querySelectorAll('.panel').forEach(p=>p.style.display=(p.id==='p-'+id)?'':'none');
      document.querySelectorAll('button.pre').forEach(b=>b.classList.toggle('on',b.dataset.w===id));
      document.getElementById('yr').value = id.startsWith('y')&&id.length===5 ? id : '';
      var a=document.getElementById('dl'); a.href='png_a/unemployment_'+id+'.png'; a.download='unemployment_'+id+'.png';
      window.dispatchEvent(new Event('resize'));}
    document.querySelectorAll('button.pre').forEach(b=>b.onclick=()=>show(b.dataset.w));
    document.getElementById('yr').onchange=e=>{if(e.target.value)show(e.target.value)};
    show('2025');")))
save_html(page, file.path(out, "A_ggiraph.html"), libdir = "lib_a")

# ---- C: plotly::ggplotly. Built-in range buttons, range slider, camera PNG. ----
pc <- make_plot(long, "All months", interactive = FALSE) + aes(text = tip)
gc <- ggplotly(pc, tooltip = "text") |> plotly_build()
# ggplotly turns Date axes into numeric day counts, which breaks date range
# buttons. Convert trace x back to ISO dates and declare a date axis.
for (i in seq_along(gc$x$data)) {
  xi <- gc$x$data[[i]]$x
  if (is.numeric(xi)) gc$x$data[[i]]$x <- format(as.Date(xi, origin = "1970-01-01"))
}
gc <- gc |>
  layout(hovermode = "x unified",
    legend = list(orientation = "h", y = 1.12, title = list(text = "")),
    title = list(text = "Unemployment rate (SYNTHETIC DATA)<br><sup>All months. Random walk, not BLS data.</sup>",
                 x = 0.02, xanchor = "left"),
    xaxis = list(type = "date", tickformat = "%b %Y", tickmode = "auto",
      tickvals = NULL, ticktext = NULL, autorange = TRUE,
      rangeselector = list(buttons = list(
        list(count = 1, label = "1 Year", step = "year", stepmode = "backward"),
        list(count = 2, label = "2 Years", step = "year", stepmode = "backward"),
        list(step = "all", label = "Max"))),
      rangeslider = list(visible = TRUE, thickness = 0.06))) |>
  config(displaylogo = FALSE,
         modeBarButtonsToRemove = c("lasso2d", "select2d", "autoScale2d"),
         toImageButtonOptions = list(format = "png", filename = "unemployment_synthetic",
                                     width = 1500, height = 825, scale = 1))
saveWidget(gc, file.path(out, "C_plotly.html"), selfcontained = FALSE,
           libdir = "lib_c", title = "C: plotly (SYNTHETIC)")

# ---- B: data for the Observable Plot page (hand-written HTML). ----
writeLines(paste0("const DATA = ", toJSON(wide |> mutate(date = format(date)), na = "null"), ";"),
           file.path(out, "data_b.js"))
cat("Wrote A, C, data_b.js, png_a/ in", out, "\n")
