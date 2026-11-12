# Immigration and jobs calculations: pure functions on plain tables, ported from the two blog posts
# (blogs_2026_04_noncitizens_by_industry/blog_post_noncitizen_jobs.qmd, blogs_2026_05_tracking_noncitizen_jobs/blog_post_noncitizen_jobs.qmd).
# Every choice that changes what a chart means is named in DECISIONS.md. Tables:
#   emp    industry_code, industry_name, supersector_name, date, value      CES seasonally adjusted employment, thousands, 249 diffusion industries
#   shares industry_code, industry_name, supersector_name, acs_pct_noncitizen   (R/shares.R: nothing else from the frozen file)
#   agg    series ("total_nonfarm" | "total_private"), date, value
#   aux    industry_code, industry_name, date, value                          CES average hourly earnings or weekly hours
# `emp` is trimmed to the latest full month by trim_to_full() before any calculation, as both posts do at load time.
# Units: jobs in thousands, wages in dollars, growth in percent.

Q_LEVELS <- c("Q1 (lowest)", "Q2", "Q3", "Q4", "Q5 (highest)")

# ---- latest full month and quintiles ------------------------------------------------------------------------------------------------------------
# The newest month with at least `min_n` of the industries reporting. Detailed industries lag the headline, so this can be older than the newest jobs-report month.
latest_full_month <- function(emp, min_n = 240) {
  n <- table(emp$date); ok <- as.Date(names(n)[n >= min_n])
  if (!length(ok)) stop("No month has ", min_n, " or more industries reporting.", call. = FALSE)
  max(ok)
}
trim_to_full <- function(emp, lf) emp[emp$date <= lf, , drop = FALSE]

# Unweighted cuts across the industries (not employment-weighted): quantile() type 7 at 20/40/60/80 percent; a share equal to a break goes to the lower group.
quintile_breaks <- function(shares, probs = c(0.2, 0.4, 0.6, 0.8)) stats::quantile(shares$acs_pct_noncitizen, probs = probs, na.rm = TRUE)
add_quintiles <- function(shares, probs = c(0.2, 0.4, 0.6, 0.8)) {
  qb <- quintile_breaks(shares, probs); x <- shares$acs_pct_noncitizen
  shares$nc_quintile <- factor(ifelse(x <= qb[1], Q_LEVELS[1], ifelse(x <= qb[2], Q_LEVELS[2], ifelse(x <= qb[3], Q_LEVELS[3], ifelse(x <= qb[4], Q_LEVELS[4], Q_LEVELS[5])))), levels = Q_LEVELS)
  shares
}
# Industries are matched on code AND name, as in the posts.
with_shares <- function(df, shares) {
  s <- shares[, setdiff(names(shares), "supersector_name"), drop = FALSE]
  merge(df, s, by = c("industry_code", "industry_name"))
}
monthly_change <- function(emp) {
  emp <- emp[order(emp$industry_code, emp$date), ]
  emp$mc <- ave(emp$value, emp$industry_code, FUN = function(v) c(NA, diff(v))); emp
}
months_between <- function(from, to) (as.integer(format(to, "%Y")) - as.integer(format(from, "%Y"))) * 12L + (as.integer(format(to, "%m")) - as.integer(format(from, "%m")))
yr_of <- function(d) as.integer(format(d, "%Y"))
the_quintile_means <- function(x, key, FUN) vapply(split(x, key), FUN, numeric(1))

