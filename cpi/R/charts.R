# CPI chart calculations. Each builder takes a context (saved run, already filtered/transformed) and a registry entry and returns
# list(spec, csv, summary). Specs use the shared renderer (site/renderer.js, schema 1); values are in display units.
# A builder that cannot honestly produce a figure calls stop(); build.R records that as PENDING with the message, never as current.

pal <- function(cfg) cfg$display$palette

# ---- context ---------------------------------------------------------------------------------------------------------
make_context <- function(cpi, cfg, root, ref) {
  sa <- us_series(cpi, "S"); sa <- sa[!is.na(sa$date), ]
  # Working value = the stored interpolated series (see interpolate_index); older runs without it are interpolated on the fly.
  if (!"value_interp" %in% names(sa)) sa <- interpolate_index(sa)
  sa$value_published <- sa$value; sa$value <- sa$value_interp
  sa <- add_changes(sa)
  list(cfg = cfg, ref = ref, sa = sa, sa_raw = sa,       # sa_raw kept as an alias: every figure now uses the interpolated series
       nsa = add_changes(us_series(cpi, "U")[!is.na(us_series(cpi, "U")$date), ]),
       support = list(most_prices = readr::read_csv(file.path(root, "cpi/support/most_prices.csv"), show_col_types = FALSE),
                      median = readr::read_csv(file.path(root, "cpi/support/mediancpi_component_table.csv"), show_col_types = FALSE)))
}
# Caption note naming the months whose index values were interpolated for the items a figure plots.
interp_note <- function(ctx, items, from = NULL) {
  d <- ctx$sa[ctx$sa$item_name %in% items & ctx$sa$interpolated %in% TRUE, ]
  if (!is.null(from)) d <- d[d$date >= as.Date(from), ]
  if (!nrow(d)) return("")
  m <- sort(unique(d$date)); n <- length(unique(d$item_name))
  paste0(" Index values for ", paste(format(m, "%B %Y"), collapse = ", "), " are interpolated (geometric mean of the neighboring months)", if (n > 1) paste0(" for ", n, " of the plotted items") else "", ".")
}

# ---- small helpers -----------------------------------------------------------------------------------------------------
rows_of <- function(df, keys) {   # df has date + keys; NA values are omitted so the renderer sees null
  lapply(seq_len(nrow(df)), function(i) { r <- list(date = format(df$date[i]))
    for (k in keys) if (!is.na(df[[k]][i])) r[[k]] <- round(df[[k]][i], 4); r })
}
std_windows <- function(max_label = "Max") list(list(id = "1y", label = "1 Year", months = 12), list(id = "2y", label = "2 Years", months = 24),
  list(id = "3y", label = "3 Years", months = 36), list(id = "max", label = max_label, start = NULL))
fmt_pct <- function(x, d = 1) sprintf(paste0("%.", d, "f%%"), x)
month_name <- function(d) format(d, "%B %Y")
credit <- function(cfg, extra = NULL) paste0("BLS, CPI-U, U.S. city average, seasonally adjusted. ", extra, if (!is.null(extra)) " ", "Author's calculations. ", cfg$display$byline, ".")
gap_note <- function(df, cols, gaps, weighted = FALSE) {   # months inside the plotted range with no value for any plotted series
  cal <- seq(min(df$date), max(df$date), by = "month")
  miss <- cal[!cal %in% df$date[rowSums(!is.na(df[cols])) > 0]]
  if (length(miss)) paste0(" No value for ", paste(format(miss, "%B %Y"), collapse = ", "), if (weighted) " (BLS publishes no relative-importance weights for those months, so weighted contributions cannot be computed)" else "", ".") else ""
}
stop_if_stale <- function(df, ref, what) {
  last <- suppressWarnings(max(df$date[!is.na(df$value)], na.rm = TRUE))
  if (!is.finite(as.numeric(last)) || last < ref) stop(what, " ends ", if (is.finite(as.numeric(last))) format(last, "%Y-%m") else "(no data)", ", before reference month ", format(ref, "%Y-%m"), ".")
}

