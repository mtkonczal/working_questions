# Immigration chart builders. Each takes a context (make_context) and a registry entry and returns list(spec, csv, summary).
# Specs use the shared renderer (public/site/renderer.js, schema 1); values are in display units (thousands of jobs, dollars, percent).
# A builder that cannot honestly produce a figure calls stop(); build.R records that as PENDING with the message. Scatters refuse to emit with no rows.
# Chart text (chart-text skill): subtitle = what the axis measures (no month, year or data value), caption = source + caveat + byline.
# Titles are the neutral registry titles; reader-facing headlines are written in the story, not here.


ym <- function(d) format(d, "%Y-%m")
mon <- function(d) format(d, "%B %Y")
# Caption (chart-text skill): "<source>, <adjustment>. <caveat>. <byline>." on ONE line (at most 120 characters). The data period is printed in the page header, not here.
credit <- function(ctx, extra = "") paste0("BLS CES, seasonally adjusted; Census ACS 2024 non-citizen share.", extra, " ", ctx$cfg$display$byline, ".")
# Wage and hours figures are recomputed here on current data; no published number was reproduced from them (tests/run_tests.R header), and the caption says so.
credit_recomputed <- function(ctx, extra = "") paste0("BLS CES, seasonally adjusted; Census ACS 2024 shares.", extra, " Recomputed on current data. ", ctx$cfg$display$byline, ".")
rows_of <- function(df, keys) lapply(seq_len(nrow(df)), function(i) { r <- list(date = format(df$date[i])); for (k in keys) if (!is.na(df[[k]][i])) r[[k]] <- round(df[[k]][i], 4); r })
period_labels <- function(ctx) c(p1 = ctx$cfg$periods$p1$label, p2 = paste0("Oct 2025–", format(ctx$lf, "%b %Y")))
bar_data <- function(df, group, name, value, tip_fmt, order = NULL) {
  df$order <- order %||% ave(seq_len(nrow(df)), df[[group]], FUN = seq_along)
  lapply(seq_len(nrow(df)), function(i) list(group = df[[group]][i], name = df[[name]][i], value = round(df[[value]][i], 3), order = df$order[i], tip = tip_fmt(df[i, ])))
}
need_rows <- function(df, what) if (!nrow(df)) stop("No rows to draw for ", what, "; refusing to emit an empty chart.", call. = FALSE)
short_q <- function(q) sub(" \\((lowest|highest)\\)", "", as.character(q))
# One y range shared by every panel, as ggplot's facet_wrap does by default (the April post's quintile panels share a scale; the hours panels do not).
shared_domain <- function(values) { rng <- range(values, 0, na.rm = TRUE); pad <- 0.06 * diff(rng); c(round(rng[1] - if (rng[1] < 0) pad else 0, 2), round(rng[2] + pad, 2)) }
quintile_facets <- function(keys, cols) lapply(seq_along(keys), \(i) list(id = keys[i], label = keys[i], series = list(list(key = keys[i], label = keys[i], color = cols[i]))))
window_max <- function(first) list(list(id = "max", label = paste0("Max (", format(first, "%b %Y"), ")"), start = NULL))

# TRUE for the k smallest and the k largest values (labels on a scatter; presentation only, the plotted data are all rows).
extreme_flags <- function(x, k) { o <- order(x); f <- rep(FALSE, length(x)); f[head(o, k)] <- TRUE; f[tail(o, k)] <- TRUE; f }

