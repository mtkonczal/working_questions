# Immigration chart builders. Each takes a context (make_context) and a registry entry and returns list(spec, csv, summary).
# Specs use the shared renderer (public/site/renderer.js, schema 1); values are in display units (thousands of jobs, dollars, percent).
# A builder that cannot honestly produce a figure calls stop(); build.R records that as PENDING with the message. Scatters refuse to emit with no rows.
# Chart text (chart-text skill): subtitle = what the axis measures (no month, year or data value), caption = source + caveat + byline.
# Titles are the neutral registry titles; reader-facing headlines are written in the story, not here.

ym <- function(d) format(d, "%Y-%m")
mon <- function(d) format(d, "%B %Y")
credit <- function(ctx, extra = "") paste0("BLS CES, seasonally adjusted, through ", mon(ctx$lf), "; Census ACS 2024 non-citizen share.", extra, " ", ctx$cfg$display$byline, ".")
rows_of <- function(df, keys) lapply(seq_len(nrow(df)), function(i) { r <- list(date = format(df$date[i])); for (k in keys) if (!is.na(df[[k]][i])) r[[k]] <- round(df[[k]][i], 4); r })
period_labels <- function(ctx) c(p1 = ctx$cfg$periods$p1$label, p2 = paste0("Oct 2025–", format(ctx$lf, "%b %Y")))
bar_data <- function(df, group, name, value, tip_fmt, order = NULL) {
  df$order <- order %||% ave(seq_len(nrow(df)), df[[group]], FUN = seq_along)
  lapply(seq_len(nrow(df)), function(i) list(group = df[[group]][i], name = df[[name]][i], value = round(df[[value]][i], 3), order = df$order[i], tip = tip_fmt(df[i, ])))
}
need_rows <- function(df, what) if (!nrow(df)) stop("No rows to draw for ", what, "; refusing to emit an empty chart.", call. = FALSE)
short_q <- function(q) sub(" \\((lowest|highest)\\)", "", as.character(q))

