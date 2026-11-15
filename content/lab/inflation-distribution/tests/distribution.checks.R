# Method checks from distribution.md ("Checks that must pass"). Offline except the optional --fred flag.
# Run from the repo root:
#   Rscript content/lab/inflation-distribution/tests/distribution.checks.R CPI_RUN PCE_RUN [--fred]
# Prints diagnostics; stops (non-zero exit) when a stated tolerance fails.
suppressPackageStartupMessages({library(dplyr)})
args <- commandArgs(TRUE)
cpi_run <- args[1]; pce_run <- args[2]; use_fred <- '--fred' %in% args; only_5b <- '--only-5b' %in% args
root <- normalizePath('.'); piece <- file.path(root, 'content/lab/inflation-distribution')
source(file.path(piece, 'R/export.R')); source(file.path(piece, 'R/diagnostics.R'))
options(width = 170, digits = 5)

# Runs go through the exporter's own guard: hashes, verification flags, and the stale-run rule
# (CPI run 19a4 is 'stale' only for effect_12m_nsa, an input the exporter does not read).
cpi_run_obj <- load_verified(root, 'cpi', cpi_run); pce_run_obj <- load_verified(root, 'pce', pce_run)
cat('tolerated CPI inputs:', paste(cpi_run_obj$tolerated_inputs, collapse = ', '), '\n')
M <- list(CPI = prepare_cpi(cpi_run_obj), PCE = prepare_pce(pce_run_obj))
fails <- character()
check <- function(ok, msg) { cat(if (ok) '  PASS ' else '  FAIL ', msg, '\n'); if (!ok) fails <<- c(fails, msg) }

cat('\n=== 1. Leaf weights (uncovered remainder = total - sum of leaf weights) ===\n')
for (nm in names(M)) {
  cv <- weight_coverage(M[[nm]]); cv <- cv[is.finite(cv$total), ]; cv$year <- substr(cv$month, 1, 4)
  cat('\n', nm, ': ', nrow(cv), ' months with weights, ', cv$month[1], ' to ', tail(cv$month, 1), '\n', sep = '')
  print(as.data.frame(cv |> group_by(year) |> summarise(months = n(), leaves_min = min(n_leaves), leaves_max = max(n_leaves),
    leaf_sum_min = min(leaf_weight / total * 100), leaf_sum_max = max(leaf_weight / total * 100),
    remainder_min_pct = min(remainder_share) * 100, remainder_max_pct = max(remainder_share) * 100, .groups = 'drop')), digits = 4, row.names = FALSE)
  if (nm == 'CPI') {
    gaps <- weight_coverage(M$CPI); gaps <- gaps[gaps$month >= cv$month[1] & !is.finite(gaps$total), 'month']
    cat('CPI months inside the weighted span with no published weights:', paste(gaps, collapse = ', '), '\n')
    # Stated tolerance: leaves never exceed 100 + 0.05 (published rounding) and leave at most 5 points uncovered.
    check(max(cv$leaf_weight / cv$total * 100) <= 100.05, 'CPI leaf weights never exceed 100 (+0.05 rounding)')
    check(max(cv$remainder_share) * 100 <= 5, sprintf('CPI uncovered remainder <= 5 points in every month (max %.2f at %s)', max(cv$remainder_share) * 100, cv$month[which.max(cv$remainder_share)]))
  } else {
    check(max(abs(cv$remainder_share)) * 100 <= 0.6, sprintf('PCE 177-line weights within 0.6%% of total PCE in every month (max abs %.3f%% at %s)', max(abs(cv$remainder_share)) * 100, cv$month[which.max(abs(cv$remainder_share))]))
  }
}

