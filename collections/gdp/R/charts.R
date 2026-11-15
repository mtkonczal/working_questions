# GDP chart calculations. Each builder takes a context (see calc.R::make_context) and a registry entry and returns
# list(spec, csv, summary). Specs use the shared renderer (public/site/renderer.js, schema 1); values are in display units.
# A builder that cannot honestly produce a figure calls stop(); build.R records that as PENDING with the message, never as current.
# Chart text follows .claude/skills/chart-text: subtitle = what the axis measures, caption = source + caveat + byline, one line each.
#
# QUARTERS. The renderer's date axis and tooltips format every date as a month ("Sep 2026"), and its spec has no quarter option. The
# renderer is not changed here; instead every caption says the data are quarterly and names the latest quarter and its estimate in
# words, generated from the data, and the window buttons count quarters.

pal <- function(cfg) cfg$display$palette
rows_of <- function(df, keys) {   # df has date + keys; NA values are omitted so the renderer sees null
  lapply(seq_len(nrow(df)), function(i) { r <- list(date = format(df$date[i]))
    for (k in keys) if (!is.na(df[[k]][i])) r[[k]] <- round(df[[k]][i], 4); r })
}
ym <- function(d) format(d, "%Y-%m")
# "BEA, seasonally adjusted. Quarterly through 2026 Q3; latest is the advance estimate. Mike Konczal."
credit <- function(ctx, source = "BEA, seasonally adjusted.", notes = "") paste0(source, " Quarterly through ", quarter_label(ctx$ref), "; latest is the ", estimate_label(ctx$estimate), ".", notes, " ", ctx$cfg$display$byline, ".")
win_list <- function(first) list(list(id = "4q", label = "4 Quarters", months = 12), list(id = "8q", label = "8 Quarters", months = 24),
  list(id = "max", label = paste0("Max (", quarter_label(first), ")"), start = NULL))
stop_if_stale <- function(dates, ref, what) {
  last <- max(dates)
  if (last < ref) stop(what, " ends ", quarter_label(last), ", before reference quarter ", quarter_label(ref), ".", call. = FALSE)
}
shared_domain <- function(values, extra = numeric()) { rng <- range(values, extra, 0, na.rm = TRUE); pad <- 0.08 * diff(rng); c(round(rng[1] - if (rng[1] < 0) pad else 0, 2), round(rng[2] + pad, 2)) }

# ---- growth overview (01_real_gdp.R:16-155, 160-302) ---------------------------------------------------------------------------------------------
# BEA's published quarterly rate (percent, annual rate; Table 1.4.1) for real GDP and for real final sales to private domestic purchasers,
# columns from display_start, one shared y axis (the source's facet_wrap default). Two reference lines per panel: the compound annual
# growth of the hard-coded calendar-year baselines in config.yml (calc.R::baseline_cagr). Not drawn, because the renderer has no such
# option: the source's highlight colour for the latest quarter and the value printed inside each bar (tooltips carry the values).
build_growth_overview <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; cl <- pal(cfg)
  parts <- list(`Real GDP` = ctx$growth$gdp, `Final sales to private domestic purchasers` = ctx$growth$final_sales)
  for (k in names(parts)) stop_if_stale(parts[[k]]$date, ctx$ref, k)
  if (!identical(parts[[1]]$date, parts[[2]]$date)) stop("The two growth series do not cover the same quarters.", call. = FALSE)
  base <- lapply(cfg$baselines, \(b) vapply(parts, \(d) 100 * baseline_cagr(d, unlist(b$years), paste(b$label, "")), 0))
  d <- data.frame(date = parts[[1]]$date, check.names = FALSE); for (k in names(parts)) d[[k]] <- parts[[k]]$value
  d <- d[d$date >= as.Date(p$display_start), ]
  last <- d[d$date == ctx$ref, ]; if (nrow(last) != 1 || anyNA(last[names(parts)])) stop("Growth is unavailable for the reference quarter (", quarter_label(ctx$ref), ").", call. = FALSE)
  keys <- names(parts); bl <- unlist(base)
  spec <- list(schema = 1L, id = ch$id, type = "column", facet_type = "column", title = ch$title_neutral,
    subtitle = "Quarterly percent change in real output, annual rate.", caption = credit(ctx),
    series = lapply(keys, \(k) list(key = k, label = k, color = cl$navy)),
    facets = lapply(keys, \(k) list(id = k, label = k, title_lines = as.list(strwrap(k, 28)), series = list(list(key = k, label = k, color = cl$navy)),
      ref_lines = lapply(seq_along(cfg$baselines), \(i) list(value = round(base[[i]][[k]], 4), label = cfg$baselines[[i]]$label, color = cl[[cfg$baselines[[i]]$color]])))),
    legend = c(list(list(label = "Quarterly growth", color = cl$navy)), lapply(cfg$baselines, \(b) list(label = paste(b$label, "(compound annual)"), color = cl[[b$color]], dash = "2,4"))),
    facet_columns = 2L, y = list(suffix = "%", decimals = 1, domain = shared_domain(unlist(d[keys]), bl)),
    windows = win_list(d$date[1]), default_window = "max", data = rows_of(d, keys))
  list(spec = spec, csv = d, summary = c(list(latest_observation = ym(ctx$ref), latest_quarter = quarter_label(ctx$ref), estimate = ctx$estimate,
    gdp_growth_pct = last[[keys[1]]], final_sales_growth_pct = last[[keys[2]]]),
    setNames(lapply(seq_along(cfg$baselines), \(i) as.list(round(base[[i]], 5))), vapply(cfg$baselines, \(b) b$id, ""))))
}

