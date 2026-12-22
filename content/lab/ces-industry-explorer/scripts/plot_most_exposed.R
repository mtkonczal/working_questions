#!/usr/bin/env Rscript
# content/lab/ces-industry-explorer/scripts/plot_most_exposed.R
# Companion Substack publication graphic reading the exact frozen ces_explorer.json.
# Plots CES payroll growth vs. hourly earnings growth, muting all background
# industries while highlighting and naming the most AI-exposed industries
# (or a custom list of CES industry codes).
#
# Usage:
#   Rscript content/lab/ces-industry-explorer/scripts/plot_most_exposed.R
#   Rscript content/lab/ces-industry-explorer/scripts/plot_most_exposed.R \
#     --top 15 --metric pca --level diff --window 12 \
#     --out content/lab/ces-industry-explorer/output/most_exposed_jobs_wages.png
#   Rscript content/lab/ces-industry-explorer/scripts/plot_most_exposed.R \
#     --window chatgpt --level diff --top 15
#   Rscript content/lab/ces-industry-explorer/scripts/plot_most_exposed.R \
#     --codes 60561400,50518000,50513200,60541500 --title "Selected AI-Exposed Industries"

suppressPackageStartupMessages({
  library(dplyr)
  library(ggplot2)
  library(ggrepel)
  library(grid)
  library(jsonlite)
  library(scales)
  library(showtext)
  library(sysfonts)
})

get_script_dir <- function() {
  cmd_args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", cmd_args, value = TRUE)
  if (length(file_arg) > 0) {
    return(dirname(normalizePath(sub("^--file=", "", file_arg[1]))))
  }
  normalizePath("content/lab/ces-industry-explorer/scripts", mustWork = FALSE)
}

# Concise, faithful editorial short names for long BLS CES titles
SHORT_NAMES <- c(
  "60561400" = "Business support services",
  "60561410" = "Document preparation",
  "60561420" = "Telephone call centers",
  "60561430" = "Business service centers",
  "60561440" = "Collection agencies",
  "50518000" = "Data processing & hosting",
  "55523200" = "Securities & commodity brokerage",
  "55523900" = "Funds, trusts & investment vehicles",
  "55523940" = "Portfolio management & advice",
  "50513200" = "Software publishers",
  "60541500" = "Computer systems design",
  "60541511" = "Custom computer programming",
  "60541512" = "Computer systems design",
  "60541519" = "Other computer services",
  "55524200" = "Insurance agencies & brokerages",
  "55524210" = "Insurance agencies & brokerages",
  "55524291" = "Claims adjusting",
  "60561500" = "Travel arrangement",
  "60561510" = "Travel agencies",
  "50519000" = "Web search portals & info",
  "55522200" = "Nondepository credit",
  "50513100" = "Book & newspaper publishers",
  "50513110" = "Newspaper publishers",
  "50513120" = "Periodical publishers",
  "60541200" = "Accounting & tax prep",
  "60541211" = "Offices of CPAs",
  "55522100" = "Depository credit (banking)",
  "55522300" = "Credit intermediation services",
  "55522320" = "Financial transactions processing",
  "55524100" = "Insurance carriers",
  "50516200" = "Streaming & social media",
  "60541800" = "Advertising & PR",
  "60541810" = "Advertising agencies",
  "60541820" = "PR agencies",
  "60541430" = "Graphic design services",
  "60561100" = "Office administrative services",
  "60541600" = "Management & tech consulting",
  "60541610" = "Management consulting",
  "41425000" = "Wholesale agents & brokers"
)

METRIC_META <- list(
  pca       = list(col = "s_pca",       label = "consensus AI exposure (4-measure PCA)"),
  aei       = list(col = "s_aei",       label = "Anthropic AEI observed exposure"),
  eloundou  = list(col = "s_eloundou",  label = "Eloundou et al. GPT beta"),
  msft      = list(col = "s_msft",      label = "Microsoft Copilot applicability"),
  felten_lm = list(col = "s_felten_lm", label = "Felten et al. LM-AIOE")
)