if (!only_5b) {
cat('\n=== 2. CPI weight dating (offset 0: weight dated t-k is the base; offset 1: weight dated t-k+1) ===\n')
dt <- cpi_weight_dating_test(M$CPI); print(dt$summary, row.names = FALSE)
w <- merge(dt$detail[dt$detail$offset == 0, c('window', 'month', 'error_pp')], dt$detail[dt$detail$offset == 1, c('window', 'month', 'error_pp')], by = c('window', 'month'), suffixes = c('0', '1'))
print(aggregate(share_months_offset1_closer ~ window, transform(w, share_months_offset1_closer = abs(error_pp1) < abs(error_pp0)), mean), row.names = FALSE)
win <- dt$summary |> group_by(window) |> slice_min(mean_abs_error_pp, n = 1) |> pull(offset)
check(all(win == CPI_WEIGHT_OFFSET), paste0('winning offset in every window = ', paste(win, collapse = ','), '; code uses ', CPI_WEIGHT_OFFSET))

cat('\n=== 3. Weighted mean of item changes vs headline (slices passing the 90% floor) ===\n')
hl <- list()
for (nm in names(M)) { m <- M[[nm]]; months <- as.Date(paste0(m$months, '-01'))
  for (k in WINDOWS) for (t in seq_along(months)) {
    s <- slice_reference(m, months[t], k); if (!s$available || !is.finite(s$headline)) next
    hl[[length(hl) + 1L]] <- data.frame(measure = nm, window = k, month = m$months[t], headline = s$headline, mean = s$weighted_mean,
      linear_err_pp = 100 * (((1 + s$weighted_mean)^(k / 12) - 1) - ((1 + s$headline)^(k / 12) - 1)), annualized_err_pp = 100 * (s$weighted_mean - s$headline), n = s$n_items, fallback = s$weight_fallback, weight_month = s$weight_month)
  } }
hl <- do.call(rbind, hl)
cat('Slices that used a fallback weight month (reported separately below):', sum(hl$fallback), '\n'); print(as.data.frame(hl[hl$fallback, c('measure','window','month','weight_month','linear_err_pp','n')]), row.names = FALSE)
hl_all <- hl; hl <- hl[!hl$fallback, ]
tab <- hl |> group_by(measure, window) |> summarise(slices = n(), first = min(month), last = max(month),
  linear_mae_pp = mean(abs(linear_err_pp)), linear_max_pp = max(abs(linear_err_pp)), linear_bias_pp = mean(linear_err_pp),
  annualized_mae_pp = mean(abs(annualized_err_pp)), annualized_max_pp = max(abs(annualized_err_pp)), .groups = 'drop')
print(as.data.frame(tab), digits = 4, row.names = FALSE)
cat('\nlinear = error in the un-annualized k-month change (the accounting identity); annualized = weighted mean of annualized item rates minus annualized headline (includes the convexity of compounding dispersed monthly changes).\n')
cat('Latest available slice per measure and window:\n')
print(as.data.frame(hl |> group_by(measure, window) |> slice_max(month, n = 1) |> select(measure, window, month, headline, mean, linear_err_pp, annualized_err_pp, n)), digits = 4, row.names = FALSE)
saveRDS(hl, file.path(tempdir(), 'headline_repro.rds'))

}
cat('\n=== 4. PCE gap: total PCE (line 1) minus the 177 Dallas components, traced to lines ===\n')
spend <- pce_run_obj$tables[pce_run_obj$tables$TableId == 'U20405', ]; dl <- tidyusmacro::dallasTrimPCEcomponents$line_no
latest_pce <- tail(M$PCE$months, 1)
for (mo in c(latest_pce, '2025-09', '2020-09', '2010-09', '2000-09')) {
  tr <- pce_gap_trace(spend, dl, paste0(mo, '-01'))
  cat('\n', mo, ': total ', format(tr$total, big.mark = ','), ', sum of 177 ', format(tr$sum_dallas, big.mark = ','), ', gap ', format(tr$gap, big.mark = ','), ' = ', sprintf('%.3f%%', tr$gap_pct),
      '; tree closed: ', nrow(tr$lines) > 0 && !(nrow(tr$lines) == 1 && tr$lines$line == 1), '; double-counted Dallas lines: ', length(tr$double_counted_lines), '; unexplained rounding: ', tr$residual_unexplained, '\n', sep = '')
  if (nrow(tr$lines)) print(tr$lines, row.names = FALSE)
}
tr <- pce_gap_trace(spend, dl, paste0(latest_pce, '-01'))
check(abs(tr$residual_unexplained) <= 10 && all(tr$lines$line %in% c(145, 333)) && nrow(tr$lines) == 2, 'latest-month PCE gap fully traced to lines 145 and 333 (plus rounding <= 10 million)')