# ---- momentum: 1-month bars with 3- and 6-month lines (annualized) -------------------------------------------------------------
# Rule (01_three_six_and_onion.R::three_six_chart): m1 = (v/v[-1])^12-1, m3 = (v/v[-3])^4-1, m6 = (v/v[-6])^2-1. Baseline = mean of m1 over cfg baseline.
build_momentum <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; ref <- ctx$ref
  d <- ctx[[p$table %||% "sa_raw"]]; d <- d[d$item_name == p$item_name, ]
  if (!nrow(d)) stop("Item not found in this run: ", p$item_name)
  stop_if_stale(d, ref, p$item_name)
  d <- d[order(d$date), ]
  out <- data.frame(date = d$date, m1 = 100 * d$Pchange1a, m3 = 100 * d$Pchange3a, m6 = 100 * d$Pchange6a)
  start <- as.Date(p$display_start %||% "2018-01-01"); out <- out[out$date >= start, ]
  b <- NULL
  if (isTRUE(p$baseline)) { bl <- d[d$date >= as.Date(cfg$baseline$start) & d$date <= as.Date(cfg$baseline$end), ]; b <- mean(100 * bl$Pchange1a, na.rm = TRUE) }
  last <- out[out$date == max(out$date[!is.na(out$m1)]), ]
  cl <- pal(cfg)
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral,
    subtitle = sprintf("%s. %s: 1-month %s, 3-month %s, 6-month %s, all annualized.", p$item_name, month_name(last$date), fmt_pct(last$m1), fmt_pct(last$m3), fmt_pct(last$m6)),
    caption = paste0(credit(cfg, "Bars: 1-month change, annualized. Lines: 3- and 6-month change, annualized."),
      if (!is.null(b)) sprintf(" Dashed line: average 1-month pace, %s to %s.", format(as.Date(cfg$baseline$start), "%b %Y"), format(as.Date(cfg$baseline$end), "%b %Y")),
      gap_note(out, c("m1"), NULL), interp_note(ctx, p$item_name, p$display_start)),
    series = list(list(key = "m1", label = "1-month, annualized", color = cl$grey, mark = "bar"),
                  list(key = "m3", label = "3-month, annualized", color = cl$navy), list(key = "m6", label = "6-month, annualized", color = cl$green)),
    y = list(suffix = "%", decimals = 1), show_latest = TRUE,
    ref_lines = if (!is.null(b)) list(list(value = round(b, 4), label = "2017-19 avg", color = cl$coral)),
    windows = std_windows("Max (2018)"), default_window = "3y", data = rows_of(out, c("m1", "m3", "m6")))
  list(spec = spec, csv = out, summary = list(latest_observation = format(last$date, "%Y-%m"), m1_pct = round(last$m1, 3), m3_pct = round(last$m3, 3), m6_pct = round(last$m6, 3)))
}

# ---- core onion: contributions to ALL-ITEMS inflation, three panels ----------------------------------------------------------
# Core (3-part) rule, 0_run_analysis.R / scripts/02::onion_chart: Wchange1a = (1 + Pchange1 x weight/100)^12 - 1, weight = observation-month
# relative importance in ALL ITEMS. Parts: Core goods, Shelter, Rest of core services (= services less energy - shelter).
build_onion3 <- function(ctx, ch) {
  cfg <- ctx$cfg; cl <- pal(cfg); d <- ctx$sa
  g <- function(n) { x <- d[d$item_name == n, c("date", "Wchange1a")]; x }
  goods <- g("Commodities less food and energy commodities"); sh <- g("Shelter"); sv <- g("Services less energy services")
  m <- Reduce(function(a, b) merge(a, b, by = "date"), list(setNames(goods, c("date", "goods")), setNames(sh, c("date", "shelter")), setNames(sv, c("date", "svc"))))
  m <- m[order(m$date), ]; m$rest <- m$svc - m$shelter
  out <- data.frame(date = m$date, `Core goods` = 100 * m$goods, Shelter = 100 * m$shelter, `Rest of core services` = 100 * m$rest, check.names = FALSE)
  out <- out[out$date >= as.Date(ch$params$display_start %||% "2018-01-01"), ]
  if (!(ctx$ref %in% out$date[!is.na(out$Shelter)])) stop("Weighted contribution is missing for the reference month (", format(ctx$ref, "%Y-%m"), ").")
  last <- out[out$date == ctx$ref, ]; core_w <- d$weight[d$item_name == "All items less food and energy" & d$date == ctx$ref]
  parts <- c("Core goods", "Shelter", "Rest of core services"); cols <- c(`Core goods` = cl$navy, Shelter = cl$coral, `Rest of core services` = cl$green)
  # Source draws three facets and a line at each part's 2018-2019 geometric mean of the annualized contribution (prod(1 + x)^(1/n) - 1).
  base <- out[out$date >= as.Date("2018-01-01") & out$date <= as.Date("2019-12-01"), ]
  gm <- vapply(parts, \(k) { x <- base[[k]] / 100; x <- x[!is.na(x)]; if (length(x)) 100 * (prod(1 + x)^(1 / length(x)) - 1) else NA_real_ }, 0)
  spec <- list(schema = 1L, id = ch$id, type = "column", facet_type = "column", title = ch$title_neutral,
    subtitle = sprintf("Contribution to ALL-ITEMS CPI inflation, annualized, percentage points, one panel per part (free y axes). The parts sum to core's contribution (core is %.1f%% of the basket). %s: core contributed %.1f pp.",
      core_w, month_name(ctx$ref), sum(unlist(last[parts]))),
    caption = paste0(credit(cfg, "Contribution = (1 + 1-month change x observation-month relative importance / 100)^12 - 1, compounded (source rule). Line: 2018-19 geometric mean."), interp_note(ctx, c("Commodities less food and energy commodities", "Shelter", "Services less energy services"), "2018-01-01"), gap_note(out, parts, NULL, weighted = TRUE)),
    series = lapply(parts, \(k) list(key = k, label = k, color = unname(cols[k]))),
    facets = lapply(parts, \(k) list(id = k, label = k, series = list(list(key = k, label = k, color = unname(cols[k]))),
      ref_lines = list(list(value = round(gm[[k]], 4), label = "2018-19 geo. mean", color = cl$gold)))),
    legend = list(list(label = "Monthly contribution", color = cl$grey), list(label = "2018-19 geometric mean", color = cl$gold)),
    y = list(suffix = " pp", decimals = 1, signed = TRUE),
    windows = std_windows("Max (2018)"), default_window = "3y", data = rows_of(out, parts))
  list(spec = spec, csv = out, summary = list(latest_observation = format(ctx$ref, "%Y-%m"), denominator = sprintf("all items; core = %.1f%% of basket", core_w), core_contribution_pp = round(sum(unlist(last[parts])), 3)))
}