build_slowdown_scatter <- function(ctx, ch) {
  w <- ctx$cfg$windows; sl <- industry_vs_baseline(ctx$emp, ctx$shares, ctx$lf, w$recent_months, w$baseline_year); need_rows(sl, "the slowdown scatter")
  # Label only the industries the story names (params.label_industries; the page text and the labels move together), shortened where needed (params.label_text).
  # With no list configured, label the 5 most negative and 5 most positive.
  named <- unlist(ch$params$label_industries); lab <- if (length(named)) sl$industry_name %in% named else extreme_flags(sl$change, 5)
  short <- unlist(ch$params$label_text); pos <- unlist(ch$params$label_pos); posn <- unlist(ch$params$label_pos_narrow)
  spec <- list(schema = 1L, id = ch$id, type = "scatter", title = ch$title_neutral,
    subtitle = "Change in average monthly job growth (thousands). One dot per industry.", caption = credit(ctx, " Unweighted fit, 95% band."),
    x = list(label = "Non-citizen share of workers (%)", decimals = 0, suffix = "%"), y = list(label = "Change in avg monthly job growth (thousands)", decimals = 1, signed = TRUE),
    color = ctx$cfg$display$palette$coral, fit = TRUE, fit_ci = 0.95,
    data = lapply(seq_len(nrow(sl)), function(i) { r <- list(name = sl$industry_name[i], x = round(sl$acs_pct_noncitizen[i], 3), y = round(sl$change[i], 3)); if (lab[i]) { r$label <- TRUE; if (sl$industry_name[i] %in% names(short)) r$label_text <- unname(short[sl$industry_name[i]]); if (sl$industry_name[i] %in% names(pos)) r$label_pos <- unname(pos[sl$industry_name[i]]); if (sl$industry_name[i] %in% names(posn)) r$label_pos_narrow <- unname(posn[sl$industry_name[i]]) }; r }))
  fit <- ols_line(sl$acs_pct_noncitizen, sl$change)
  list(spec = spec, csv = sl[, c("industry_code", "industry_name", "g_base", "g_recent", "change", "acs_pct_noncitizen")],
       summary = list(latest_observation = ym(ctx$lf), industries = nrow(sl), recent_months = w$recent_months, baseline_year = w$baseline_year, ols_slope = round(fit[["slope"]], 5), ols_intercept = round(fit[["intercept"]], 5)))
}
build_rebound_scatter <- function(ctx, ch) {
  r <- industry_rebound(ctx$emp, ctx$shares, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(r, "the rebound scatter")
  lab <- extreme_flags(r$rebound, 5)       # the 5 most negative and 5 most positive industries
  pl <- period_labels(ctx)
  spec <- list(schema = 1L, id = ch$id, type = "scatter", title = ch$title_neutral,
    subtitle = "Change in average monthly job growth between periods (thousands). One dot per industry.", caption = credit(ctx, " Unweighted fit, 95% band."),
    x = list(label = "Non-citizen share of workers (%)", decimals = 0, suffix = "%"), y = list(label = "Change in avg monthly job growth (thousands)", decimals = 1, signed = TRUE),
    color = ctx$cfg$display$quintile_colors[1], fit = TRUE, fit_ci = 0.95,
    data = lapply(seq_len(nrow(r)), function(i) { x <- list(name = r$industry_name[i], x = round(r$acs_pct_noncitizen[i], 3), y = round(r$rebound[i], 3)); if (lab[i]) x$label <- TRUE; x }))
  fit <- ols_line(r$acs_pct_noncitizen, r$rebound)
  list(spec = spec, csv = r[, c("industry_code", "industry_name", "p1", "p2", "rebound", "acs_pct_noncitizen")],
       summary = list(latest_observation = ym(ctx$lf), industries = nrow(r), ols_slope = round(fit[["slope"]], 5), ols_intercept = round(fit[["intercept"]], 5)))
}
# Average monthly job growth by quintile: 2024, 2025 and (params.since_october, default true) since October 2025. Graphic 4 (three bars) and graphic 2 (two bars) of the April post.
build_growth_by_quintile <- function(ctx, ch) {
  w <- ctx$cfg$windows; a <- annual_by_quintile(ctx$emp, ctx$shq, as.integer(unlist(w$year_pair))); from <- add_months(ctx$lf, -w$growth_months)
  s <- since_month(ctx$emp, ctx$shq, from, ctx$lf)
  d <- rbind(data.frame(grp = as.character(a$yr), q = as.character(a$nc_quintile), v = a$avg), data.frame(grp = "recent", q = as.character(s$nc_quintile), v = s$avg))
  d$q <- short_q(d$q); gid <- unique(d$grp)
  labs <- ifelse(gid == "recent", paste0("Last ", w$growth_months, " months (to ", format(ctx$lf, "%b %Y"), ")"), gid); d$order <- match(d$q, short_q(Q_LEVELS))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average jobs added per month, summed over each quintile's industries (thousands).",
    caption = credit(ctx, " Unweighted quintiles."), color = ctx$cfg$display$quintile_colors[5], y = list(decimals = 1, signed = TRUE), row_height = 66L, bar_padding = 0.2, font_size = "14px", panel_columns = 2L,
    groups = lapply(seq_along(gid), \(i) list(id = gid[i], label = labs[i])),
    data = bar_data(setNames(data.frame(group = d$grp, name = d$q, value = d$v), c("group", "name", "value")), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = d$order))
  q5 <- function(g) round(d$v[d$grp == g & d$q == "Q5"], 3)
  list(spec = spec, csv = d, summary = list(latest_observation = ym(ctx$lf), window_from = ym(from), window_months = w$growth_months, q5_year1 = q5(gid[1]), q5_year2 = q5(gid[2]), q5_recent = q5("recent")))
}
build_quintile_3m <- function(ctx, ch) {
  m <- quintile_3m(ctx$emp, ctx$shq, ctx$cfg$windows$series_start_year); need_rows(m, "the quintile 3-month series")
  w <- reshape(m, idvar = "date", timevar = "nc_quintile", direction = "wide"); names(w) <- sub("^jg\\.", "", names(w)); w <- w[order(w$date), ]; keys <- Q_LEVELS
  cols <- ctx$cfg$display$quintile_colors
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Three-month average job gain, summed over each quintile's industries (thousands).",
    caption = credit(ctx, " Unweighted quintiles."), series = lapply(seq_along(keys), \(i) list(key = keys[i], label = keys[i], color = cols[i])),
    facets = quintile_facets(keys, cols), legend = list(), facet_columns = 2L, panel_height = 250L,
    y = list(decimals = 0, signed = TRUE, domain = shared_domain(unlist(w[keys]))), vlines = list(list(date = ctx$cfg$markers$enforcement_start, label = format(as.Date(ctx$cfg$markers$enforcement_start), "%b %Y"), color = "#888888")),
    windows = window_max(w$date[1]), default_window = "max", data = rows_of(w, keys))
  list(spec = spec, csv = w, summary = list(latest_observation = ym(ctx$lf)))
}
build_q5_breadth <- function(ctx, ch) {
  b <- q5_breadth(ctx$emp, ctx$shq, ctx$cfg$windows$series_start_year); need_rows(b, "Q5 breadth")
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Industries with positive three-month average job growth (% of the quintile).",
    caption = credit(ctx, paste0(" ", sum(ctx$shq$nc_quintile == Q_LEVELS[5]), " industries.")), series = list(list(key = "pct_positive", label = "Industries growing", color = ctx$cfg$display$quintile_colors[5])),
    y = list(suffix = "%", decimals = 0, domain = c(0, 100)), show_latest = TRUE, ref_lines = list(list(value = 50, label = "50%", color = "#888888", label_at = "start")),
    vlines = list(list(date = ctx$cfg$markers$enforcement_start, label = format(as.Date(ctx$cfg$markers$enforcement_start), "%b %Y"), color = "#888888")), windows = window_max(b$date[1]), default_window = "max", data = rows_of(b, "pct_positive"))
  list(spec = spec, csv = b, summary = list(latest_observation = ym(ctx$lf), latest_pct_positive = round(b$pct_positive[nrow(b)], 3)))
}
build_quintile_periods <- function(ctx, ch) {
  q <- quintile_periods(ctx$emp, ctx$shq, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(q, "quintile periods"); pl <- period_labels(ctx)
  q$name <- short_q(q$nc_quintile); q$order <- match(q$name, short_q(Q_LEVELS))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average jobs added per month, summed over each quintile's industries (thousands).",
    caption = credit(ctx, " Unweighted quintiles."), color = ctx$cfg$display$quintile_colors[1], y = list(decimals = 1, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(data.frame(group = q$period, name = q$name, value = q$avg), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = q$order))
  list(spec = spec, csv = q, summary = list(latest_observation = ym(ctx$lf), q5_p1 = round(q$avg[q$period == "p1" & q$name == "Q5"], 3), q5_p2 = round(q$avg[q$period == "p2" & q$name == "Q5"], 3)))
}
build_gov_private <- function(ctx, ch) {
  g <- gov_private(ctx$agg, ctx$p1s, ctx$p1e, ctx$p2s); need_rows(g, "government and private"); pl <- period_labels(ctx)
  l <- rbind(data.frame(group = g$period, name = "Total private", value = g$private, order = 1), data.frame(group = g$period, name = "Government", value = g$government, order = 2))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average jobs added per month by sector (thousands).",
    caption = paste0("BLS CES, seasonally adjusted. Government is total nonfarm minus total private. ", ctx$cfg$display$byline, "."),
    color = ctx$cfg$display$palette$navy, y = list(decimals = 0, signed = TRUE), groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = paste0("Oct 2025–", format(max(ctx$agg$date), "%b %Y")))),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = g, summary = list(latest_observation = ym(max(ctx$agg$date)), private_p1 = round(g$private[g$period == "p1"], 3), private_p2 = round(g$private[g$period == "p2"], 3), government_p2 = round(g$government[g$period == "p2"], 3)))
}
build_ed_health <- function(ctx, ch) {
  d <- ed_health_split(ctx$emp, ctx$agg, ctx$p1s, ctx$p1e, ctx$p2s); need_rows(d, "education and health split"); pl <- period_labels(ctx)
  l <- rbind(data.frame(group = d$period, name = "Private ed & health", value = d$ed_health, order = 1), data.frame(group = d$period, name = "All other private", value = d$other, order = 2))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average private jobs added per month by component (thousands).",
    caption = credit(ctx), color = ctx$cfg$display$palette$navy, y = list(decimals = 0, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(ctx$lf)))
}
build_supersector <- function(ctx, ch) {
  s <- supersector_periods(ctx$emp, ctx$shares, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(s, "supersectors"); pl <- period_labels(ctx)
  s$name <- sprintf("%s (%.0f%% NC)", sub("Private education and health services", "Private ed & health", sub("Professional and business services", "Prof & business services", sub("Trade, transportation, and utilities", "Trade, transp. & utilities", s$supersector_name))), s$wtd_nc)
  l <- rbind(data.frame(group = "p1", name = s$name, value = s$p1), data.frame(group = "p2", name = s$name, value = s$p2)); l$order <- rep(seq_len(nrow(s)), 2)
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average jobs added per month by supersector (thousands). NC is the employment-weighted non-citizen share.",
    caption = credit(ctx, " Ordered by improvement."), color = ctx$cfg$display$palette$navy, y = list(decimals = 1, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = s, summary = list(latest_observation = ym(ctx$lf), supersectors = nrow(s)))
}
# Wage growth acceleration, rolling: year-over-year growth of the quintile's employment-weighted average hourly earnings at the newest wage month W, minus the same measure
# 12 months earlier (percentage points). params.measure: ahe_nonsup (production and nonsupervisory, April graphic 7) or ahe_all (all employees, graphic 8);
# params.min_industries names the config.yml reporting-count cap (150 and 190). Recomputed on current data: no parity with the published post.
build_wage_accel <- function(ctx, ch) {
  measure <- ch$params$measure %||% "ahe_nonsup"; capn <- ctx$cfg$rules[[ch$params$min_industries %||% "min_industries_nonsup_wages"]]
  w <- weighted_by_quintile(ctx$aux[[measure]], ctx$emp, ctx$shq, capn, "avg_wage")
  acc <- wage_acceleration_rolling(wage_yoy(w, "avg_wage")); need_rows(acc, "wage acceleration"); acc$name <- short_q(acc$nc_quintile); W <- acc$W[1]; Wp <- acc$W_prev[1]
  who <- if (identical(measure, "ahe_all")) "all employees" else "production and nonsupervisory workers"
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = paste0("Change in year-over-year growth of hourly earnings over 12 months, ", who, " (pp)."),
    caption = credit_recomputed(ctx), color = ctx$cfg$display$quintile_colors[5], y = list(decimals = 2, signed = TRUE), row_height = 66L, bar_padding = 0.2, font_size = "14px", panel_columns = 1L,
    groups = list(list(id = "accel", label = paste0(format(W, "%b %Y"), " minus ", format(Wp, "%b %Y"), " (pp)"))),
    data = bar_data(data.frame(group = "accel", name = acc$name, value = acc$accel), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.2f", r$value), " pp"), order = match(acc$name, short_q(Q_LEVELS))))
  list(spec = spec, csv = acc, summary = list(latest_observation = ym(W), compared_with = ym(Wp), q5_accel_pp = round(acc$accel[acc$name == "Q5"], 4), q1_accel_pp = round(acc$accel[acc$name == "Q1"], 4)))
}
# Year-over-year growth of the employment-weighted average hourly earnings (production and nonsupervisory), one panel per quintile on a shared scale. April graphic 6.
build_wage_growth <- function(ctx, ch) {
  w <- weighted_by_quintile(ctx$aux$ahe_nonsup, ctx$emp, ctx$shq, ctx$cfg$rules$min_industries_nonsup_wages, "avg_wage"); cap <- attr(w, "cap")
  y <- wage_yoy(w, "avg_wage"); y <- y[y$date >= as.Date(paste0(ctx$cfg$windows$series_start_year, "-01-01")) & !is.na(y$yoy), ]; need_rows(y, "wage growth")
  d <- reshape(y[, c("date", "nc_quintile", "yoy")], idvar = "date", timevar = "nc_quintile", direction = "wide"); names(d) <- sub("^yoy\\.", "", names(d)); d <- d[order(d$date), ]; keys <- Q_LEVELS; cols <- ctx$cfg$display$quintile_colors
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Year-over-year change in employment-weighted average hourly earnings (%).",
    caption = credit_recomputed(ctx), series = lapply(seq_along(keys), \(i) list(key = keys[i], label = keys[i], color = cols[i])),
    facets = quintile_facets(keys, cols), legend = list(), facet_columns = 2L, panel_height = 250L, y = list(suffix = "%", decimals = 1, domain = shared_domain(unlist(d[keys]))),
    vlines = list(list(date = ctx$cfg$markers$enforcement_start, label = format(as.Date(ctx$cfg$markers$enforcement_start), "%b %Y"), color = "#888888")), windows = window_max(d$date[1]), default_window = "max", data = rows_of(d, keys))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(cap)))
}
# Employment-weighted average weekly hours, production and nonsupervisory, one panel per quintile with its own scale (April graphic 9 frees the y axis). 
build_hours <- function(ctx, ch) {
  h <- weighted_by_quintile(ctx$aux$hours_nonsup, ctx$emp, ctx$shq, ctx$cfg$rules$min_industries_nonsup_wages, "avg_hours"); cap <- attr(h, "cap")
  h <- h[h$date >= as.Date(paste0(ctx$cfg$windows$series_start_year, "-01-01")), ]; need_rows(h, "weekly hours")
  d <- reshape(h[, c("date", "nc_quintile", "avg_hours")], idvar = "date", timevar = "nc_quintile", direction = "wide"); names(d) <- sub("^avg_hours\\.", "", names(d)); d <- d[order(d$date), ]; keys <- Q_LEVELS; cols <- ctx$cfg$display$quintile_colors
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Employment-weighted average weekly hours, production and nonsupervisory workers.",
    caption = credit_recomputed(ctx), series = lapply(seq_along(keys), \(i) list(key = keys[i], label = keys[i], color = cols[i])),
    facets = quintile_facets(keys, cols), legend = list(), facet_columns = 2L, panel_height = 250L, y = list(decimals = 1),
    vlines = list(list(date = ctx$cfg$markers$enforcement_start, label = format(as.Date(ctx$cfg$markers$enforcement_start), "%b %Y"), color = "#888888")), windows = window_max(d$date[1]), default_window = "max", data = rows_of(d, keys))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(cap)))
}