cat('\n=== 5. Trimmed mean (symmetric, weighted) vs Dallas Fed published trimmed mean ===\n')
m <- M$PCE; months <- as.Date(paste0(m$months, '-01')); months <- months[months >= as.Date('1985-01-01')]
trims <- c(0.20, 0.25, 0.275, 0.30)
tm <- do.call(rbind, lapply(c(1L, 12L), function(k) do.call(rbind, lapply(months, function(d) {
  s <- slice_reference(m, d, k); if (!s$available) return(NULL)
  data.frame(window = k, date = d, mean = s$weighted_mean, median = s$weighted_median,
    t20 = weighted_trimmed_mean(s$items$rate, s$items$weight, .20), t25 = weighted_trimmed_mean(s$items$rate, s$items$weight, .25),
    t275 = weighted_trimmed_mean(s$items$rate, s$items$weight, .275), t30 = weighted_trimmed_mean(s$items$rate, s$items$weight, .30))
}))))
if (use_fred) {
  # The only network call in this piece. Used for this comparison alone, never by the exporter.
  fred <- tidyusmacro::getFRED(dallas_12m = 'PCETRIM12M159SFRBDAL', dallas_1m_ann = 'PCETRIM1M158SFRBDAL')
  saveRDS(fred, file.path(tempdir(), 'dallas_fred.rds')); print(utils::head(fred, 3)); print(utils::tail(fred, 3))
  fred$date <- as.Date(fred$date)
  for (cfg in list(list(k = 12L, col = 'dallas_12m'), list(k = 1L, col = 'dallas_1m_ann'))) {
    d <- merge(tm[tm$window == cfg$k, ], fred[c('date', cfg$col)], by = 'date'); d$dallas <- d[[cfg$col]] / 100; d <- d[is.finite(d$dallas), ]
    cat('\nWindow ', cfg$k, ' months, ', nrow(d), ' months ', format(min(d$date)), ' to ', format(max(d$date)), '; Dallas series ', cfg$col, '\n', sep = '')
    out <- do.call(rbind, lapply(c('mean', 'median', 't20', 't25', 't275', 't30'), function(v) data.frame(measure = v,
      mean_abs_diff_pp = 100 * mean(abs(d[[v]] - d$dallas)), rmse_pp = 100 * sqrt(mean((d[[v]] - d$dallas)^2)), bias_pp = 100 * mean(d[[v]] - d$dallas),
      correlation = cor(d[[v]], d$dallas), max_abs_diff_pp = 100 * max(abs(d[[v]] - d$dallas)))))
    print(out, row.names = FALSE, digits = 4)
    l <- d[d$date == max(d$date), ]; cat('Latest', format(l$date), ': Dallas', sprintf('%.2f%%', 100 * l$dallas), '| mean', sprintf('%.2f%%', 100 * l$mean), '| median', sprintf('%.2f%%', 100 * l$median),
      '| trim20', sprintf('%.2f%%', 100 * l$t20), '| trim25', sprintf('%.2f%%', 100 * l$t25), '| trim27.5', sprintf('%.2f%%', 100 * l$t275), '| trim30', sprintf('%.2f%%', 100 * l$t30), '\n')
  }
} else cat('(skipped: pass --fred to compare with the Dallas Fed series)\n')