# ---- custom-basket stacked contributions (original subtract_cpi_items rule; Wchange1a) ------------------------------------------------
build_contrib <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; d <- ctx$sa; cl <- pal(cfg)
  getw <- function(n) { x <- d[d$item_name == n, c("date", "Wchange1a")]; names(x)[2] <- n; x }
  show <- unlist(p$items %||% list()); sub <- unlist(p$subtract %||% list()); add <- unlist(p$add_on %||% list())
  avail <- unique(d$item_name); missing <- setdiff(c(show, sub, add, p$base_item), avail)
  if (!is.null(p$base_item) && p$base_item %in% missing) stop("Base item not found: ", p$base_item)
  # The source silently drops listed items that cu.item no longer carries under that name; we keep that rule and REPORT it.
  sub_ok <- intersect(sub, avail); add_ok <- intersect(add, avail); show_ok <- intersect(show, avail)
  start <- as.Date(p$display_start)
  if (!is.null(p$base_item)) {
    base <- getw(p$base_item); parts <- lapply(sub_ok, getw)
    tot <- if (length(parts)) Reduce(`+`, lapply(parts, \(x) x[[2]][match(base$date, x$date)])) else 0
    rest <- data.frame(date = base$date, v = base[[2]] - tot); names(rest)[2] <- p$rest_name
    pieces <- c(parts, list(rest), lapply(add_ok, getw))
  } else pieces <- lapply(show_ok, getw)
  w <- Reduce(function(a, b) merge(a, b, by = "date", all = TRUE), pieces); w <- w[order(w$date), ]; w <- w[w$date >= start & w$date <= ctx$ref, ]
  keys <- setdiff(names(w), "date"); w[keys] <- 100 * w[keys]
  if (!(ctx$ref %in% w$date[rowSums(!is.na(w[keys])) > 0])) stop("Weighted contribution is missing for the reference month (", format(ctx$ref, "%Y-%m"), ").")
  cols <- grDevices::hcl.colors(length(keys), p$palette %||% "Blues 3")
  last <- w[w$date == ctx$ref, ]
  note <- if (length(missing)) paste0(" Items listed in the source script but not found under that name in this run's cu.item (dropped, as in the source): ", paste(missing, collapse = "; "), ".") else ""
  spec <- list(schema = 1L, id = ch$id, type = "stacked_column", title = ch$title_neutral,
    subtitle = sprintf("%s Monthly contribution to ALL-ITEMS CPI inflation, annualized, percentage points. %s: parts sum to %.1f pp.", p$basket_label, month_name(ctx$ref), sum(unlist(last[keys]), na.rm = TRUE)),
    caption = paste0(credit(cfg, "Contribution = (1 + 1-month change x observation-month relative importance / 100)^12 - 1."), note, interp_note(ctx, c(p$base_item, sub_ok, add_ok, show_ok), p$display_start), gap_note(w, keys, NULL, weighted = TRUE)),
    series = lapply(seq_along(keys), \(i) list(key = keys[i], label = keys[i], color = cols[i])), y = list(suffix = " pp", decimals = 1, signed = TRUE),
    windows = std_windows(), default_window = "3y", data = rows_of(w, keys))
  list(spec = spec, csv = w, summary = list(latest_observation = format(ctx$ref, "%Y-%m"), denominator = "all items", parts_sum_pp = round(sum(unlist(last[keys]), na.rm = TRUE), 3),
    items_not_found = as.list(missing)))
}