# ---- April post -----------------------------------------------------------------------------------------------------------------------------------
# Table 1: industries per quintile, min and max non-citizen share, share of jobs at the latest full month.
quintile_table <- function(emp, shares_q, lf) {
  lat <- emp[emp$date == lf, c("industry_code", "value")]; names(lat)[2] <- "employment"
  d <- merge(shares_q, lat, by = "industry_code", all.x = TRUE)
  out <- do.call(rbind, lapply(Q_LEVELS, function(q) { x <- d[d$nc_quintile == q, ]
    data.frame(nc_quintile = q, n = nrow(x), min_nc = round(min(x$acs_pct_noncitizen), 1), max_nc = round(max(x$acs_pct_noncitizen), 1), total_emp = sum(x$employment, na.rm = TRUE)) }))
  out$pct_jobs <- round(out$total_emp / sum(out$total_emp) * 100, 1); out
}
# Average monthly job growth of the industries in 2024 and 2025 (sum of monthly changes divided by months), and the slowdown 2025 minus 2024.
# Returns one row per industry with g_2024, g_2025, slowdown, and the non-citizen share. Graphic 1 scatter.
industry_slowdown <- function(emp, shares, years = c(2024L, 2025L)) {
  d <- monthly_change(emp); d <- d[yr_of(d$date) %in% years, ]; d$yr <- yr_of(d$date)
  g <- aggregate(mc ~ industry_code + industry_name + yr, data = d, FUN = function(v) sum(v, na.rm = TRUE) / length(v), na.action = na.pass)
  w <- reshape(g, idvar = c("industry_code", "industry_name"), timevar = "yr", direction = "wide"); names(w) <- sub("^mc\\.", "g_", names(w))
  w$slowdown <- w[[paste0("g_", years[2])]] - w[[paste0("g_", years[1])]]
  w <- with_shares(w, shares); w[!is.na(w$slowdown) & !is.na(w$acs_pct_noncitizen), ]
}
# Sum over the industries of each quintile of monthly change, averaged over the months of each year: "average monthly job growth" (thousands). Graphic 2.
annual_by_quintile <- function(emp, shares_q, years = c(2024L, 2025L)) {
  d <- with_shares(monthly_change(emp), shares_q); d <- d[yr_of(d$date) %in% years, ]; d$yr <- yr_of(d$date)
  s <- aggregate(mc ~ yr + nc_quintile, data = d, FUN = sum, na.rm = TRUE)
  nm <- aggregate(date ~ yr, data = d, FUN = function(x) length(unique(x))); s <- merge(s, nm, by = "yr")
  s$avg <- s$mc / s$date; s[order(s$yr, s$nc_quintile), c("yr", "nc_quintile", "avg")]
}
# Change in level from `from` to the latest full month divided by the months between them, summed over each quintile's industries.
since_month <- function(emp, shares_q, from, lf) {
  d <- with_shares(emp[emp$date %in% c(from, lf), ], shares_q)
  w <- reshape(d[, c("industry_code", "nc_quintile", "date", "value")], idvar = c("industry_code", "nc_quintile"), timevar = "date", direction = "wide")
  w$change <- w[[paste0("value.", lf)]] - w[[paste0("value.", from)]]
  n <- months_between(from, lf); s <- aggregate(change ~ nc_quintile, data = w, FUN = sum, na.rm = TRUE); s$avg <- s$change / n; s$months <- n; s[, c("nc_quintile", "avg", "months")]
}
# 3-month average job growth, summed over each quintile's industries, from `from_year`. Graphic 3.
quintile_3m <- function(emp, shares_q, from_year = 2023L) {
  d <- with_shares(emp[order(emp$industry_code, emp$date), ], shares_q)
  d <- d[order(d$industry_code, d$date), ]
  d$jg <- ave(d$value, d$industry_code, FUN = function(v) c(rep(NA, 3), (v[-(1:3)] - v[seq_len(length(v) - 3)]) / 3))
  d <- d[yr_of(d$date) >= from_year, ]
  s <- aggregate(jg ~ date + nc_quintile, data = d, FUN = sum, na.rm = TRUE); s[order(s$nc_quintile, s$date), ]
}
# Breadth for Q5: share of Q5 industries with positive 3-month average job growth, from `from_year`. NA growth rows are dropped before counting.
q5_breadth <- function(emp, shares_q, from_year = 2023L, quintile = Q_LEVELS[5]) {
  d <- with_shares(emp[order(emp$industry_code, emp$date), ], shares_q[shares_q$nc_quintile == quintile, ])
  d <- d[order(d$industry_code, d$date), ]
  d$jg3 <- ave(d$value, d$industry_code, FUN = function(v) c(rep(NA, 3), (v[-(1:3)] - v[seq_len(length(v) - 3)]) / 3))
  d <- d[yr_of(d$date) >= from_year & !is.na(d$jg3), ]
  s <- aggregate(jg3 ~ date, data = d, FUN = function(v) sum(v > 0) / length(v) * 100); names(s)[2] <- "pct_positive"; s
}