# April Table 1: industries per quintile, non-citizen share range, share of jobs. Uses the renderer's table type (collections/jobs/decisions/g2.md schema).
build_quintile_table <- function(ctx, ch) {
  t <- quintile_table(ctx$emp, ctx$shq, ctx$lf); need_rows(t, "the quintile table")
  # Two decimals on the range: at one decimal Q4's maximum and Q5's minimum both print 12.3% and the quintiles look like they overlap (the cut sits between 12.3 and 12.3).
  rng <- do.call(rbind, lapply(Q_LEVELS, function(q) { x <- ctx$shq$acs_pct_noncitizen[ctx$shq$nc_quintile == q]; data.frame(min2 = round(min(x), 2), max2 = round(max(x), 2)) })); t$min_nc <- rng$min2; t$max_nc <- rng$max2
  spec <- list(schema = 1L, id = ch$id, type = "table", title = ch$title_neutral, subtitle = "Industries per quintile, non-citizen share range, and share of jobs in the matched industries.",
    caption = credit(ctx, " Unweighted quintiles."), row_key = "quintile", row_header = "Non-citizen quintile",
    columns = list(list(key = "n", label = "Industries", decimals = 0), list(key = "min_nc", label = "Min share", decimals = 2, suffix = "%"),
                   list(key = "max_nc", label = "Max share", decimals = 2, suffix = "%"), list(key = "pct_jobs", label = "Share of jobs", decimals = 1, suffix = "%")),
    rows = lapply(seq_len(nrow(t)), \(i) list(quintile = t$nc_quintile[i], n = t$n[i], min_nc = t$min_nc[i], max_nc = t$max_nc[i], pct_jobs = t$pct_jobs[i])))
  list(spec = spec, csv = t, summary = list(latest_observation = ym(ctx$lf), industries = sum(t$n), q5_pct_jobs = t$pct_jobs[5]))
}

