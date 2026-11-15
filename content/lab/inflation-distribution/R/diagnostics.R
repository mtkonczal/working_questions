# Offline diagnostics for the distribution basket. Nothing here is read by the artifact.

# Rebuild the BEA table 2.4.5 line tree for one month from additivity and trace the gap between
# total PCE (line 1) and the sum of the Dallas components to the specific lines responsible.
#
# BEA publishes no parent codes in the flat file, so the tree is inferred: a line's children are the
# consecutive following sub-trees whose signed values add up to the line (lines labelled "Less:" are
# subtracted). Lines past `last_tree_line` are BEA memorandum aggregates (e.g. "PCE excluding food")
# and are not part of the additive tree. A line is only treated as a parent when the arithmetic
# closes within `tol` (millions of dollars, rounding); otherwise it is a leaf. This is a diagnostic,
# not a rule of the exporter.
pce_gap_trace <- function(spend, dallas_lines, month, last_tree_line = 342L, tol = 5) {
  x <- spend[spend$date == as.Date(month) & spend$LineNo <= last_tree_line, c('LineNo', 'SeriesLabel', 'Value')]
  x <- x[!duplicated(x$LineNo), ]; x <- x[order(x$LineNo), ]; x$Value[is.na(x$Value)] <- 0
  n <- nrow(x); sgn <- ifelse(grepl('^Less:', x$SeriesLabel), -1, 1)
  memo <- new.env()
  node <- function(i) {  # -> list(kids, end); end is the last row index inside i's subtree
    key <- as.character(i); if (!is.null(memo[[key]])) return(memo[[key]])
    kids <- integer(); s <- 0; j <- i + 1L; res <- list(kids = integer(), end = i)
    # A few children subtract ("Less:" lines) or are negative (employee reimbursement), so a partial
    # sum can overshoot the parent before the subtracting child closes it. Keep consuming siblings
    # while the sum is short, or while the next line subtracts, or within 5% overshoot.
    while (j <= n && abs(s - x$Value[i]) > tol && (s <= 1.05 * abs(x$Value[i]) + tol || sgn[j] < 0)) {
      nj <- node(j); kids <- c(kids, j); s <- s + sgn[j] * x$Value[j]; j <- nj$end + 1L
    }
    if (length(kids) && abs(s - x$Value[i]) <= tol) res <- list(kids = kids, end = j - 1L)
    memo[[key]] <- res; res
  }
  isd <- x$LineNo %in% dallas_lines
  cover <- function(i) {  # Dallas-covered value of i's subtree, signed as it enters its parent's sum
    if (isd[i]) return(x$Value[i])
    k <- node(i)$kids; if (!length(k)) return(0)
    sum(vapply(k, function(c) sgn[c] * cover(c), numeric(1)))
  }
  rows <- list()
  # Report the highest node whose whole subtree holds no Dallas line (a fully uncovered block);
  # path_sign carries "Less:" signs down so contributions add to the root gap.
  walk <- function(i, path_sign) {
    g <- x$Value[i] - cover(i)
    if (abs(g) <= tol) return(invisible())
    k <- node(i)$kids
    if (isd[i] || !length(k) || cover(i) == 0) {
      rows[[length(rows) + 1L]] <<- data.frame(line = x$LineNo[i], label = x$SeriesLabel[i], value = x$Value[i],
        contribution = path_sign * g, in_dallas = isd[i], stringsAsFactors = FALSE)
    } else for (c in k) walk(c, path_sign * sgn[c])
  }
  walk(1L, 1)
  out <- if (length(rows)) do.call(rbind, rows) else data.frame()
  total <- x$Value[1]; sum177 <- sum(x$Value[isd])
  # Dallas lines with a Dallas ancestor would be double counted in the 177-line sum.
  dbl <- integer()
  mark <- function(i, under) { if (isd[i] && under) dbl <<- c(dbl, x$LineNo[i]); u <- under || isd[i]; for (c in node(i)$kids) mark(c, u) }
  mark(1L, FALSE)
  list(month = as.Date(month), total = total, sum_dallas = sum177, gap = total - sum177, gap_pct = 100 * (total - sum177) / total,
       lines = out, double_counted_lines = dbl, residual_unexplained = (total - sum177) - sum(out$contribution))
}