# ---- growth over four quarters (01_real_gdp.R:307-386) ---------------------------------------------------------------------------------------------
# From levels (chained dollars for GDP, a quantity index for final sales): value / lag(value, 4) - 1, a positional lag guarded by
# assert_contiguous. Unrounded, so it differs from compounding BEA's one-decimal rates. Display from display_start; shared y axis.
# Not drawn: the source's highlighted fourth-quarter points for 2023 to 2025 (facet panels carry no point markers in the renderer).
build_growth_yoy <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; cl <- pal(cfg)
  parts <- list(`Real GDP` = ctx$levels$gdp, `Final sales to private domestic purchasers` = ctx$levels$final_sales)
  for (k in names(parts)) stop_if_stale(parts[[k]]$date, ctx$ref, k)
  y <- lapply(parts, yoy_change)
  d <- data.frame(date = y[[1]]$date, check.names = FALSE); for (k in names(parts)) d[[k]] <- 100 * y[[k]]$yoy[match(d$date, y[[k]]$date)]
  d <- d[d$date >= as.Date(p$display_start), ]
  last <- d[d$date == ctx$ref, ]; keys <- names(parts)
  if (nrow(last) != 1 || anyNA(last[keys])) stop("Four-quarter growth is unavailable for the reference quarter (", quarter_label(ctx$ref), ").", call. = FALSE)
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral,
    subtitle = "Percent change from the same quarter one year earlier.", caption = credit(ctx),
    series = lapply(keys, \(k) list(key = k, label = k, color = cl$navy)),
    facets = lapply(keys, \(k) list(id = k, label = k, title_lines = as.list(strwrap(k, 28)), series = list(list(key = k, label = k, color = cl$navy)))),
    legend = list(), facet_columns = 2L, y = list(suffix = "%", decimals = 1, domain = shared_domain(unlist(d[keys]))),
    windows = win_list(d$date[1]), default_window = "max", data = rows_of(d, keys))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(ctx$ref), latest_quarter = quarter_label(ctx$ref), estimate = ctx$estimate,
    gdp_yoy_pct = round(last[[keys[1]]], 5), final_sales_yoy_pct = round(last[[keys[2]]], 5)))
}

# ---- contributions to real GDP growth (02_contribute_rgdp.R:6-68; 03_contribute_investment.R:8-53) --------------------------------------------------
# BEA's additive contributions (Table 1.1.2, percentage points at an annual rate), one column panel per component, from display_start, one
# shared y axis (the source's facet_wrap default). The source's bar labels (>= 0.3 pp or 0.1 pp) are not drawn; tooltips carry the values.
# params.series: [key, ...] in panel order; params.panel_labels: key -> label.
build_contributions <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; cl <- pal(cfg); keys <- unlist(p$series); labels <- unlist(p$panel_labels)[keys]
  parts <- lapply(setNames(keys, labels), \(k) ctx$contributions[[k]])
  for (k in names(parts)) stop_if_stale(parts[[k]]$date, ctx$ref, k)
  for (k in names(parts)) if (!identical(parts[[k]]$date, parts[[1]]$date)) stop("Contribution series do not cover the same quarters.", call. = FALSE)
  d <- data.frame(date = parts[[1]]$date, check.names = FALSE); for (k in names(parts)) d[[k]] <- parts[[k]]$value
  d <- d[d$date >= as.Date(p$display_start), ]
  last <- d[d$date == ctx$ref, ]; lab <- names(parts)
  if (nrow(last) != 1 || anyNA(last[lab])) stop("Contributions are unavailable for the reference quarter (", quarter_label(ctx$ref), ").", call. = FALSE)
  colors <- c(cl$navy, cl$coral, cl$green, cl$gold)[seq_along(lab)]
  spec <- list(schema = 1L, id = ch$id, type = "column", facet_type = "column", title = ch$title_neutral,
    subtitle = p$subtitle, caption = credit(ctx, notes = p$caption_note %||% ""),
    series = lapply(seq_along(lab), \(i) list(key = lab[i], label = lab[i], color = colors[i])),
    facets = lapply(seq_along(lab), \(i) list(id = lab[i], label = lab[i], series = list(list(key = lab[i], label = lab[i], color = colors[i])))),
    facet_columns = if (length(lab) == 4) 2L else NULL,
    y = list(suffix = " pp", decimals = 1, signed = TRUE, domain = shared_domain(unlist(d[lab]))),
    windows = win_list(d$date[1]), default_window = "max", data = rows_of(d, lab))
  list(spec = spec, csv = d, summary = c(list(latest_observation = ym(ctx$ref), latest_quarter = quarter_label(ctx$ref), estimate = ctx$estimate),
    setNames(lapply(lab, \(k) last[[k]]), paste0(gsub("[^a-z]+", "_", tolower(lab)), "_pp")), list(sum_of_panels_pp = round(sum(unlist(last[lab])), 4))))
}

BUILDERS <- list(growth_overview = build_growth_overview, growth_yoy = build_growth_yoy, contributions = build_contributions)

# Series behind a chart (for metadata.json): "<table>:<line> <code>".
series_for_chart <- function(ctx, ch) {
  s <- ctx$cfg$series; f <- function(x) sprintf("%s:%d %s", x$table, x$line, x$code)
  switch(ch$calc, growth_overview = c(f(s$growth$gdp), f(s$growth$final_sales)), growth_yoy = c(f(s$levels$gdp), f(s$levels$final_sales)),
    contributions = vapply(unlist(ch$params$series), \(k) f(s$contributions[[k]]), ""), character())
}
