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
  "50518000" = "Data processing & hosting",
  "55523200" = "Securities & commodity brokerage",
  "50513200" = "Software publishers",
  "60541500" = "Computer systems design",
  "60541511" = "Custom computer programming",
  "60541512" = "Computer systems design services",
  "60541519" = "Other computer services",
  "55524200" = "Insurance agencies & brokerages",
  "60561500" = "Travel arrangement",
  "50519000" = "Web search portals & info",
  "55522200" = "Nondepository credit",
  "50513100" = "Newspaper, book & directory publishers",
  "60541200" = "Accounting & tax prep",
  "55522100" = "Depository credit (banking)",
  "55522300" = "Credit intermediation services",
  "55524100" = "Insurance carriers",
  "50516200" = "Streaming & social media",
  "55523900" = "Funds, trusts & financial vehicles",
  "60541800" = "Advertising & PR",
  "60561100" = "Office administrative services",
  "60541600" = "Management & tech consulting",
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
  json_path = NULL,
  level     = "diff",
  metric    = "pca",
  top_n     = 15L,
  window_arg = "12",
  codes     = NULL,
  title_txt = NULL,
  out_png   = NULL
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
  showtext::showtext_auto()
  showtext::showtext_opts(dpi = 300)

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

  items <- LEVEL_META[[level]]$filter_fn(tibble::as_tibble(payload$items))
  lvl_lbl <- LEVEL_META[[level]]$label
  m_col <- m_info$col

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
    unknown <- setdiff(codes, df$code)
    if (length(unknown) > 0L) {
      stop("Unknown --codes for level '", level, "': ", paste(unknown, collapse = ", "))
    }
    df <- df |> dplyr::mutate(is_hi = code %in% codes)
    if (sum(df$is_hi) == 0L) stop("No industries matched --codes.")
    cut_note <- sprintf("%d selected %s industries", sum(df$is_hi), lvl_lbl)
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

  df <- df |>
    dplyr::mutate(
      group = dplyr::case_when(
        !is_hi ~ "Other industries",
        ahe_chg_pct >= tp_ahe_chg ~ "Faster wage growth than private avg",
        TRUE ~ "Slower wage growth than private avg"
      )
    )

  hi_df <- df |> dplyr::filter(is_hi)
  bg_df <- df |> dplyr::filter(!is_hi)

  x_lo <- min(if (window_m >= 36L) -20 else -10, floor(min(hi_df$emp_chg_pct) - 2))
  x_hi <- max(if (window_m >= 36L) 20 else 8, ceiling(max(hi_df$emp_chg_pct) + 3))
  y_lo <- min(-3, floor(min(hi_df$ahe_chg_pct) - (if (window_m >= 36L) 5 else 2.5)))
  y_hi <- max(if (window_m >= 36L) 32 else 12, ceiling(max(hi_df$ahe_chg_pct) + (if (window_m >= 36L) 6 else 2.5)))

  bg_vis <- bg_df |>
    dplyr::filter(emp_chg_pct >= x_lo, emp_chg_pct <= x_hi, ahe_chg_pct >= y_lo, ahe_chg_pct <= y_hi)
  n_bg_clipped <- nrow(bg_df) - nrow(bg_vis)

  n_lost_hi <- sum(hi_df$emp_chg_pct < 0)
  n_lost_bg <- sum(bg_df$emp_chg_pct < 0)
  pct_lost_bg <- if (nrow(bg_df) > 0L) round(100 * n_lost_bg / nrow(bg_df)) else 0L

  if (is.null(title_txt) || !nzchar(title_txt)) {
    title_txt <- if (is.null(codes)) {
      sprintf("%d of the %d Most AI-Exposed Industries Had Fewer Jobs %s", n_lost_hi, nrow(hi_df), win_title_phrase)
    } else {
      sprintf("Job and Wage Growth in Selected %s Industries %s", tools::toTitleCase(lvl_lbl), win_title_phrase)
    }
  }

  sub_txt <- if (is.null(codes)) {
    sprintf(
      "%s; top %d %s by exposure (vs. %d%% of %d other industries with fewer jobs).",
      win_sub_prefix, nrow(hi_df), lvl_lbl, pct_lost_bg, nrow(bg_df)
    )
  } else {
    sprintf("%s; %s.", win_sub_prefix, cut_note)
  }
  sub_txt <- paste(strwrap(sub_txt, width = 104), collapse = "\n")
  clip_note <- if (n_bg_clipped > 0L) sprintf(" %d off-scale background industries omitted.", n_bg_clipped) else ""
  cap_txt <- sprintf(
    "BLS CES (SA, %s–%s); %s via May 2025 OEWS. Bubble area = jobs.%s Mike Konczal.",
    fmt_ym(base_ym), fmt_ym(end_ym), m_info$label, clip_note
  )
  cap_txt <- paste(strwrap(cap_txt, width = 124), collapse = "\n")

  pal <- c(
    "Faster wage growth than private avg" = "#0f5c66",
    "Slower wage growth than private avg" = "#d55e00"
  )

  x_step <- if ((x_hi - x_lo) > 30) 5 else 2
  y_step <- if ((y_hi - y_lo) > 25) 5 else 2

  set.seed(42)
  p <- ggplot() +
    geom_hline(yintercept = 0, color = "#8b95a0", linewidth = 0.45) +
    geom_hline(yintercept = tp_ahe_chg, color = "#16191d", linewidth = 0.65, linetype = "dashed") +
    geom_vline(xintercept = 0, color = "#16191d", linewidth = 0.85) +
    geom_point(
      data = bg_vis,
      aes(x = emp_chg_pct, y = ahe_chg_pct, size = emp_end),
      color = "#8b95a0", fill = "#8b95a0", alpha = 0.20, shape = 21, stroke = 0
    ) +
    geom_point(
      data = hi_df |> dplyr::arrange(desc(emp_end)),
      aes(x = emp_chg_pct, y = ahe_chg_pct, size = emp_end, fill = group),
      color = "#ffffff", alpha = 0.88, shape = 21, stroke = 0.85
    ) +
    ggrepel::geom_text_repel(
      data = hi_df,
      aes(x = emp_chg_pct, y = ahe_chg_pct, label = label, color = group),
      family = "Jost", fontface = "bold", size = 3.25, lineheight = 0.95,
      bg.color = "#ffffff", bg.r = 0.15,
      ylim = c(y_lo + (y_hi - y_lo) * 0.12, y_hi - (y_hi - y_lo) * 0.14),
      box.padding = 0.55, point.padding = 0.42, force = 3.2, force_pull = 0.35,
      max.overlaps = Inf, min.segment.length = 0.15,
      segment.color = "#8b95a0", segment.size = 0.38, segment.alpha = 0.9,
      seed = 42, show.legend = FALSE
    ) +
    annotate(
      "label",
      x = x_hi - 0.15, y = tp_ahe_chg + (y_hi - y_lo) * 0.022,
      label = sprintf("Private-sector avg wage growth (%+.1f%%)", tp_ahe_chg),
      hjust = 1, vjust = 0, family = "Jost", fontface = "bold", size = 3.05,
      color = "#16191d", fill = "#ffffff", linewidth = 0, label.padding = unit(0.14, "lines")
    ) +
    annotate("text", x = x_lo + 0.2, y = y_hi - 0.15, label = "Fewer jobs\nFaster wage growth",
             hjust = 0, vjust = 1, family = "Jost", fontface = "bold", size = 3.5, lineheight = 1.05, color = "#16191d") +
    annotate("text", x = x_hi - 0.2, y = y_hi - 0.15, label = "More jobs\nFaster wage growth",
             hjust = 1, vjust = 1, family = "Jost", fontface = "bold", size = 3.5, lineheight = 1.05, color = "#16191d") +
    annotate("text", x = x_lo + 0.2, y = y_lo + 0.15, label = "Fewer jobs\nSlower wage growth",
             hjust = 0, vjust = 0, family = "Jost", fontface = "bold", size = 3.5, lineheight = 1.05, color = "#16191d") +
    annotate("text", x = x_hi - 0.2, y = y_lo + 0.15, label = "More jobs\nSlower wage growth",
             hjust = 1, vjust = 0, family = "Jost", fontface = "bold", size = 3.5, lineheight = 1.05, color = "#16191d") +
    scale_fill_manual(values = pal, name = NULL) +
    scale_color_manual(values = c(
      "Faster wage growth than private avg" = "#0c474f",
      "Slower wage growth than private avg" = "#a84900"
    )) +
    scale_size_area(max_size = 13, guide = "none") +
    scale_x_continuous(
      limits = c(x_lo, x_hi),
      breaks = scales::breaks_width(x_step),
      labels = function(x) ifelse(x > 0, paste0("+", x, "%"), paste0(x, "%")),
      expand = expansion(mult = c(0.02, 0.02))
    ) +
    scale_y_continuous(
      limits = c(y_lo, y_hi),
      breaks = scales::breaks_width(y_step),
      labels = function(y) ifelse(y > 0, paste0("+", y, "%"), paste0(y, "%")),
      expand = expansion(mult = c(0.03, 0.03))
    ) +
    guides(fill = guide_legend(override.aes = list(size = 4.5, alpha = 0.95, stroke = 0.5))) +
    labs(
      title    = title_txt,
      subtitle = sub_txt,
      x        = sprintf("%s payroll employment change (%%)", win_axis_prefix),
      y        = sprintf("%s hourly earnings change (%%)", win_axis_prefix),
      caption  = cap_txt
    ) +
    theme_minimal(base_family = "Jost", base_size = 12) +
    theme(
      plot.background    = element_rect(fill = "#ffffff", color = NA),
      panel.background   = element_rect(fill = "#ffffff", color = NA),
      panel.grid.major.y = element_line(color = "#e6eeee", linewidth = 0.45),
      panel.grid.major.x = element_blank(),
      panel.grid.minor   = element_blank(),
      plot.title         = element_text(family = "Newsreader", face = "bold", size = 18.5, color = "#16191d", margin = margin(b = 5)),
      plot.subtitle      = element_text(family = "Jost", size = 11.2, color = "#4e5c5e", margin = margin(b = 10)),
      plot.caption       = element_text(family = "Jost", size = 9.0, color = "#4e5c5e", hjust = 0, margin = margin(t = 12)),
      plot.title.position = "plot",
      plot.caption.position = "plot",
      legend.position    = "top",
      legend.justification = "left",
      legend.margin      = margin(t = 0, b = 6, l = 0, r = 0),
      legend.text        = element_text(family = "Jost", size = 10.5, color = "#16191d"),
      axis.title.x       = element_text(family = "Jost", face = "bold", size = 11, color = "#16191d", margin = margin(t = 8)),
      axis.title.y       = element_text(family = "Jost", face = "bold", size = 11, color = "#16191d", margin = margin(r = 8)),
      axis.text          = element_text(family = "Jost", size = 10, color = "#4e5c5e"),
      plot.margin        = margin(t = 18, r = 20, b = 16, l = 18)
    )

  if (is.null(out_png) || !nzchar(out_png)) {
    out_png <- file.path(lab_dir, "output", sprintf("most_exposed_jobs_wages_%s.png", end_ym))
  }
  dir.create(dirname(out_png), recursive = TRUE, showWarnings = FALSE)
  ragg::agg_png(out_png, width = 10.5, height = 6.8, units = "in", res = 300, background = "#ffffff")
  print(p)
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
    json_path  = get_opt("--json", NULL),
    level      = get_opt("--level", "diff"),
    metric     = get_opt("--metric", "pca"),
    top_n      = as.integer(get_opt("--top", "15")),
    window_arg = get_opt("--window", "12"),
    codes      = codes_vec,
    title_txt  = get_opt("--title", NULL),
    out_png    = get_opt("--out", NULL)
  )
}