BUILDERS <- list(slowdown_scatter = build_slowdown_scatter, rebound_scatter = build_rebound_scatter, growth_by_quintile = build_growth_by_quintile, quintile_3m = build_quintile_3m,
  q5_breadth = build_q5_breadth, quintile_periods = build_quintile_periods, gov_private = build_gov_private, ed_health = build_ed_health, supersector = build_supersector, wage_accel = build_wage_accel, wage_growth = build_wage_growth, hours = build_hours, quintile_table = build_quintile_table)

make_context <- function(run, cfg, root) {
  shares <- load_shares(file.path(root, "collections/immigration", cfg$shares$file), cfg$shares$sha256)
  emp <- run$employment; lf <- latest_full_month(emp, cfg$rules$min_industries_full_month)
  # The posts join on industry code AND name. If the join drops an industry (a renamed series, a missing code) the quintiles and every chart would quietly use fewer
  # than the frozen 249, so refuse and name the codes.
  kept <- unique(with_shares(emp[emp$date == lf, ], shares)$industry_code); dropped <- setdiff(shares$industry_code, kept)
  if (length(dropped)) stop(length(dropped), " of ", nrow(shares), " shares industries are not in the CES employment data at the latest full month (", format(lf, "%Y-%m"), ") after joining on code and name: ", paste(dropped, collapse = ", "), call. = FALSE)
  aux <- split(run$aux[, c("industry_code", "industry_name", "date", "value")], run$aux$measure)
  list(cfg = cfg, shares = shares, n_industries = nrow(shares), shq = add_quintiles(shares, unlist(cfg$rules$quintile_probs)), emp = trim_to_full(emp, lf), agg = run$aggregates, aux = aux, lf = lf,
       p1s = as.Date(cfg$periods$p1$start), p1e = as.Date(cfg$periods$p1$end), p2s = as.Date(cfg$periods$p2$start))
}