# ---- wages and hours (April post) ---------------------------------------------------------------------------------------------------------------
# Cap at the newest month with at least `min_n` industries reporting. Employment-weighted average within each quintile, joined to employment of the same month.
capped_date <- function(aux, min_n) { n <- table(aux$date); max(as.Date(names(n)[n >= min_n])) }
weighted_by_quintile <- function(aux, emp, shares_q, min_n, value_name = "avg") {
  cap <- capped_date(aux, min_n); a <- aux[aux$date <= cap, ]
  e <- emp[, c("industry_code", "date", "value")]; names(e)[3] <- "employment"; names(a)[names(a) == "value"] <- "x"
  d <- with_shares(a, shares_q); d <- merge(d, e, by = c("industry_code", "date")); d <- d[!is.na(d$x) & !is.na(d$employment), ]
  s <- do.call(rbind, lapply(split(d, list(d$date, d$nc_quintile), drop = TRUE), function(z) data.frame(date = z$date[1], nc_quintile = z$nc_quintile[1], v = stats::weighted.mean(z$x, z$employment))))
  names(s)[3] <- value_name; s <- s[order(s$nc_quintile, s$date), ]; rownames(s) <- NULL; attr(s, "cap") <- cap; s
}
# Year-over-year percent change of the quintile's employment-weighted average wage (12 months back).
wage_yoy <- function(w, value_name = "avg") {
  w <- w[order(w$nc_quintile, w$date), ]
  w$yoy <- ave(w[[value_name]], w$nc_quintile, FUN = function(v) c(rep(NA, 12), (v[-(1:12)] / v[seq_len(length(v) - 12)] - 1) * 100))
  w
}
# December year-over-year growth in 2024 and 2025 and the acceleration (2025 minus 2024), percentage points.
wage_acceleration <- function(yoy, years = c(2024L, 2025L)) {
  d <- yoy[format(yoy$date, "%m") == "12" & yr_of(yoy$date) %in% years & !is.na(yoy$yoy), ]
  w <- reshape(data.frame(nc_quintile = d$nc_quintile, yr = yr_of(d$date), yoy = d$yoy), idvar = "nc_quintile", timevar = "yr", direction = "wide")
  names(w) <- sub("^yoy\\.", "y", names(w)); w$accel <- w[[paste0("y", years[2])]] - w[[paste0("y", years[1])]]; w[order(w$nc_quintile), ]
}