# ---- breadth ------------------------------------------------------------------------------------------------------------------------
# Source (5_percent_3p_growth.R): over the listed basket, share of items with annualized 1-month change above 3%. UNWEIGHTED item count;
# denominator = items in the basket with a non-missing 1-month change that month. Weighted variant (new, requested in the plan): same test,
# each item weighted by observation-month relative importance, normalized over items with data.
basket_items <- function(ctx, scope) {
  mp <- ctx$support$most_prices; mp <- mp[!is.na(mp$lowest) & mp$lowest == 1, ]
  if (scope == "core") mp <- mp[mp$category %in% c("Services", "Goods"), ]
  mp$item_name
}
build_breadth <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; cl <- pal(cfg); d <- ctx$sa; thr <- cfg$breadth_threshold
  listed <- basket_items(ctx, p$scope); items <- intersect(listed, d$item_name)
  x <- d[d$item_name %in% items & !is.na(d$Pchange1) & d$date > as.Date("2012-01-01"), ]
  agg <- do.call(rbind, lapply(split(x, x$date), function(g) data.frame(date = g$date[1], n_items = nrow(g), unweighted = mean(g$Pchange1a > thr),
    weighted = if (all(is.na(g$weight))) NA_real_ else { gg <- g[!is.na(g$weight), ]; sum(gg$weight[gg$Pchange1a > thr]) / sum(gg$weight) },
    weight_covered = sum(g$weight, na.rm = TRUE))))
  agg <- agg[order(agg$date), ]
  agg <- agg[agg$date >= as.Date("2018-01-01") & agg$date <= ctx$ref, ]
  key <- if (isTRUE(p$weighted)) "weighted" else "unweighted"
  if (!(ctx$ref %in% agg$date[!is.na(agg[[key]])])) stop("Breadth is unavailable for the reference month (", format(ctx$ref, "%Y-%m"), ").")
  agg$pct <- 100 * agg[[key]]; last <- agg[agg$date == ctx$ref, ]
  denom <- if (key == "weighted") sprintf("%d of %d listed %s items have data; they carry %.1f%% of the all-items basket.", last$n_items, length(listed), p$scope, last$weight_covered)
           else sprintf("%d of %d listed %s items have data this month (unweighted count).", last$n_items, length(listed), p$scope)
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral,
    subtitle = sprintf("Share of %s items with 1-month price growth of at least %.0f%% annualized, %s. %s: %s. %s", p$scope_label, 100 * thr,
      if (key == "weighted") "weighted by relative importance" else "unweighted", month_name(ctx$ref), fmt_pct(last$pct), denom),
    caption = paste0(credit(cfg, "Basket from cpi/support/most_prices.csv, matched by item name."), if (key == "weighted") " Weighted variant is new (not in the source script)." else "", interp_note(ctx, items, "2018-01-01"), gap_note(agg, "pct", NULL, weighted = key == "weighted")),
    series = list(list(key = "pct", label = if (key == "weighted") "Weighted share" else "Share of items", color = cl$navy)), y = list(suffix = "%", decimals = 0, domain = c(0, 100)),
    show_latest = TRUE, windows = std_windows("Max (2018)"), default_window = "max", data = rows_of(agg, "pct"))
  list(spec = spec, csv = agg[, c("date", "n_items", "unweighted", "weighted", "weight_covered")],
    summary = list(latest_observation = format(ctx$ref, "%Y-%m"), share_pct = round(last$pct, 2), items_with_data = last$n_items, items_listed = length(listed), denominator = denom))
}