build_slowdown_scatter <- function(ctx, ch) {
  sl <- industry_slowdown(ctx$emp, ctx$shares); need_rows(sl, "the slowdown scatter")
  lab <- sl$acs_pct_noncitizen > 22 | abs(sl$slowdown) > quantile(abs(sl$slowdown), 0.92)       # April post's labeling rule
  spec <- list(schema = 1L, id = ch$id, type = "scatter", title = ch$title_neutral,
    subtitle = "Change in average monthly job growth against non-citizen share of workers. One dot per industry.", caption = credit(ctx, " Slowdown is 2025 minus 2024. Unweighted fit, 95% band."),
    x = list(label = "Non-citizen share of workers (%)", decimals = 0, suffix = "%"), y = list(label = "Change in avg monthly job growth (thousands)", decimals = 1, signed = TRUE),
    color = ctx$cfg$display$palette$coral, fit = TRUE, fit_ci = 0.95,
    data = lapply(seq_len(nrow(sl)), function(i) { r <- list(name = sl$industry_name[i], x = round(sl$acs_pct_noncitizen[i], 3), y = round(sl$slowdown[i], 3)); if (lab[i]) r$label <- TRUE; r }))
  fit <- ols_line(sl$acs_pct_noncitizen, sl$slowdown)
  list(spec = spec, csv = sl[, c("industry_code", "industry_name", "g_2024", "g_2025", "slowdown", "acs_pct_noncitizen")],
       summary = list(latest_observation = ym(ctx$lf), industries = nrow(sl), ols_slope = round(fit[["slope"]], 5), ols_intercept = round(fit[["intercept"]], 5)))
}
build_rebound_scatter <- function(ctx, ch) {
  r <- industry_rebound(ctx$emp, ctx$shares, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(r, "the rebound scatter")
  lab <- r$acs_pct_noncitizen > 20 | abs(r$rebound) > quantile(abs(r$rebound), 0.93, na.rm = TRUE)   # May post's labeling rule
  spec <- list(schema = 1L, id = ch$id, type = "scatter", title = ch$title_neutral,
    subtitle = "Change in average monthly job growth between periods against non-citizen share of workers. One dot per industry.", caption = credit(ctx, paste0(" Rebound is ", period_labels(ctx)[["p2"]], " minus ", period_labels(ctx)[["p1"]], ". Unweighted fit, 95% band.")),
    x = list(label = "Non-citizen share of workers (%)", decimals = 0, suffix = "%"), y = list(label = "Change in avg monthly job growth (thousands)", decimals = 1, signed = TRUE),
    color = ctx$cfg$display$quintile_colors[1], fit = TRUE, fit_ci = 0.95,
    data = lapply(seq_len(nrow(r)), function(i) { x <- list(name = r$industry_name[i], x = round(r$acs_pct_noncitizen[i], 3), y = round(r$rebound[i], 3)); if (lab[i]) x$label <- TRUE; x }))
  fit <- ols_line(r$acs_pct_noncitizen, r$rebound)
  list(spec = spec, csv = r[, c("industry_code", "industry_name", "p1", "p2", "rebound", "acs_pct_noncitizen")],
       summary = list(latest_observation = ym(ctx$lf), industries = nrow(r), ols_slope = round(fit[["slope"]], 5), ols_intercept = round(fit[["intercept"]], 5)))
}
build_growth_by_quintile <- function(ctx, ch) {
  a <- annual_by_quintile(ctx$emp, ctx$shq); s <- since_month(ctx$emp, ctx$shq, ctx$p2s, ctx$lf)
  d <- rbind(data.frame(grp = as.character(a$yr), q = as.character(a$nc_quintile), v = a$avg), data.frame(grp = "since", q = as.character(s$nc_quintile), v = s$avg))
  d$q <- short_q(d$q); labs <- c("2024", "2025", paste0("Since Oct 2025 (to ", format(ctx$lf, "%b %Y"), ")")); gid <- c("2024", "2025", "since"); d$order <- match(d$q, short_q(Q_LEVELS))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average monthly job growth, summed over the industries in each non-citizen quintile (thousands).",
    caption = credit(ctx, paste0(" Quintiles are unweighted cuts of ", ctx$n_industries, " industries.")), color = ctx$cfg$display$quintile_colors[5], y = list(decimals = 1, signed = TRUE),
    groups = lapply(seq_along(gid), \(i) list(id = gid[i], label = labs[i])),
    data = bar_data(setNames(data.frame(group = d$grp, name = d$q, value = d$v), c("group", "name", "value")), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = d$order))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(ctx$lf), q5_2024 = round(d$v[d$grp == "2024" & d$q == "Q5"], 3), q5_2025 = round(d$v[d$grp == "2025" & d$q == "Q5"], 3), q5_since_oct = round(d$v[d$grp == "since" & d$q == "Q5"], 3)))
}
build_quintile_3m <- function(ctx, ch) {
  m <- quintile_3m(ctx$emp, ctx$shq, 2023L); need_rows(m, "the quintile 3-month series")
  w <- reshape(m, idvar = "date", timevar = "nc_quintile", direction = "wide"); names(w) <- sub("^jg\\.", "", names(w)); w <- w[order(w$date), ]; keys <- Q_LEVELS
  cols <- ctx$cfg$display$quintile_colors
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Three-month average job gain, summed over the industries in each non-citizen quintile (thousands).",
    caption = credit(ctx, paste0(" Quintiles are unweighted cuts of ", ctx$n_industries, " industries.")),
    series = lapply(seq_along(keys), \(i) list(key = keys[i], label = keys[i], color = cols[i])),
    facets = lapply(seq_along(keys), \(i) list(id = keys[i], label = keys[i], series = list(list(key = keys[i], label = keys[i], color = cols[i])))), legend = list(), facet_columns = 5L,
    y = list(decimals = 0, signed = TRUE), vlines = list(list(date = "2025-01-01", label = "Jan 2025", color = "#888888")),
    windows = list(list(id = "max", label = paste0("Max (", format(w$date[1], "%b %Y"), ")"), start = NULL)), default_window = "max", data = rows_of(w, keys))
  list(spec = spec, csv = w, summary = list(latest_observation = ym(ctx$lf)))
}
build_q5_breadth <- function(ctx, ch) {
  b <- q5_breadth(ctx$emp, ctx$shq, 2023L); need_rows(b, "Q5 breadth")
  spec <- list(schema = 1L, id = ch$id, type = "line", title = ch$title_neutral, subtitle = "Share of the highest non-citizen quintile's industries with positive three-month average job growth (%).",
    caption = credit(ctx, paste0(" ", sum(ctx$shq$nc_quintile == Q_LEVELS[5]), " industries.")), series = list(list(key = "pct_positive", label = "Industries growing", color = ctx$cfg$display$quintile_colors[5])),
    y = list(suffix = "%", decimals = 0, domain = c(0, 100)), show_latest = TRUE, ref_lines = list(list(value = 50, label = "50%", color = "#888888")),
    windows = list(list(id = "max", label = paste0("Max (", format(b$date[1], "%b %Y"), ")"), start = NULL)), default_window = "max", data = rows_of(b, "pct_positive"))
  list(spec = spec, csv = b, summary = list(latest_observation = ym(ctx$lf), latest_pct_positive = round(b$pct_positive[nrow(b)], 3)))
}
build_quintile_periods <- function(ctx, ch) {
  q <- quintile_periods(ctx$emp, ctx$shq, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(q, "quintile periods"); pl <- period_labels(ctx)
  q$name <- short_q(q$nc_quintile); q$order <- match(q$name, short_q(Q_LEVELS))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average monthly job gain in each period, summed over the industries in each non-citizen quintile (thousands).",
    caption = credit(ctx, paste0(" Quintiles are unweighted cuts of ", ctx$n_industries, " industries.")), color = ctx$cfg$display$quintile_colors[1], y = list(decimals = 1, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(data.frame(group = q$period, name = q$name, value = q$avg), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = q$order))
  list(spec = spec, csv = q, summary = list(latest_observation = ym(ctx$lf), q5_p1 = round(q$avg[q$period == "p1" & q$name == "Q5"], 3), q5_p2 = round(q$avg[q$period == "p2" & q$name == "Q5"], 3)))
}
build_gov_private <- function(ctx, ch) {
  g <- gov_private(ctx$agg, ctx$p1s, ctx$p1e, ctx$p2s); need_rows(g, "government and private"); pl <- period_labels(ctx)
  l <- rbind(data.frame(group = g$period, name = "Total private", value = g$private, order = 1), data.frame(group = g$period, name = "Government", value = g$government, order = 2))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average monthly job gain by sector (thousands).",
    caption = paste0("BLS CES, seasonally adjusted, through ", mon(max(ctx$agg$date)), ". Government is total nonfarm minus total private. ", ctx$cfg$display$byline, "."),
    color = ctx$cfg$display$palette$navy, y = list(decimals = 0, signed = TRUE), groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = paste0("Oct 2025–", format(max(ctx$agg$date), "%b %Y")))),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = g, summary = list(latest_observation = ym(max(ctx$agg$date)), private_p1 = round(g$private[g$period == "p1"], 3), private_p2 = round(g$private[g$period == "p2"], 3), government_p2 = round(g$government[g$period == "p2"], 3)))
}
build_ed_health <- function(ctx, ch) {
  d <- ed_health_split(ctx$emp, ctx$agg, ctx$p1s, ctx$p1e, ctx$p2s); need_rows(d, "education and health split"); pl <- period_labels(ctx)
  l <- rbind(data.frame(group = d$period, name = "Private ed & health", value = d$ed_health, order = 1), data.frame(group = d$period, name = "All other private", value = d$other, order = 2))
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average monthly private job gain by component (thousands).",
    caption = credit(ctx, " Total private runs to the newest month."), color = ctx$cfg$display$palette$navy, y = list(decimals = 0, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = d, summary = list(latest_observation = ym(ctx$lf)))
}
build_supersector <- function(ctx, ch) {
  s <- supersector_periods(ctx$emp, ctx$shares, ctx$p1s, ctx$p1e, ctx$p2s, ctx$lf); need_rows(s, "supersectors"); pl <- period_labels(ctx)
  s$name <- sprintf("%s (%.0f%% NC)", sub("Private education and health services", "Private ed & health", sub("Professional and business services", "Prof & business services", sub("Trade, transportation, and utilities", "Trade, transp. & utilities", s$supersector_name))), s$wtd_nc)
  l <- rbind(data.frame(group = "p1", name = s$name, value = s$p1), data.frame(group = "p2", name = s$name, value = s$p2)); l$order <- rep(seq_len(nrow(s)), 2)
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Average monthly job growth by supersector, with its employment-weighted non-citizen share (thousands).",
    caption = credit(ctx, " Sectors ordered by improvement."), color = ctx$cfg$display$palette$navy, y = list(decimals = 1, signed = TRUE),
    groups = list(list(id = "p1", label = pl[["p1"]]), list(id = "p2", label = pl[["p2"]])),
    data = bar_data(l, "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.1f", r$value), "K a month"), order = l$order))
  list(spec = spec, csv = s, summary = list(latest_observation = ym(ctx$lf), supersectors = nrow(s)))
}
build_wage_accel <- function(ctx, ch) {
  w <- weighted_by_quintile(ctx$aux$ahe_nonsup, ctx$emp, ctx$shq, ctx$cfg$rules$min_industries_nonsup_wages, "avg_wage"); cap <- attr(w, "cap")
  acc <- wage_acceleration(wage_yoy(w, "avg_wage")); need_rows(acc, "wage acceleration")
  acc$name <- short_q(acc$nc_quintile)
  spec <- list(schema = 1L, id = ch$id, type = "category_bar", title = ch$title_neutral, subtitle = "Change in year-over-year growth of production and nonsupervisory hourly earnings (pp).",
    caption = paste0("BLS CES, seasonally adjusted, through ", mon(cap), "; Census ACS 2024 non-citizen share. Employment-weighted; December readings, 2025 minus 2024. ", ctx$cfg$display$byline, "."),
    color = ctx$cfg$display$quintile_colors[5], y = list(decimals = 2, signed = TRUE), groups = list(list(id = "accel", label = "Wage growth acceleration (percentage points)")),
    data = bar_data(data.frame(group = "accel", name = acc$name, value = acc$accel), "group", "name", "value", \(r) paste0(r$name, "\n", sprintf("%+.2f", r$value), " pp"), order = match(acc$name, short_q(Q_LEVELS))))
  list(spec = spec, csv = acc, summary = list(latest_observation = ym(cap), q5_accel_pp = round(acc$accel[acc$name == "Q5"], 4), q1_accel_pp = round(acc$accel[acc$name == "Q1"], 4)))
}

BUILDERS <- list(slowdown_scatter = build_slowdown_scatter, rebound_scatter = build_rebound_scatter, growth_by_quintile = build_growth_by_quintile, quintile_3m = build_quintile_3m,
  q5_breadth = build_q5_breadth, quintile_periods = build_quintile_periods, gov_private = build_gov_private, ed_health = build_ed_health, supersector = build_supersector, wage_accel = build_wage_accel)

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