# ---- May post -------------------------------------------------------------------------------------------------------------------------------------
period_of <- function(date, p1_start, p1_end, p2_start, p2_end = NULL) {
  in2 <- date >= p2_start; if (!is.null(p2_end)) in2 <- in2 & date <= p2_end
  ifelse(date >= p1_start & date <= p1_end, "p1", ifelse(in2, "p2", NA_character_))
}
# Monthly changes of total nonfarm and total private, government = nonfarm minus private; averaged over the two periods (thousands per month).
gov_private <- function(agg, p1_start, p1_end, p2_start) {
  a <- agg[order(agg$series, agg$date), ]; a$mc <- ave(a$value, a$series, FUN = function(v) c(NA, diff(v))); a <- a[!is.na(a$mc), ]
  w <- reshape(a[, c("series", "date", "mc")], idvar = "date", timevar = "series", direction = "wide"); names(w) <- sub("^mc\\.", "", names(w))
  w$private <- w$total_private; w$nonfarm <- w$total_nonfarm; w$government <- w$total_nonfarm - w$total_private
  w$period <- period_of(w$date, p1_start, p1_end, p2_start); w <- w[!is.na(w$period), ]
  out <- aggregate(cbind(private, government, nonfarm) ~ period, data = w, FUN = mean); out$n_months <- as.vector(table(w$period)[out$period]); out
}
# Private education and health (diffusion industries) against all other private (total private minus that subtotal), averaged over the periods.
ed_health_split <- function(emp, agg, p1_start, p1_end, p2_start) {
  mc <- monthly_change(emp); mc <- mc[!is.na(mc$mc), ]
  eh <- aggregate(mc ~ date, data = mc[mc$supersector_name == "Private education and health services", ], FUN = sum, na.rm = TRUE); names(eh)[2] <- "eh_mc"
  tp <- agg[agg$series == "total_private", ]; tp <- tp[order(tp$date), ]; tp$total_mc <- c(NA, diff(tp$value)); tp <- tp[!is.na(tp$total_mc), c("date", "total_mc")]
  d <- merge(tp, eh, by = "date", all.x = TRUE); d$other_mc <- d$total_mc - d$eh_mc; d$period <- period_of(d$date, p1_start, p1_end, p2_start); d <- d[!is.na(d$period), ]
  # Each column is averaged over the months it has (na.rm), as the May post does: totals run to the newest aggregate month, the sector subtotal only to the latest full month.
  out <- aggregate(cbind(total_mc, eh_mc, other_mc) ~ period, data = d, FUN = function(v) mean(v, na.rm = TRUE), na.action = na.pass)
  names(out) <- c("period", "total", "ed_health", "other"); out$n_months <- as.vector(table(d$period)[out$period]); out
}
# Supersector job growth in both periods (sum of the diffusion industries' monthly changes, averaged over months) and the employment-weighted non-citizen share.
# The weights are CES employment at the latest full month (never the shares file's stale `value` column).
supersector_periods <- function(emp, shares, p1_start, p1_end, p2_start, lf) {
  mc <- monthly_change(emp); mc <- mc[!is.na(mc$mc), ]
  sm <- aggregate(mc ~ supersector_name + date, data = mc, FUN = sum, na.rm = TRUE)
  sm$period <- period_of(sm$date, p1_start, p1_end, p2_start, lf); sm <- sm[!is.na(sm$period), ]
  sp <- aggregate(mc ~ supersector_name + period, data = sm, FUN = mean); names(sp)[3] <- "avg_growth"
  lat <- emp[emp$date == lf, c("industry_code", "value")]; names(lat)[2] <- "employment"
  d <- merge(shares, lat, by = "industry_code"); d <- d[!is.na(d$employment), ]
  nc <- do.call(rbind, lapply(split(d, d$supersector_name), function(z) data.frame(supersector_name = z$supersector_name[1], wtd_nc = stats::weighted.mean(z$acs_pct_noncitizen, z$employment))))
  w <- reshape(sp, idvar = "supersector_name", timevar = "period", direction = "wide"); names(w) <- sub("^avg_growth\\.", "", names(w))
  w <- merge(w, nc, by = "supersector_name"); w$improvement <- w$p2 - w$p1; w[order(w$improvement), ]
}
# Change in average monthly job growth between the periods against non-citizen share, one row per industry. Graphic 4 scatter.
industry_rebound <- function(emp, shares, p1_start, p1_end, p2_start, lf) {
  d <- monthly_change(emp); d$period <- period_of(d$date, p1_start, p1_end, p2_start, lf); d <- d[!is.na(d$period), ]
  g <- aggregate(mc ~ industry_code + industry_name + period, data = d, FUN = mean, na.rm = TRUE, na.action = na.pass)
  w <- reshape(g, idvar = c("industry_code", "industry_name"), timevar = "period", direction = "wide"); names(w) <- sub("^mc\\.", "", names(w))
  w$rebound <- w$p2 - w$p1; w <- with_shares(w, shares); w[!is.na(w$rebound) & !is.na(w$acs_pct_noncitizen), ]
}
# Average monthly job gain of each quintile in each period (thousands). Graphic 6.
quintile_periods <- function(emp, shares_q, p1_start, p1_end, p2_start, lf) {
  d <- with_shares(monthly_change(emp), shares_q); d$period <- period_of(d$date, p1_start, p1_end, p2_start, lf); d <- d[!is.na(d$mc) & !is.na(d$period), ]
  t <- aggregate(mc ~ nc_quintile + period + date, data = d, FUN = sum, na.rm = TRUE)
  s <- aggregate(mc ~ nc_quintile + period, data = t, FUN = mean); names(s)[3] <- "avg"; s[order(s$period, s$nc_quintile), ]
}
# Sum over all diffusion industries of the average monthly change in a year (the "private job growth" figure at the head of the April post).
diffusion_total_growth <- function(emp, years = c(2024L, 2025L)) {
  tot <- aggregate(value ~ date, data = emp, FUN = sum); tot <- tot[order(tot$date), ]; tot$mc <- c(NA, diff(tot$value))
  vapply(years, function(y) mean(tot$mc[yr_of(tot$date) == y], na.rm = TRUE), numeric(1))
}