# Weight dating test (CPI). Does the relative importance dated month t serve as the BASE for month
# t's change (end of t-1 share), or is it the END-of-month-t share? Test: with the base weight month
# at t-k+offset, the base-weighted mean of item changes should reproduce the All items change.
#   offset 0: weight dated t-k is the base for the window (dated = end-of-month share)
#   offset 1: weight dated t-k+1 is the base (dated = base for that month's change)
# Everything is unadjusted and un-annualized here, so that the identity
# sum_i RI_i(base) * pct_change_i = pct_change(All items) is not disturbed by seasonal adjustment
# or by compounding. Items are renormalized over those included, as in the method.
cpi_weight_dating_test <- function(m, windows = WINDOWS, offsets = c(0L, 1L), min_covered = WEIGHT_FLOOR) {
  months <- as.Date(paste0(m$months, '-01')); rows <- list()
  for (k in windows) for (off in offsets) for (t in seq_along(months)) {
    s <- slice_reference(m, months[t], k, weight_offset = off)
    hl <- headline_rate(m, months[t], k)
    # slice_reference uses the seasonal rule; re-run unadjusted for this test
    si <- slice_items(m, months[t], k, weight_offset = off, force_type = 'unadjusted')
    it <- si$items; if (!nrow(it) || !is.finite(si$ctx$base_total)) next
    # The identity only holds for the true base weights; skip slices that fell back to an earlier weight month.
    if (!identical(si$ctx$weight_month, si$ctx$weight_month_requested)) next
    cov <- sum(it$base_weight) / si$ctx$base_total
    hu <- m$index[[m$headline$unadjusted]]; hp <- match(month_label(month_shift(months[t], -k)), m$months)
    if (is.na(hp) || !is.finite(hu[t]) || !is.finite(hu[hp])) next
    lin_head <- hu[t] / hu[hp] - 1
    lin_pred <- sum(it$weight * ((1 + it$rate)^(k / 12) - 1))
    rows[[length(rows) + 1L]] <- data.frame(window = k, offset = off, month = m$months[t], covered = cov,
      n_items = nrow(it), headline = lin_head, predicted = lin_pred, error_pp = 100 * (lin_pred - lin_head))
  }
  r <- do.call(rbind, rows); r <- r[r$covered >= min_covered, ]
  summ <- do.call(rbind, lapply(split(r, list(r$window, r$offset)), function(d) data.frame(window = d$window[1], offset = d$offset[1],
    months = nrow(d), mean_abs_error_pp = mean(abs(d$error_pp)), rmse_pp = sqrt(mean(d$error_pp^2)), mean_error_pp = mean(d$error_pp),
    max_abs_error_pp = max(abs(d$error_pp)))))
  rownames(summ) <- NULL
  list(detail = r, summary = summ[order(summ$window, summ$offset), ])
}

# ---- Dallas Fed comparison helpers (diagnostics only; the exporter's rules are unchanged) ----------
# Asymmetric weighted trimmed mean with fractional boundary items, same mechanics as
# weighted_trimmed_mean() but with separate lower and upper weight shares.
weighted_trimmed_mean_asym <- function(rate, weight, lower, upper) {
  o <- order(rate); r <- rate[o]; w <- weight[o]; hi <- cumsum(w); lo <- hi - w
  keep <- pmax(0, pmin(hi, 1 - upper) - pmax(lo, lower))
  if (sum(keep) <= 0) return(NA_real_)
  sum(keep * r) / sum(keep)
}
# Dallas' own rule (tidyusmacro::getDallasTrimPCE): an item is trimmed only if it lies ENTIRELY inside
# the lower alpha or upper beta share (cum weight < alpha, or previous cum weight >= 1 - beta);
# boundary items are kept whole. Trimmed mean = weighted mean of the kept items.
dallas_hard_trimmed_mean <- function(rate, weight, lower = 0.24, upper = 0.31) {
  o <- order(rate); r <- rate[o]; w <- weight[o]; cw <- cumsum(w); pw <- cw - w
  keep <- !(cw < lower | pw >= 1 - upper)
  sum(w[keep] * r[keep]) / sum(w[keep])
}
# Dallas two-period average weights for the change into month t: half the share of q_t * P_(t-1)
# and half the share of q_(t-1) * P_(t-1), where q = nominal / price. All items must be present.
# Returns data.frame(item, rate (un-annualized 1-month change), weight) or NULL.
dallas_month_items <- function(m, month) {
  month <- as.Date(month); p <- match(month_label(month), m$months); b <- match(month_label(month_shift(month, -1)), m$months)
  if (is.na(p) || is.na(b)) return(NULL)
  ids <- m$items$id[m$items$kind != 'headline']
  P1 <- vapply(ids, function(i) m$index[[i]][p], 1); P0 <- vapply(ids, function(i) m$index[[i]][b], 1)
  N1 <- vapply(ids, function(i) m$weights[[i]][p], 1); N0 <- vapply(ids, function(i) m$weights[[i]][b], 1)
  if (any(!is.finite(c(P1, P0, N1, N0))) || any(c(P1, P0) <= 0)) return(NULL)
  n1 <- (N1 / P1) * P0; n2 <- (N0 / P0) * P0
  w <- 0.5 * n1 / sum(n1) + 0.5 * n2 / sum(n2); w <- w / sum(w)
  data.frame(item = ids, rate = P1 / P0 - 1, weight = w, stringsAsFactors = FALSE)
}