LEVEL_META <- list(
  diff = list(label = "4-digit",       filter_fn = function(d) dplyr::filter(d, in_diff)),
  `3d` = list(label = "3-digit",       filter_fn = function(d) dplyr::filter(d, in_3d)),
  leaf = list(label = "most detailed", filter_fn = function(d) dplyr::filter(d, in_leaf)),
  `2`  = list(label = "supersector",   filter_fn = function(d) dplyr::filter(d, lvl == 2L))
)

build_most_exposed_plot <- function(
  json_path  = NULL,
  level      = "diff",
  metric     = "pca",
  top_n      = 20L,
  window_arg = "12",
  codes      = NULL,
  hide_bg    = FALSE,
  title_txt  = NULL,
  sub_override = NULL,
  out_png    = NULL
) {
  lab_dir <- normalizePath(file.path(get_script_dir(), ".."), mustWork = FALSE)
  root    <- normalizePath(file.path(lab_dir, "../../.."), mustWork = TRUE)
  if (is.null(json_path) || !nzchar(json_path)) {
    json_path <- file.path(lab_dir, "data/ces_explorer.json")
  }
  if (!file.exists(json_path)) stop("JSON not found: ", json_path)

  if (!(level %in% names(LEVEL_META))) {
    stop("Unknown --level '", level, "'. Valid levels: ", paste(names(LEVEL_META), collapse = ", "))
  }
  m_info <- METRIC_META[[metric]]
  if (is.null(m_info)) {
    stop("Unknown --metric '", metric, "'. Valid metrics: ", paste(names(METRIC_META), collapse = ", "))
  }

  # Register Working Macro house fonts from public/site/fonts/
  font_dir <- file.path(root, "public/site/fonts")
  if (file.exists(file.path(font_dir, "newsreader.ttf"))) {
    sysfonts::font_add("Newsreader", regular = file.path(font_dir, "newsreader.ttf"), bold = file.path(font_dir, "newsreader.ttf"))
  }
  if (file.exists(file.path(font_dir, "jost-400.ttf"))) {
    sysfonts::font_add(
      "Jost",
      regular = file.path(font_dir, "jost-400.ttf"),
      bold    = file.path(font_dir, "jost-600.ttf")
    )
  }
  if (file.exists(file.path(font_dir, "jost-500.ttf"))) {
    sysfonts::font_add("JostMed", regular = file.path(font_dir, "jost-500.ttf"))
  }
  showtext::showtext_auto()
  showtext::showtext_opts(dpi = 200)

  payload <- jsonlite::fromJSON(json_path, simplifyDataFrame = TRUE)
  dates <- payload$dates
  end_i <- length(dates)

  win_str <- as.character(window_arg)
  if (win_str == "chatgpt") {
    base_i <- match("2022-11", dates)
    if (is.na(base_i)) stop("2022-11 not present in JSON dates.")
    window_m <- end_i - base_i
    win_title_phrase <- "Since November 2022"
    win_axis_prefix  <- sprintf("Cumulative (Nov 2022–%s)", format(as.Date(paste0(dates[end_i], "-01")), "%b %Y"))
    win_sub_prefix   <- "Cumulative payroll vs. hourly wage change (%, Nov 2022–Oct 2026)"
  } else {
    window_m <- suppressWarnings(as.integer(win_str))
    if (is.na(window_m) || window_m < 1L || end_i - window_m < 1L) {
      stop("Invalid --window '", window_arg, "'. Use positive integer months or 'chatgpt'.")
    }
    base_i <- end_i - window_m
    if (dates[base_i] == "2022-11") {
      win_title_phrase <- "Since November 2022"
      win_axis_prefix  <- sprintf("Cumulative (Nov 2022–%s)", format(as.Date(paste0(dates[end_i], "-01")), "%b %Y"))
      win_sub_prefix   <- sprintf("Cumulative payroll vs. hourly wage change (%%, %s–%s)",
                                  format(as.Date(paste0(dates[base_i], "-01")), "%b %Y"),
                                  format(as.Date(paste0(dates[end_i], "-01")), "%b %Y"))
    } else {
      win_title_phrase <- if (window_m == 12L) {
        "Over the Past Year"
      } else if (window_m == 24L) {
        "Over the Past Two Years"
      } else if (window_m == 6L) {
        "Over the Past Six Months"
      } else {
        sprintf("Over the Past %d Months", window_m)
      }
      win_axis_prefix <- sprintf("%d-month", window_m)
      win_sub_prefix  <- sprintf("%d-month payroll vs. hourly wage change (%%)", window_m)
    }
  }

  end_ym  <- dates[end_i]
  base_ym <- dates[base_i]
  fmt_ym <- function(ym) format(as.Date(paste0(ym, "-01")), "%b %Y")
  if (win_str == "chatgpt") {
    win_sub_prefix <- sprintf("Cumulative payroll vs. hourly wage change (%%, %s–%s)", fmt_ym(base_ym), fmt_ym(end_ym))
  }

  tp_emp <- unlist(payload$ts$emp[["05000000"]])
  tp_ahe <- unlist(payload$ts$ahe[["05000000"]])
  tp_ahe_chg <- 100 * (tp_ahe[end_i] / tp_ahe[base_i] - 1)

  all_items <- tibble::as_tibble(payload$items)
  tab_items <- LEVEL_META[[level]]$filter_fn(all_items)
  lvl_lbl <- LEVEL_META[[level]]$label
  m_col <- m_info$col

  # Allow --codes to pick across all 546 wage-bearing industries (including off-tab 5-/6-digit series)
  if (!is.null(codes) && length(codes) > 0L) {
    unknown <- setdiff(codes, all_items$code)
    if (length(unknown) > 0L) {
      stop("Unknown --codes not found in ces_explorer.json: ", paste(unknown, collapse = ", "))
    }
    off_tab <- all_items |> dplyr::filter(code %in% setdiff(codes, tab_items$code))
    items <- dplyr::bind_rows(tab_items, off_tab)
  } else {
    items <- tab_items
  }

  df <- items |>
    dplyr::rowwise() |>
    dplyr::mutate(
      emp_end  = payload$ts$emp[[code]][end_i],
      emp_base = payload$ts$emp[[code]][base_i],
      ahe_end  = payload$ts$ahe[[code]][end_i],
      ahe_base = payload$ts$ahe[[code]][base_i]
    ) |>
    dplyr::ungroup() |>
    dplyr::filter(!is.na(emp_end), !is.na(emp_base), emp_base > 0, !is.na(ahe_end), !is.na(ahe_base), ahe_base > 0) |>
    dplyr::mutate(
      emp_chg_pct = 100 * (emp_end / emp_base - 1),
      ahe_chg_pct = 100 * (ahe_end / ahe_base - 1),
      score       = .data[[m_col]],
      label       = ifelse(code %in% names(SHORT_NAMES), unname(SHORT_NAMES[code]), name)
    )

  if (!is.null(codes) && length(codes) > 0L) {
    df <- df |> dplyr::mutate(is_hi = code %in% codes)
    if (sum(df$is_hi) == 0L) stop("No industries matched --codes.")
    cut_note <- sprintf("%d selected industries", sum(df$is_hi))
  } else {
    ranked <- df |>
      dplyr::filter(!is.na(score)) |>
      dplyr::arrange(desc(score), desc(emp_end))
    k <- min(as.integer(top_n), nrow(ranked))
    if (is.na(k) || k < 1L) stop("Invalid --top value.")
    hi_codes <- ranked$code[seq_len(k)]
    df <- df |> dplyr::mutate(is_hi = code %in% hi_codes)
    cut_note <- sprintf("top %d %s industries by %s", k, lvl_lbl, m_info$label)
  }

  # Color highlighted bubbles by job direction (System 2: Deep Teal vs. Burnt Amber)
  df <- df |>
    dplyr::mutate(
      group = dplyr::case_when(
        !is_hi ~ "Other industries",
        emp_chg_pct < 0 ~ "Lost jobs",
        TRUE ~ "Added jobs"
      )
    )

  hi_df <- df |> dplyr::filter(is_hi)
  bg_df <- df |> dplyr::filter(!is_hi)

  x_lo <- min(if (window_m >= 36L) -20 else -9, floor(min(hi_df$emp_chg_pct) - 1.5))
  x_hi <- max(if (window_m >= 36L) 20 else 6.5, ceiling(max(hi_df$emp_chg_pct) + 2))
  y_lo <- min(-2.5, floor(min(hi_df$ahe_chg_pct) - (if (window_m >= 36L) 5 else 2)))
  y_hi <- max(if (window_m >= 36L) 32 else 11.5, ceiling(max(hi_df$ahe_chg_pct) + (if (window_m >= 36L) 6 else 2.2)))

  bg_vis <- if (isTRUE(hide_bg)) {
    bg_df[0, ]
  } else {
    bg_df |>
      dplyr::filter(emp_chg_pct >= x_lo, emp_chg_pct <= x_hi, ahe_chg_pct >= y_lo, ahe_chg_pct <= y_hi)
  }
  n_bg_clipped <- if (isTRUE(hide_bg)) 0L else (nrow(bg_df) - nrow(bg_vis))

  n_lost_hi <- sum(hi_df$emp_chg_pct < 0)
  n_gain_hi <- nrow(hi_df) - n_lost_hi
  net_k_hi  <- sum(hi_df$emp_end - hi_df$emp_base)
  net_pct_hi <- 100 * (sum(hi_df$emp_end) / sum(hi_df$emp_base) - 1)
  net_pct_bg <- if (nrow(bg_df) > 0L) 100 * (sum(bg_df$emp_end) / sum(bg_df$emp_base) - 1) else NA_real_

  fmt_k_abs <- function(k) format(round(abs(k)) * 1000, big.mark = ",", trim = TRUE, scientific = FALSE)

  if (is.null(title_txt) || !nzchar(title_txt)) {
    title_txt <- if (is.null(codes)) {
      if (net_k_hi < 0 && !is.na(net_pct_bg) && net_pct_bg > 0) {
        sprintf("The %d Most AI-Exposed Industries Lost Jobs %s as Others Grew", nrow(hi_df), win_title_phrase)
      } else {
        sprintf("%d of the %d Most AI-Exposed Industries Had Fewer Jobs %s", n_lost_hi, nrow(hi_df), win_title_phrase)
      }
    } else {
      sprintf("Jobs and Hourly Pay in %d AI-Exposed Industries %s", nrow(hi_df), win_title_phrase)
    }
  }

  sub_txt <- if (!is.null(sub_override) && nzchar(sub_override)) {
    sub_override
  } else if (is.null(codes)) {
    sprintf(
      "%d shrank and %d grew, a net %s of %s (%+.1f%%); other %s industries grew %+.1f%%. %s change in jobs and average hourly earnings, %s–%s.",
      n_lost_hi, n_gain_hi,
      ifelse(net_k_hi < 0, "loss", "gain"),
      fmt_k_abs(net_k_hi), net_pct_hi,
      lvl_lbl, net_pct_bg,
      win_axis_prefix, fmt_ym(base_ym), fmt_ym(end_ym)
    )
  } else {
    sprintf(
      "%d shrank and %d grew, a net %s of %s (%+.1f%%). %s change in jobs and average hourly earnings, %s–%s.",
      n_lost_hi, n_gain_hi,
      ifelse(net_k_hi < 0, "loss", "gain"),
      fmt_k_abs(net_k_hi), net_pct_hi,
      win_axis_prefix, fmt_ym(base_ym), fmt_ym(end_ym)
    )
  }
  title_txt <- paste(strwrap(title_txt, width = 68), collapse = "\n")
  sub_txt <- paste(strwrap(sub_txt, width = 126), collapse = "\n")
  clip_note <- if (n_bg_clipped > 0L) sprintf(" %d off-scale background industries omitted.", n_bg_clipped) else ""
  bg_note <- if (isTRUE(hide_bg)) "" else " Gray dots show other industries."
  # Canonical Working Macro PNG footer strips trailing "Mike Konczal." (placed on the right-aligned brand mark)
  cap_txt <- sprintf(
    "BLS CES (SA, %s–%s); %s via May 2025 OEWS. Bubble area = jobs.%s%s",
    fmt_ym(base_ym), fmt_ym(end_ym), m_info$label, bg_note, clip_note
  )
  cap_txt <- paste(strwrap(cap_txt, width = 112), collapse = "\n")

  pal <- c(
    "Lost jobs"  = "#d55e00",
    "Added jobs" = "#0f5c66"
  )

  x_step <- if ((x_hi - x_lo) > 30) 5 else 5
  y_step <- if ((y_hi - y_lo) > 25) 5 else 5
  x_lo <- floor(x_lo / x_step) * x_step
  x_hi <- ceiling(x_hi / x_step) * x_step
  y_lo <- floor(y_lo / y_step) * y_step
  y_hi <- ceiling(y_hi / y_step) * y_step

  y_top_title <- if (window_m == 12L) {
    "12-month hourly wage growth, all employees (%)"
  } else if (win_str == "chatgpt" || dates[base_i] == "2022-11") {
    sprintf("Cumulative hourly wage growth, Nov 2022–%s (%%)", fmt_ym(end_ym))
  } else {
    sprintf("%d-month hourly wage growth, all employees (%%)", window_m)
  }
  x_bot_title <- if (window_m == 12L) {
    "12-month job growth (%)"
  } else if (win_str == "chatgpt" || dates[base_i] == "2022-11") {
    sprintf("Cumulative job growth, Nov 2022–%s (%%)", fmt_ym(end_ym))
  } else {
    sprintf("%d-month job growth (%%)", window_m)
  }

  # Place Private-sector avg label below dashed line if an upper-left label sits near the left edge
  avg_below <- any(hi_df$emp_chg_pct < x_lo + (x_hi - x_lo) * 0.25 & hi_df$ahe_chg_pct > tp_ahe_chg & hi_df$ahe_chg_pct < tp_ahe_chg + 3.5)
  avg_y <- if (avg_below) tp_ahe_chg - (y_hi - y_lo) * 0.020 else tp_ahe_chg + (y_hi - y_lo) * 0.022
  avg_vj <- if (avg_below) 1 else 0

  set.seed(42)
  p <- ggplot() +
    geom_hline(yintercept = 0, color = "#8b95a0", linewidth = 0.5) +
    geom_hline(yintercept = tp_ahe_chg, color = "#16191d", linewidth = 0.75, linetype = "dashed") +
    geom_vline(xintercept = 0, color = "#16191d", linewidth = 0.9) +
    geom_point(
      data = bg_vis,
      aes(x = emp_chg_pct, y = ahe_chg_pct, size = emp_end),
      color = "#8b95a0", fill = "#8b95a0", alpha = 0.22, shape = 21, stroke = 0
    ) +
    geom_point(
      data = hi_df |> dplyr::arrange(desc(emp_end)),
      aes(x = emp_chg_pct, y = ahe_chg_pct, size = emp_end, fill = group),
      color = "#ffffff", alpha = 0.84, shape = 21, stroke = 0.8
    ) +
    ggrepel::geom_text_repel(
      data = hi_df,
      aes(x = emp_chg_pct, y = ahe_chg_pct, label = label),
      color = "#2b3436",
      family = "JostMed", fontface = "plain", size = 3.55, lineheight = 0.95,
      bg.color = "#ffffff", bg.r = 0.16,
      ylim = c(y_lo + (y_hi - y_lo) * 0.13, y_hi - (y_hi - y_lo) * 0.15),
      box.padding = 0.48, point.padding = 0.42, force = 3.4, force_pull = 0.35,
      max.overlaps = Inf, min.segment.length = 0.12,
      segment.color = "#8b95a0", segment.size = 0.38, segment.alpha = 0.9,
      seed = 42, show.legend = FALSE
    ) +
    annotate(
      "label",
      x = x_lo + (x_hi - x_lo) * 0.008, y = avg_y,
      label = sprintf("Private-sector avg (%+.1f%%)", tp_ahe_chg),
      hjust = 0, vjust = avg_vj, family = "Jost", fontface = "bold", size = 3.5,
      color = "#16191d", fill = "#ffffff", linewidth = 0, label.padding = unit(0.14, "lines")
    ) +
    annotate("text", x = x_lo + (x_hi - x_lo) * 0.008, y = y_hi - (y_hi - y_lo) * 0.015,
             label = "Fewer jobs\nFaster wage growth",
             hjust = 0, vjust = 1, family = "Jost", fontface = "bold", size = 4.1, lineheight = 1.12, color = "#16191d") +
    annotate("text", x = x_hi - (x_hi - x_lo) * 0.008, y = y_hi - (y_hi - y_lo) * 0.015,
             label = "More jobs\nFaster wage growth",
             hjust = 1, vjust = 1, family = "Jost", fontface = "bold", size = 4.1, lineheight = 1.12, color = "#16191d") +
    annotate("text", x = x_lo + (x_hi - x_lo) * 0.008, y = y_lo + (y_hi - y_lo) * 0.015,
             label = "Fewer jobs\nSlower wage growth",
             hjust = 0, vjust = 0, family = "Jost", fontface = "bold", size = 4.1, lineheight = 1.12, color = "#16191d") +
    annotate("text", x = x_hi - (x_hi - x_lo) * 0.008, y = y_lo + (y_hi - y_lo) * 0.015,
             label = "More jobs\nSlower wage growth",
             hjust = 1, vjust = 0, family = "Jost", fontface = "bold", size = 4.1, lineheight = 1.12, color = "#16191d") +
    scale_fill_manual(values = pal, name = NULL) +
    scale_size_area(max_size = 15, guide = "none") +
    scale_x_continuous(
      limits = c(x_lo, x_hi),
      breaks = scales::breaks_width(x_step),
      labels = function(x) ifelse(x > 0, paste0("+", x, "%"), paste0(x, "%")),
      expand = expansion(mult = c(0.01, 0.01))
    ) +
    scale_y_continuous(
      limits = c(y_lo, y_hi),
      breaks = scales::breaks_width(y_step),
      labels = function(y) ifelse(y > 0, paste0("+", y, "%"), paste0(y, "%")),
      expand = expansion(mult = c(0.02, 0.02))
    ) +
    guides(fill = guide_legend(override.aes = list(size = 4.2, alpha = 0.92, stroke = 0))) +
    labs(
      title    = title_txt,
      subtitle = sub_txt,
      x        = x_bot_title,
      y        = NULL,
      caption  = NULL
    ) +
    theme_minimal(base_family = "Jost", base_size = 13) +
    theme(
      plot.background      = element_rect(fill = "#ffffff", color = NA),
      panel.background     = element_rect(fill = "#ffffff", color = NA),
      panel.grid.major.y   = element_line(color = "#e6eeee", linewidth = 0.5),
      panel.grid.major.x   = element_blank(),
      panel.grid.minor     = element_blank(),
      axis.ticks.x         = element_line(color = "#4e5c5e", linewidth = 0.55),
      axis.ticks.length.x  = grid::unit(4, "pt"),
      axis.ticks.y         = element_blank(),
      plot.title           = element_text(family = "Newsreader", face = "plain", size = 26, color = "#16191d", lineheight = 1.1, margin = margin(b = 6)),
      plot.subtitle        = element_text(family = "Jost", size = 13.0, color = "#4e5c5e", lineheight = 1.25, margin = margin(b = 12)),
      plot.title.position  = "plot",
      legend.position      = "top",
      legend.justification = "left",
      legend.margin        = margin(t = 0, b = 22, l = 0, r = 0),
      legend.text          = element_text(family = "JostMed", size = 11.8, color = "#16191d"),
      axis.title.x         = element_text(family = "Jost", face = "bold", size = 11.8, color = "#16191d", margin = margin(t = 8)),
      axis.text            = element_text(family = "Jost", size = 10.6, color = "#4e5c5e"),
      plot.margin          = margin(t = 30, r = 42, b = 48, l = 42)
    )

  if (is.null(out_png) || !nzchar(out_png)) {
    out_png <- file.path(lab_dir, "output", sprintf("most_exposed_jobs_wages_%s.png", end_ym))
  }
  dir.create(dirname(out_png), recursive = TRUE, showWarnings = FALSE)
  # Canonical Working Macro 2x retina PNG: 1200px logical width (2400x1420 @ 200 dpi)
  fig_w <- 12.0
  fig_h <- 7.1
  ragg::agg_png(out_png, width = fig_w, height = fig_h, units = "in", res = 200, background = "#ffffff")
  grid::grid.newpage()
  g <- ggplotGrob(p)
  grid::grid.draw(g)

  # Horizontal top-left Y-axis title matching the interactive SVG / png-export.js layout
  pad_npc <- 42 / (fig_w * 72)
  panel_rows <- g$layout[g$layout$name == "panel", ]
  panel_top_npc <- 1 - grid::convertHeight(sum(g$heights[seq_len(panel_rows$t - 1L)]), "npc", valueOnly = TRUE)
  grid::grid.text(
    y_top_title,
    x = grid::unit(pad_npc, "npc"),
    y = grid::unit(panel_top_npc + 0.026, "npc"),
    just = c("left", "bottom"),
    gp = grid::gpar(fontfamily = "Jost", fontface = "bold", fontsize = 11.8, col = "#16191d")
  )

  # Canonical Working Macro footer (matching public/site/png-export.js):
  # 1px #d2dfe0 rule, left-aligned source caption, right-aligned "Mike Konczal | workingmacro.org" mark
  rule_y <- 0.072
  text_y <- 0.047
  grid::grid.lines(
    x = grid::unit(c(pad_npc, 1 - pad_npc), "npc"),
    y = grid::unit(c(rule_y, rule_y), "npc"),
    gp = grid::gpar(col = "#d2dfe0", lwd = 1)
  )
  cap_lines <- strsplit(cap_txt, "\n", fixed = TRUE)[[1]]
  for (i in seq_along(cap_lines)) {
    grid::grid.text(
      cap_lines[i],
      x = grid::unit(pad_npc, "npc"),
      y = grid::unit(text_y - (i - 1) * 0.023, "npc"),
      just = c("left", "top"),
      gp = grid::gpar(fontfamily = "Jost", fontsize = 10.2, col = "#4e5c5e")
    )
  }
  site_grob <- grid::textGrob(
    "workingmacro.org",
    x = grid::unit(1 - pad_npc, "npc"),
    y = grid::unit(text_y, "npc"),
    just = c("right", "top"),
    gp = grid::gpar(fontfamily = "JostMed", fontsize = 10.6, col = "#0f5c66")
  )
  site_w_in <- grid::convertWidth(grid::grobWidth(site_grob), "inches", valueOnly = TRUE)
  gap_in    <- 0.09
  pipe_x_in <- fig_w * (1 - pad_npc) - site_w_in - gap_in
  grid::grid.draw(site_grob)
  grid::grid.lines(
    x = grid::unit(c(pipe_x_in, pipe_x_in), "inches"),
    y = grid::unit(c(text_y + 0.002, text_y - 0.022), "npc"),
    gp = grid::gpar(col = "#b2c2c4", lwd = 1.1)
  )
  grid::grid.text(
    "Mike Konczal",
    x = grid::unit(pipe_x_in - gap_in, "inches"),
    y = grid::unit(text_y + 0.001, "npc"),
    just = c("right", "top"),
    gp = grid::gpar(fontfamily = "Newsreader", fontsize = 11.8, col = "#16191d")
  )
  grDevices::dev.off()
  message(sprintf("Rendered %s (%d highlighted of %d industries, %d background omitted, %s–%s)",
                  out_png, nrow(hi_df), nrow(df), n_bg_clipped, base_ym, end_ym))
  invisible(list(path = out_png, data = hi_df))
}

if (sys.nframe() == 0) {
  args <- commandArgs(trailingOnly = TRUE)
  get_opt <- function(flag, default = NULL) {
    idx <- which(args == flag)
    if (length(idx) > 0L && length(args) >= idx[1L] + 1L) args[idx[1L] + 1L] else default
  }
  codes_raw <- get_opt("--codes", NULL)
  codes_vec <- if (!is.null(codes_raw) && nzchar(codes_raw)) trimws(strsplit(codes_raw, ",")[[1]]) else NULL
  build_most_exposed_plot(
    json_path    = get_opt("--json", NULL),
    level        = get_opt("--level", "diff"),
    metric       = get_opt("--metric", "pca"),
    top_n        = as.integer(get_opt("--top", "20")),
    window_arg   = get_opt("--window", "12"),
    codes        = codes_vec,
    hide_bg      = "--no-bg" %in% args,
    title_txt    = get_opt("--title", NULL),
    sub_override = get_opt("--subtitle", NULL),
    out_png      = get_opt("--out", NULL)
  )
}