build_negative_share <- function(ctx, ch) {   # 5_percent_3p_growth.R: share of listed items with negative 12-month change (SA index ratio)
  cfg <- ctx$cfg; cl <- pal(cfg); d <- ctx$sa; listed <- basket_items(ctx, "all"); items <- intersect(listed, d$item_name)
  x <- d[d$item_name %in% items & !is.na(d$Pchange12) & d$date >= as.Date("2013-01-01"), ]
  agg <- do.call(rbind, lapply(split(x, x$date), function(g) data.frame(date = g$date[1], n_items = nrow(g), pct = 100 * mean(g$Pchange12 < 0))))
  agg <- agg[order(agg$date), ]; agg <- agg[agg$date <= ctx$ref, ]
  if (!(ctx$ref %in% agg$date)) stop("12-month changes are unavailable for the reference month (", format(ctx$ref, "%Y-%m"), ").")
  last <- agg[agg$date == ctx$ref, ]
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral,
    subtitle = sprintf("Share of listed CPI items with a negative 12-month change (SA index ratio, unweighted). %s: %s of %d of %d listed items with data.", month_name(ctx$ref), fmt_pct(last$pct), last$n_items, length(listed)),
    caption = paste0(credit(cfg, "Basket from cpi/support/most_prices.csv, matched by item name."), interp_note(ctx, items, "2013-01-01"), gap_note(agg, "pct", NULL)),
    series = list(list(key = "pct", label = "Share of items", color = cl$navy)), y = list(suffix = "%", decimals = 0, domain = c(0, 100)), show_latest = TRUE,
    windows = std_windows("Max (2013)"), default_window = "max", data = rows_of(agg, "pct"))
  list(spec = spec, csv = agg, summary = list(latest_observation = format(ctx$ref, "%Y-%m"), share_pct = round(last$pct, 2), items_with_data = last$n_items, items_listed = length(listed)))
}

# ---- single item since a base month (6_energy.R) ----------------------------------------------------------------------------------------
build_since <- function(ctx, ch) {
  p <- ch$params; cfg <- ctx$cfg; cl <- pal(cfg); d <- ctx$sa; d <- d[d$item_name == p$item_name, ]; d <- d[order(d$date), ]
  stop_if_stale(d, ctx$ref, p$item_name); base <- as.Date(p$base_month)
  bv <- d$value[d$date == base]; if (length(bv) != 1 || is.na(bv)) stop("Base month ", format(base, "%Y-%m"), " is not available for ", p$item_name)
  out <- data.frame(date = d$date, pct = 100 * (d$value / bv - 1)); out <- out[out$date >= as.Date(p$display_start) & out$date <= ctx$ref, ]
  last <- out[out$date == ctx$ref, ]
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral,
    subtitle = sprintf("%s, change since %s (SA index). %s: %s.", p$item_name, month_name(base), month_name(ctx$ref), fmt_pct(last$pct)),
    caption = paste0(credit(cfg), interp_note(ctx, p$item_name, p$display_start), gap_note(out, "pct", NULL)), series = list(list(key = "pct", label = p$item_name, color = cl$navy)),
    y = list(suffix = "%", decimals = 1), show_latest = TRUE, windows = std_windows("Max (2023)"), default_window = "max", data = rows_of(out, "pct"))
  list(spec = spec, csv = out, summary = list(latest_observation = format(ctx$ref, "%Y-%m"), since_pct = round(last$pct, 3)))
}

BUILDERS <- list(momentum = build_momentum, onion3 = build_onion3, contrib = build_contrib,
                 breadth = build_breadth, negative_share = build_negative_share, since = build_since)

# ---- series resolution (for metadata and the inventory) ---------------------------------------------------------------------------------------
chart_item_names <- function(ctx, ch) {
  p <- ch$params
  switch(ch$calc, onion3 = c("Commodities less food and energy commodities", "Shelter", "Services less energy services", "All items less food and energy"),
    breadth = basket_items(ctx, p$scope), negative_share = basket_items(ctx, "all"), ridgeline = ctx$support$median$Component,
    unique(c(p$item_name, p$base_item, unlist(p$subtract), unlist(p$add_on), unlist(p$items))))
}
series_for_chart <- function(ctx, ch) {
  nm <- chart_item_names(ctx, ch); nm <- nm[!is.na(nm)]
  lut <- unique(ctx$sa[, c("item_name", "series_id")])
  hit <- lut[lut$item_name %in% nm, ]; hit <- hit[!duplicated(hit$item_name), ]
  list(series_id = hit$series_id[match(intersect(nm, hit$item_name), hit$item_name)], item_names = intersect(nm, hit$item_name), unmatched = setdiff(nm, hit$item_name))
}