cat('\n=== 5b. Dallas-style comparison: monthly trims (lower 24%, upper 31%), then compounding ===\n')
if (use_fred) {
  months1 <- as.Date(paste0(M$PCE$months, '-01')); months1 <- months1[months1 >= as.Date('1978-01-01')]
  mt <- do.call(rbind, lapply(months1, function(d) {
    s <- slice_reference(M$PCE, d, 1); dm <- dallas_month_items(M$PCE, d)
    if (!s$available || is.null(dm)) return(NULL)
    ann <- function(x) (1 + x)^12 - 1
    data.frame(date = d,
      ours_frac = weighted_trimmed_mean_asym(s$items$rate, s$items$weight, .24, .31),         # our base weights, fractional boundaries
      ours_hard = dallas_hard_trimmed_mean(s$items$rate, s$items$weight),                      # our base weights, Dallas hard rule
      dallas_w  = ann(dallas_hard_trimmed_mean(dm$rate, dm$weight)),                           # Dallas two-period weights, hard rule (annualized)
      dallas_w_frac = ann(weighted_trimmed_mean_asym(dm$rate, dm$weight, .24, .31)))
  }))
  fred$date <- as.Date(fred$date)
  stat <- function(x, y) c(n = length(x), mean_abs_diff_pp = 100 * mean(abs(x - y)), bias_pp = 100 * mean(x - y), rmse_pp = 100 * sqrt(mean((x - y)^2)),
                           correlation = cor(x, y), max_abs_pp = 100 * max(abs(x - y)))
  d <- merge(mt, fred[c('date', 'dallas_1m_ann', 'dallas_12m')], by = 'date'); d$dal1 <- d$dallas_1m_ann / 100
  cat('\n(1)/(3) 1-month annualized, vs PCETRIM1M158SFRBDAL, ', nrow(d), ' months ', format(min(d$date)), ' to ', format(max(d$date)), '\n', sep = '')
  t1 <- do.call(rbind, lapply(c('ours_frac', 'ours_hard', 'dallas_w', 'dallas_w_frac'), function(v) data.frame(variant = v, t(stat(d[[v]], d$dal1)))))
  print(t1, row.names = FALSE, digits = 4)
  l <- d[d$date == max(d$date), ]; cat('Latest ', format(l$date), ': Dallas ', sprintf('%.2f%%', 100 * l$dal1), ' | ours_frac ', sprintf('%.2f%%', 100 * l$ours_frac), ' | ours_hard ', sprintf('%.2f%%', 100 * l$ours_hard),
      ' | dallas_w ', sprintf('%.2f%%', 100 * l$dallas_w), ' | dallas_w_frac ', sprintf('%.2f%%', 100 * l$dallas_w_frac), '\n', sep = '')
  # (2) compound 12 consecutive monthly trimmed means (each de-annualized) and compare with the 12-month Dallas series.
  full <- merge(data.frame(date = months1), mt, by = 'date', all.x = TRUE)
  comp <- function(v) { u <- (1 + full[[v]])^(1 / 12); n <- nrow(full); out <- rep(NA_real_, n)
    for (i in 12:n) { z <- u[(i - 11):i]; if (!anyNA(z)) out[i] <- prod(z) - 1 }; out }
  for (v in c('ours_frac', 'ours_hard', 'dallas_w', 'dallas_w_frac')) full[[paste0(v, '_12')]] <- comp(v)
  d12 <- merge(full, fred[c('date', 'dallas_12m')], by = 'date'); d12$dal12 <- d12$dallas_12m / 100; d12 <- d12[is.finite(d12$dal12) & is.finite(d12$ours_frac_12), ]
  cat('\n(2)/(3) 12 compounded monthly trimmed means vs PCETRIM12M159SFRBDAL, ', nrow(d12), ' months ', format(min(d12$date)), ' to ', format(max(d12$date)), '\n', sep = '')
  t12 <- do.call(rbind, lapply(c('ours_frac_12', 'ours_hard_12', 'dallas_w_12', 'dallas_w_frac_12'), function(v) data.frame(variant = v, t(stat(d12[[v]], d12$dal12)))))
  print(t12, row.names = FALSE, digits = 4)
  l <- d12[d12$date == max(d12$date), ]; cat('Latest ', format(l$date), ': Dallas ', sprintf('%.2f%%', 100 * l$dal12), ' | ours_frac ', sprintf('%.2f%%', 100 * l$ours_frac_12), ' | ours_hard ', sprintf('%.2f%%', 100 * l$ours_hard_12),
      ' | dallas_w ', sprintf('%.2f%%', 100 * l$dallas_w_12), ' | dallas_w_frac ', sprintf('%.2f%%', 100 * l$dallas_w_frac_12), '\n', sep = '')
  print(utils::tail(d12[c('date', 'dal12', 'ours_frac_12', 'dallas_w_12')], 6), row.names = FALSE, digits = 4)
} else cat('(skipped: pass --fred)\n')

cat('\n=== 6. Latest month per measure and window: items, coverage, weight month used ===\n')
lt <- do.call(rbind, lapply(names(M), function(nm) { m <- M[[nm]]; d <- as.Date(paste0(tail(m$months, 1), '-01'))
  do.call(rbind, lapply(WINDOWS, function(k) { s <- slice_reference(m, d, k)
    data.frame(measure = nm, month = s$month, window = k, items = s$n_items, covered_pct = round(100 * s$covered_weight_share, 1), available = s$available,
      weight_month_used = s$weight_month, weight_month_requested = s$weight_month_requested, fallback = s$weight_fallback)})) }))
print(lt, row.names = FALSE)
lt2 <- do.call(rbind, lapply(c('2026-08', '2026-09', '2026-10'), function(mo) { s <- slice_reference(M$CPI, as.Date(paste0(mo, '-01')), 12)
  data.frame(measure = 'CPI', month = mo, window = 12L, items = s$n_items, covered_pct = round(100 * s$covered_weight_share, 1), available = s$available, weight_month_used = s$weight_month, weight_month_requested = s$weight_month_requested, fallback = s$weight_fallback) }))
print(lt2, row.names = FALSE)

cat('\n')
if (length(fails)) { cat('CHECK FAILURES:\n', paste0(' - ', fails, collapse = '\n'), '\n'); quit(status = 1) }
cat('All stated checks passed.\n')