# Ordinary least squares of y on x over all rows, no weights (what ggplot's geom_smooth(method = "lm") draws in both posts, minus its confidence band).
ols_line <- function(x, y) { f <- stats::lm(y ~ x); c(intercept = unname(stats::coef(f)[1]), slope = unname(stats::coef(f)[2])) }

# ---- Rolling windows (user decision 2026-11-11; DECISIONS.md). Everything below is computed from L, the latest full month; nothing is a typed date. -------------------------
add_months <- function(d, k) seq(d, by = paste(k, "months"), length.out = 2)[2]
# Per industry: average monthly change in the `baseline_year` (sum of monthly changes / months) and over the `n` months ending L (change in level from L-n to L, divided by n),
# their difference (the "slowdown": negative = slower than the baseline), and the non-citizen share. Replaces the April post's 2025-minus-2024 for the live page.
industry_vs_baseline <- function(emp, shares, L, n, baseline_year) {
  d <- monthly_change(emp)
  b <- d[yr_of(d$date) == baseline_year, ]; base <- aggregate(mc ~ industry_code + industry_name, data = b, FUN = function(v) sum(v, na.rm = TRUE) / length(v), na.action = na.pass); names(base)[3] <- "g_base"
  start <- add_months(L, -n); r <- d[d$date > start & d$date <= L, ]
  rec <- aggregate(mc ~ industry_code + industry_name, data = r, FUN = function(v) sum(v, na.rm = TRUE) / n, na.action = na.pass); names(rec)[3] <- "g_recent"
  w <- merge(base, rec, by = c("industry_code", "industry_name")); w$change <- w$g_recent - w$g_base
  w <- with_shares(w, shares); w[!is.na(w$change) & !is.na(w$acs_pct_noncitizen), ]
}
# Year-over-year wage growth at the newest month W of the weighted series minus the same measure 12 months earlier, percentage points, per quintile.
# W is the newest month that has employment weights AND at least the reporting-count cap of industries (it can be earlier than L, never later). Replaces the fixed December comparison.
wage_acceleration_rolling <- function(yoy) {
  W <- max(yoy$date[!is.na(yoy$yoy)]); Wp <- add_months(W, -12)
  now <- yoy[yoy$date == W, c("nc_quintile", "yoy")]; prev <- yoy[yoy$date == Wp, c("nc_quintile", "yoy")]
  names(now)[2] <- "y_now"; names(prev)[2] <- "y_prev"; out <- merge(now, prev, by = "nc_quintile"); out$accel <- out$y_now - out$y_prev; out$W <- W; out$W_prev <- Wp
  out[order(out$nc_quintile), ]
}
# Average monthly job growth of total private (aggregates) in a calendar year and over the n months ending `end`.
avg_change_year <- function(series, year) { s <- series[order(series$date), ]; s$mc <- c(NA, diff(s$value)); mean(s$mc[yr_of(s$date) == year], na.rm = TRUE) }
avg_change_ending <- function(series, end, n) { s <- series[order(series$date), ]; (s$value[s$date == end] - s$value[s$date == add_months(end, -n)]) / n }
