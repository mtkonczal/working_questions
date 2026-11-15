# Schema 2 exporter and R reference calculations for the weighted inflation-distribution piece.
# Method: distribution.md at the repo root (agreed 2026-11-14). Offline only.
#
# The artifact stores INPUTS, never results: item dictionary, index levels exactly as published
# (CPI adjusted and unadjusted separately), and expenditure weights per item and month. Rates and
# every view are computed downstream, by `slice_reference()` here and by the page later.
# Never read value_interp. No interpolation, no bridging, no positional lags.

SCHEMA_VERSION  <- 2L
WINDOWS         <- c(1L, 3L, 6L, 12L)
WEIGHT_FLOOR    <- 0.90          # a slice is unavailable below this covered base-period weight share
OER_CLASS       <- 'SEHC'        # owners' equivalent rent: use the class, not its single stratum SEHC01
# Fixed histogram bins, left-closed [lo, hi), open-ended tails. Annualized decimal rates.
HISTOGRAM_EDGES <- c(-Inf, round(seq(-0.10, 0.20, by = 0.01), 10), Inf)
# CPI weight dating: which published month's relative importance is the base for a k-month change
# ending in month t. base month = t - k + CPI_WEIGHT_OFFSET. Settled by cpi_weight_dating_test()
# in R/diagnostics.R; offset 1 won in every window (the weight dated month t is the base for
# month t's change, i.e. the end-of-month t-1 share). Evidence in distribution_results.md.
CPI_WEIGHT_OFFSET <- 1L

month_shift <- function(date, k) {
  x <- as.POSIXlt(as.Date(date)); x$mon <- x$mon + k; as.Date(x)
}
month_label <- function(date) format(as.Date(date), '%Y-%m')
assert_unique <- function(x, keys) {
  if (anyDuplicated(x[keys])) stop('Duplicate source key: ', paste(keys, collapse = ', '))
}

# ---------------------------------------------------------------------------------------------
# Source loading (unchanged behaviour)
# ---------------------------------------------------------------------------------------------
# Inputs this exporter actually reads, per collection. A run whose manifest status is 'stale' because
# of OTHER required inputs is tolerated (loudly, and recorded in metadata). PCE: no tolerance; every
# required input counts as read, so a stale PCE run always fails.
EXPORTER_READS <- list(cpi = c('index_sa', 'index_nsa', 'weight_1m'), pce = NULL)

# Pure manifest check (testable without files). Returns the tolerated missing inputs (character).
check_run_manifest <- function(m, collection, run_id) {
  if (!identical(m$run_id, run_id) || isTRUE(m$rehearsal))
    stop(collection, ': run must be complete, identified, non-rehearsal')
  if (!isTRUE(m$verification$replay_from_raw_matches) || !isTRUE(m$verification$saved_table_reloads_identically))
    stop(collection, ': run verification missing/failed')
  if (identical(m$status, 'complete')) return(character())
  reads <- EXPORTER_READS[[collection]]
  inputs <- m$inputs
  present <- vapply(inputs, function(i) isTRUE(i$present), logical(1)); names(present) <- vapply(inputs, function(i) as.character(i$input), character(1))
  required <- vapply(inputs, function(i) isTRUE(i$required), logical(1))
  missing <- names(present)[required & !present]
  why <- paste0('status ', m$status, if (length(missing)) paste0('; missing required inputs: ', paste(missing, collapse = ', ')))
  # Tolerate only: status 'stale', a collection with a declared read list, every input we read present,
  # and at least one missing required input, all of them inputs we do not read.
  if (!identical(m$status, 'stale') || is.null(reads) || !length(missing) || !all(reads %in% names(present)) ||
      !all(present[reads]) || any(missing %in% reads))
    stop(collection, ': run must be complete, identified, non-rehearsal (', why, ')')
  message('!! RUN GUARD: ', collection, ' run ', run_id, ' is "stale". Tolerating missing required input(s) this exporter does not read: ',
          paste(missing, collapse = ', '), '. Inputs read (', paste(reads, collapse = ', '), ') are present.')
  missing
}

load_verified <- function(root, collection, run_id) {
  # Both modules export load_run/verify_run_hashes. Isolate their namespaces.
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, 'collections/_shared/R/utils.R'), env)
  sys.source(file.path(root, 'collections', collection, 'R/snapshot.R'), env)
  dir <- file.path(root, 'collections', collection, 'data/runs', run_id)
  if (!dir.exists(dir)) stop(collection, ': saved run not found: ', run_id)
  bad <- env$verify_run_hashes(dir)
  if (length(bad)) stop(collection, ': hash mismatch: ', paste(bad, collapse = ', '))
  run <- env$load_run(root, run_id)
  run$tolerated_inputs <- check_run_manifest(run$manifest, collection, run_id)
  run
}

# ---------------------------------------------------------------------------------------------
# Measure model. One list per measure; the artifact JSON is this list serialized.
#   months        chr 'YYYY-MM' grid, ascending, no gaps
#   items         data.frame: id, code, name, kind, line (PCE), unadjusted, adjusted (series ids; NA if none)
#   index         named list: series id -> numeric vector aligned to months (NA = not published)
#   weights       named list: item id -> numeric vector aligned to months (NA = not a weighted leaf that month)
#   weight_total  numeric vector aligned to months: the denominator of the weight share
#   headline      list(id, unadjusted, adjusted) series ids of the all-items aggregate
# ---------------------------------------------------------------------------------------------
align_to_grid <- function(dates, values, grid) {
  out <- rep(NA_real_, length(grid))
  out[match(month_label(dates), month_label(grid))] <- values
  out
}

# CPI leaves for each month. `w`: one row per item and month with a published weight.
# Leaves are SE strata (6 characters) and SE expenditure classes (4 characters) without a weighted
# stratum that month. Intermediate SE aggregates (5 characters, e.g. SEEEC) are dropped. OER uses
# the class SEHC rather than the stratum SEHC01. Strata are leaves even when their class has no
# weight that month (SEHP01-04). Never invent a price; shortfalls versus a class weight are left as
# uncovered remainder.
cpi_leaves <- function(w) {
  w <- w[!is.na(w$weight) & grepl('^SE', w$item_code) & nchar(w$item_code) %in% c(4L, 6L), ]
  cls <- w[nchar(w$item_code) == 4L, ]; st <- w[nchar(w$item_code) == 6L, ]
  st_class <- substr(st$item_code, 1L, 4L)
  classes_with_strata <- unique(paste(st$date, st_class))
  cls_key <- paste(cls$date, cls$item_code)
  cls$leaf <- !(cls_key %in% classes_with_strata) | cls$item_code == OER_CLASS
  st$leaf  <- !(st_class == OER_CLASS & paste(st$date, st_class) %in% cls_key)
  cls$kind <- 'class'; st$kind <- 'stratum'
  out <- rbind(cls, st); out <- out[out$leaf, c('item_code', 'item_name', 'date', 'weight', 'kind')]
  out[order(out$item_code, out$date), ]
}

prepare_cpi <- function(run) {
  x <- run$cpi
  # Regular monthly series for the US city average only. M13 (annual average), semiannual S0x rows
  # and other areas are excluded. Seasonal U = unadjusted (published weights live on these rows).
  x <- x[x$area_code == '0000' & x$periodicity_code == 'R' & grepl('^M(0[1-9]|1[0-2])$', x$period) & !is.na(x$date), ]
  assert_unique(x, c('series_id', 'date'))
  if (!all(x$seasonal %in% c('S', 'U'))) stop('CPI seasonal flag changed')
  u <- x[x$seasonal == 'U', ]; s <- x[x$seasonal == 'S', ]
  ref <- as.Date(paste0(run$manifest$reference_month, '-01'))
  w <- u[!is.na(u$weight) & u$date <= ref, c('item_code', 'item_name', 'date', 'weight')]
  leaves <- cpi_leaves(w)
  # Grid: 12 months before the first weighted month (index denominators only) .. reference month.
  months <- seq(month_shift(min(w$date), -12L), ref, by = 'month')
  # One series per item and seasonal flag; fail loudly otherwise.
  one_series <- function(d) {
    z <- unique(d[c('item_code', 'series_id')])
    if (anyDuplicated(z$item_code)) stop('CPI: an item has several series ids')
    stats::setNames(z$series_id, z$item_code)
  }
  u_id <- one_series(u); s_id <- one_series(s)
  nm <- unique(leaves[c('item_code', 'item_name')])
  if (anyDuplicated(nm$item_code)) stop('CPI: item code carries several names')
  kinds <- tapply(leaves$kind, leaves$item_code, function(k) paste(sort(unique(k)), collapse = '/'))
  codes <- sort(nm$item_code)
  items <- data.frame(id = codes, code = codes, name = nm$item_name[match(codes, nm$item_code)],
                      kind = unname(kinds[codes]), line = NA_integer_,
                      unadjusted = unname(u_id[codes]), adjusted = unname(s_id[codes]), stringsAsFactors = FALSE)
  if (anyNA(items$unadjusted)) stop('CPI: leaf without an unadjusted series')
  head_row <- data.frame(id = 'SA0', code = 'SA0', name = 'All items', kind = 'headline', line = NA_integer_,
                         unadjusted = unname(u_id['SA0']), adjusted = unname(s_id['SA0']), stringsAsFactors = FALSE)
  items <- rbind(items, head_row)
  series_ids <- unique(stats::na.omit(c(items$unadjusted, items$adjusted)))
  rows <- x[x$series_id %in% series_ids & x$date >= min(months) & x$date <= ref & !is.na(x$value), ]
  index <- lapply(stats::setNames(series_ids, series_ids), function(sid) {
    r <- rows[rows$series_id == sid, ]; align_to_grid(r$date, r$value, months)
  })
  weights <- lapply(stats::setNames(codes, codes), function(cd) {
    r <- leaves[leaves$item_code == cd, ]; align_to_grid(r$date, r$weight, months)
  })
  tot <- w[w$item_code == 'SA0', ]
  list(months = month_label(months), items = items, index = index, weights = weights,
       weight_total = align_to_grid(tot$date, tot$weight, months),
       headline = list(id = 'SA0', unadjusted = unname(u_id['SA0']), adjusted = unname(s_id['SA0'])),
       series_rule = 'cpi', weight_units = 'relative importance, percent of all items',
       weight_offset = CPI_WEIGHT_OFFSET, reference_month = month_label(ref))
}

prepare_pce <- function(run, dallas = tidyusmacro::dallasTrimPCEcomponents) {
  tb <- run$tables
  d <- as.data.frame(dallas)
  if (nrow(d) != 177L || anyDuplicated(d$series_code)) stop('PCE: Dallas component list changed (expected 177 unique codes)')
  price <- tb[tb$TableId == 'U20404', ]; spend <- tb[tb$TableId == 'U20405', ]
  # Price: match on series code; line number and label are cross-checks against the saved run.
  pk <- unique(price[c('SeriesCode', 'LineNo', 'SeriesLabel')])
  hit <- merge(d, pk, by.x = 'series_code', by.y = 'SeriesCode')
  ok <- stats::aggregate(cbind(line = hit$line_no == hit$LineNo, label = hit$bea_label == hit$SeriesLabel) ~ series_code, hit, any)
  if (nrow(ok) != 177L || !all(ok$line) || !all(ok$label)) stop('PCE: Dallas code/line/label do not match the saved run')
  # Spending: BEA line numbers are shared by tables 2.4.4U and 2.4.5U. Match on line number and
  # require the same label (the code differs: ...RG price vs ...RC spending, LA/IA exceptions).
  sk <- unique(spend[c('SeriesCode', 'LineNo', 'SeriesLabel')])
  if (anyDuplicated(sk$LineNo)) stop('PCE: spending line number is not unique')
  sm <- sk[match(d$line_no, sk$LineNo), ]
  if (anyNA(sm$LineNo) || any(sm$SeriesLabel != d$bea_label)) stop('PCE: Dallas spending lines do not match saved labels')
  # Repeated table appearances of one price code must agree exactly per month, then collapse.
  pr <- price[price$SeriesCode %in% d$series_code, ]
  dis <- stats::aggregate(Value ~ SeriesCode + date, pr, function(v) length(unique(v)))
  if (any(dis$Value != 1L)) stop('PCE repeated table appearances disagree; nothing exported')
  pr <- unique(pr[c('SeriesCode', 'date', 'Value')]); assert_unique(pr, c('SeriesCode', 'date'))
  sp <- spend[spend$LineNo %in% d$line_no, c('LineNo', 'date', 'Value')]; assert_unique(sp, c('LineNo', 'date'))
  ref <- as.Date(paste0(run$manifest$reference_month, '-01'))
  months <- seq(as.Date('1976-01-01'), ref, by = 'month')   # first rate month 1977-01 needs 12 months of denominators
  items <- data.frame(id = d$series_code, code = d$series_code, name = d$bea_label, kind = 'line', line = d$line_no,
                      unadjusted = NA_character_, adjusted = d$series_code, stringsAsFactors = FALSE)
  items <- rbind(items, data.frame(id = 'DPCERG', code = 'DPCERG', name = 'Personal consumption expenditures', kind = 'headline',
                                   line = 1L, unadjusted = NA_character_, adjusted = 'DPCERG', stringsAsFactors = FALSE))
  hp <- price[price$LineNo == 1L & price$SeriesCode == 'DPCERG', c('date', 'Value')]; hs <- spend[spend$LineNo == 1L, c('date', 'Value')]
  if (!nrow(hp) || !nrow(hs)) stop('PCE: line 1 (total PCE) missing')
  assert_unique(hp, 'date'); assert_unique(hs, 'date')
  index <- lapply(stats::setNames(items$adjusted, items$adjusted), function(sid) {
    r <- if (sid == 'DPCERG') hp else { q <- pr[pr$SeriesCode == sid, ]; data.frame(date = q$date, Value = q$Value) }
    r <- r[!is.na(r$Value) & r$date >= min(months) & r$date <= ref, ]; align_to_grid(r$date, r$Value, months)
  })
  weights <- lapply(stats::setNames(seq_len(nrow(d)), d$series_code), function(i) {
    r <- sp[sp$LineNo == d$line_no[i] & !is.na(sp$Value), ]; r <- r[r$date >= min(months) & r$date <= ref, ]
    align_to_grid(r$date, r$Value, months)
  })
  hs <- hs[!is.na(hs$Value) & hs$date >= min(months) & hs$date <= ref, ]
  list(months = month_label(months), items = items, index = index, weights = weights,
       weight_total = align_to_grid(hs$date, hs$Value, months),
       headline = list(id = 'DPCERG', unadjusted = NA_character_, adjusted = 'DPCERG'),
       series_rule = 'single', weight_units = 'nominal PCE, $ millions (share = item / total PCE line 1)',
       weight_offset = 0L, reference_month = month_label(ref))
}

# ---------------------------------------------------------------------------------------------
# R reference calculation. Plain and deterministic; the page JavaScript is later tested against it.
# ---------------------------------------------------------------------------------------------
index_rate <- function(num, den, k) (num / den)^(12 / k) - 1     # annualized; k = 12 is the actual change

# Series type for a window. CPI: 12-month uses unadjusted for every item (what BLS publishes);
# 1, 3 and 6 months use seasonally adjusted where both endpoints are published, else unadjusted.
# PCE has a single (seasonally adjusted) price series per line.
slice_values <- function(m, id_row, pos, base_pos, k, force_type = NULL) {
  get <- function(sid) if (is.na(sid)) c(NA_real_, NA_real_) else c(m$index[[sid]][pos], m$index[[sid]][base_pos])
  ok  <- function(v) all(is.finite(v)) && all(v > 0)
  u <- get(id_row$unadjusted); a <- get(id_row$adjusted)
  if (identical(m$series_rule, 'single')) return(if (ok(a)) list(v = a, type = 'adjusted') else NULL)
  if (identical(force_type, 'unadjusted')) return(if (ok(u)) list(v = u, type = 'unadjusted') else NULL)  # diagnostics only
  if (k == 12L) return(if (ok(u)) list(v = u, type = 'unadjusted') else NULL)
  if (ok(a)) return(list(v = a, type = 'adjusted'))
  if (ok(u)) return(list(v = u, type = 'unadjusted'))
  NULL
}

# Items included in the slice for `month` and window `k`. The base weight month is t-k+weight_offset,
# falling back to the latest earlier month with published weights (see below). Returns data.frame(item, name, rate, series,
# base_weight, weight) with weight renormalized over included items, plus the slice-level context.
slice_items <- function(m, month, k, weight_offset = m$weight_offset, force_type = NULL) {
  month <- as.Date(month); lab <- month_label(month)
  pos <- match(lab, m$months); base_pos <- match(month_label(month_shift(month, -k)), m$months)
  wpos <- match(month_label(month_shift(month, -k + weight_offset)), m$months)
  empty <- data.frame(item = character(), name = character(), rate = numeric(), series = character(),
                      base_weight = numeric(), weight = numeric(), stringsAsFactors = FALSE)
  ctx <- list(month = lab, window = k, base_total = NA_real_, weight_month = NA_character_, weight_month_requested = NA_character_)
  if (is.na(pos) || is.na(base_pos) || is.na(wpos)) return(list(items = empty, ctx = ctx))
  ctx$weight_month_requested <- m$months[wpos]
  # Whole-month gap rule: when the base weight month has no published weights at all (the entire month
  # is absent, e.g. CPI 2025-10 and 2025-11), use the most recent EARLIER month that has weights. Never
  # look forward. An item missing inside a month that does have weights is simply excluded, as before.
  while (wpos >= 1L && !is.finite(m$weight_total[wpos])) wpos <- wpos - 1L
  if (wpos < 1L) return(list(items = empty, ctx = ctx))
  ctx$weight_month <- m$months[wpos]
  ctx$base_total <- m$weight_total[wpos]
  it <- m$items[m$items$kind != 'headline', ]; rows <- vector('list', nrow(it))
  for (i in seq_len(nrow(it))) {
    w0 <- m$weights[[it$id[i]]][wpos]
    if (!is.finite(w0) || w0 <= 0) next                 # needs a base-period weight
    sv <- slice_values(m, it[i, ], pos, base_pos, k, force_type)
    if (is.null(sv)) next                               # needs both published, positive endpoints
    rows[[i]] <- data.frame(item = it$id[i], name = it$name[i], rate = index_rate(sv$v[1], sv$v[2], k),
                            series = sv$type, base_weight = w0, stringsAsFactors = FALSE)
  }
  out <- do.call(rbind, rows); if (is.null(out)) return(list(items = empty, ctx = ctx))
  if (any(!is.finite(out$rate))) stop('Non-finite computed index ratio')
  out$weight <- out$base_weight / sum(out$base_weight)
  list(items = out, ctx = ctx)
}

headline_rate <- function(m, month, k) {
  month <- as.Date(month); pos <- match(month_label(month), m$months); bp <- match(month_label(month_shift(month, -k)), m$months)
  if (is.na(pos) || is.na(bp)) return(NA_real_)
  h <- m$headline; sid <- if (identical(m$series_rule, 'single') || k < 12L) h$adjusted else h$unadjusted
  v <- c(m$index[[sid]][pos], m$index[[sid]][bp])
  if (!all(is.finite(v)) || any(v <= 0)) return(NA_real_)
  index_rate(v[1], v[2], k)
}

# Weighted median: lower weighted median. Sort ascending by (rate, item id); first item whose
# cumulative renormalized weight reaches 0.5. No interpolation.
weighted_median <- function(rate, weight) {
  o <- order(rate); cw <- cumsum(weight[o]); rate[o][which(cw >= 0.5 - 1e-12)[1]]
}
# Symmetric weighted trimmed mean: drop `trim` of the weight from each tail (boundary items are cut
# fractionally), then take the weighted mean of what remains.
weighted_trimmed_mean <- function(rate, weight, trim) {
  o <- order(rate); r <- rate[o]; w <- weight[o]
  hi <- cumsum(w); lo <- hi - w
  keep <- pmax(0, pmin(hi, 1 - trim) - pmax(lo, trim))
  if (sum(keep) <= 0) return(NA_real_)
  sum(keep * r) / sum(keep)
}

slice_reference <- function(m, month, k, threshold = 0.03, trim = 0.25, edges = HISTOGRAM_EDGES,
                            weight_offset = m$weight_offset) {
  s <- slice_items(m, month, k, weight_offset); it <- s$items
  covered <- if (nrow(it) && is.finite(s$ctx$base_total) && s$ctx$base_total > 0) sum(it$base_weight) / s$ctx$base_total else 0
  available <- covered >= WEIGHT_FLOOR
  out <- list(measure = NULL, month = s$ctx$month, window = k, threshold = threshold, trim = trim,
              items = it, n_items = nrow(it), covered_weight_share = covered, available = available,
              headline = headline_rate(m, month, k), weight_month = s$ctx$weight_month, weight_month_requested = s$ctx$weight_month_requested,
              weight_fallback = !is.na(s$ctx$weight_month) && s$ctx$weight_month != s$ctx$weight_month_requested)
  na <- NA_real_
  out$weighted_mean <- if (nrow(it)) sum(it$weight * it$rate) else na
  out$weighted_median <- if (nrow(it)) weighted_median(it$rate, it$weight) else na
  out$trimmed_mean <- if (nrow(it)) weighted_trimmed_mean(it$rate, it$weight, trim) else na
  out$n_above <- sum(it$rate > threshold); out$weight_share_above <- if (nrow(it)) sum(it$weight[it$rate > threshold]) else na
  bin <- if (nrow(it)) findInterval(it$rate, edges, left.open = FALSE, rightmost.closed = FALSE) else integer()
  nb <- length(edges) - 1L
  out$histogram <- data.frame(lo = edges[-length(edges)], hi = edges[-1],
    count = tabulate(bin, nb), weight_share = vapply(seq_len(nb), function(b) sum(it$weight[bin == b]), numeric(1)))
  out
}

# ---------------------------------------------------------------------------------------------
# Artifact (de)serialization
# ---------------------------------------------------------------------------------------------
model_to_json_list <- function(m) {
  list(months = m$months,
       items = lapply(seq_len(nrow(m$items)), function(i) as.list(m$items[i, , drop = FALSE])),
       index = m$index, weights = m$weights, weight_total = m$weight_total, headline = m$headline,
       series_rule = m$series_rule, weight_units = m$weight_units, weight_offset = m$weight_offset,
       reference_month = m$reference_month)
}
model_from_json_list <- function(j) {
  chr <- function(x) if (is.null(x)) NA_character_ else as.character(x)
  num <- function(v) vapply(v, function(z) if (is.null(z)) NA_real_ else as.numeric(z), numeric(1))
  items <- do.call(rbind, lapply(j$items, function(i) data.frame(id = chr(i$id), code = chr(i$code), name = chr(i$name),
    kind = chr(i$kind), line = if (is.null(i$line)) NA_integer_ else as.integer(i$line), unadjusted = chr(i$unadjusted),
    adjusted = chr(i$adjusted), stringsAsFactors = FALSE)))
  h <- j$headline
  list(months = unlist(j$months), items = items, index = lapply(j$index, num), weights = lapply(j$weights, num),
       weight_total = num(j$weight_total), headline = list(id = chr(h$id), unadjusted = chr(h$unadjusted), adjusted = chr(h$adjusted)),
       series_rule = j$series_rule, weight_units = j$weight_units, weight_offset = as.integer(j$weight_offset),
       reference_month = j$reference_month)
}
read_artifact <- function(dir) {
  j <- jsonlite::fromJSON(file.path(dir, 'distribution.json'), simplifyVector = FALSE)
  if (!identical(as.integer(j$schema), SCHEMA_VERSION)) stop('Artifact schema is not ', SCHEMA_VERSION)
  lapply(j$measures, model_from_json_list)
}

# Per-month CPI/PCE weight coverage: leaf weights, uncovered remainder, item count.
weight_coverage <- function(m) {
  ids <- m$items$id[m$items$kind != 'headline']
  mat <- do.call(cbind, m$weights[ids])
  data.frame(month = m$months, n_leaves = rowSums(is.finite(mat)), leaf_weight = rowSums(mat, na.rm = TRUE),
             total = m$weight_total, stringsAsFactors = FALSE) |>
    transform(remainder = total - leaf_weight, remainder_share = (total - leaf_weight) / total)
}

# ---------------------------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------------------------
export_distribution <- function(root, cpi_run, pce_run, piece = file.path(root, 'content/lab/inflation-distribution'),
                                loader = load_verified) {
  support <- file.path(piece, 'support'); lock <- file.path(piece, '.export-lock')
  if (!dir.create(lock, showWarnings = FALSE)) stop('Another Lab export is running (or stale .export-lock requires review)')
  on.exit(unlink(lock, recursive = TRUE), add = TRUE)
  # Verify every frozen support file (provenance note and the legacy v1 lists); a change must be reviewed.
  sums <- utils::read.delim(file.path(support, 'SHA256SUMS'), sep = ' ', header = FALSE, col.names = c('hash', 'file'))
  hashes <- vapply(sums$file, function(f) digest::digest(file = file.path(support, f), algo = 'sha256', serialize = FALSE), character(1))
  if (any(hashes != sums$hash)) stop('Frozen support hash changed')
  runs <- list(CPI = loader(root, 'cpi', cpi_run), PCE = loader(root, 'pce', pce_run))
  models <- list(CPI = prepare_cpi(runs$CPI), PCE = prepare_pce(runs$PCE))
  data <- list(schema = SCHEMA_VERSION, measures = list()); sources <- list(); coverage <- list()
  for (measure in names(models)) {
    m <- models[[measure]]; run <- runs[[measure]]
    cov <- weight_coverage(m); coverage[[measure]] <- cov
    # CPI leaves are a partition of 100 and can never exceed it (published rounding aside). PCE's 177
    # lines legitimately differ from line 1 in either direction (net foreign travel; see diagnostics).
    if (measure == 'CPI' && any(is.finite(cov$remainder) & cov$leaf_weight > cov$total + 0.05)) stop(measure, ': leaf weights exceed the total')
    data$measures[[measure]] <- model_to_json_list(m)
    sources[[measure]] <- list(run_id = run$manifest$run_id, reference_month = run$manifest$reference_month,
      retrieved_utc = run$manifest$retrieved_utc, items = sum(m$items$kind != 'headline'), manifest_status = run$manifest$status, tolerated_missing_inputs = as.list(run$tolerated_inputs), first_month = m$months[1],
      last_month = tail(m$months, 1), source_sha256 = digest::digest(file = file.path(run$dir, 'SHA256SUMS'), algo = 'sha256', serialize = FALSE))
    latest <- tail(m$months, 1)
    for (k in WINDOWS) {
      s <- slice_reference(m, as.Date(paste0(latest, '-01')), k)
      message(measure, ' ', k, 'm ', latest, ': ', s$n_items, ' items, covered weight ', sprintf('%.1f%%', 100 * s$covered_weight_share), ', weights from ', s$weight_month, if (isTRUE(s$weight_fallback)) paste0(' (requested ', s$weight_month_requested, ' unpublished)') else '',
              if (s$available) '' else ' (UNAVAILABLE under the 90% floor)')
    }
  }
  metadata <- list(schema = SCHEMA_VERSION, spec = 'weighted-calendar-v2', interpolation = FALSE,
    weighting = 'base-period expenditure weights at t-k (CPI relative importance, PCE nominal share), renormalized over included items',
    availability_floor = WEIGHT_FLOOR, windows = WINDOWS, histogram_edges = HISTOGRAM_EDGES[is.finite(HISTOGRAM_EDGES)],
    cpi_weight_offset = CPI_WEIGHT_OFFSET, sources = sources, support_sha256 = as.list(stats::setNames(hashes, sums$file)),
    r_version = R.version.string,
    packages = as.list(vapply(c('dplyr', 'readr', 'jsonlite', 'digest', 'tidyusmacro'), function(p) as.character(utils::packageVersion(p)), character(1))),
    code_sha256 = digest::digest(file = file.path(piece, 'R/export.R'), algo = 'sha256', serialize = FALSE),
    cpi_leaf_remainder_pct = list(max = max(coverage$CPI$remainder_share, na.rm = TRUE) * 100,
                                  months_without_weights = coverage$CPI$month[!is.finite(coverage$CPI$total) & coverage$CPI$month >= coverage$CPI$month[which(is.finite(coverage$CPI$total))[1]]]),
    decisions = c('CPI basket rebuilt each month from published relative-importance weights; leaves per distribution.md section 1.',
      'PCE basket is the 177 Dallas Fed trimmed-mean components, matched on series code with line and label cross-checks.',
      'Windows 1/3/6 use seasonally adjusted CPI where both endpoints exist, else unadjusted; 12 uses unadjusted.',
      'A slice is unavailable below 90% covered base-period weight. No interpolation, no bridging of prices.',
      'When the base weight month has no published weights at all, the most recent earlier month with weights is used (never a later one); each slice reports the weight month used.',
      'A stale run is accepted only when every missing required input is one this exporter does not read (CPI reads index_sa, index_nsa, weight_1m); tolerated inputs are recorded per source.'))
  # Content-addressed immutable outputs + atomic symlink swap preserve last good.
  parent <- file.path(piece, 'artifacts'); dir.create(parent, showWarnings = FALSE)
  stage <- tempfile('.staging-', parent); dir.create(stage); on.exit(unlink(stage, recursive = TRUE), add = TRUE)
  jsonlite::write_json(data, file.path(stage, 'distribution.json'), digits = NA, auto_unbox = TRUE, na = 'null', dataframe = 'rows')
  metadata$distribution_sha256 <- digest::digest(file = file.path(stage, 'distribution.json'), algo = 'sha256', serialize = FALSE)
  jsonlite::write_json(metadata, file.path(stage, 'metadata.json'), digits = NA, auto_unbox = TRUE, pretty = TRUE)
  file.copy(file.path(support, 'PROVENANCE.md'), file.path(stage, 'PROVENANCE.md'))
  id <- substr(digest::digest(file = file.path(stage, 'metadata.json'), algo = 'sha256', serialize = FALSE), 1, 16)
  final <- file.path(parent, paste0('artifact-', id))
  if (!dir.exists(final)) { if (!file.rename(stage, final)) stop('Could not finalize artifact') }
  pointer <- file.path(piece, 'data'); link <- file.path(piece, '.data-next')
  if (dir.exists(pointer) && Sys.readlink(pointer) == '') {
    if (length(list.files(pointer, all.files = TRUE, no.. = TRUE))) stop('data/ must be empty or an artifact symlink')
    unlink(pointer, recursive = TRUE)
  }
  unlink(link); if (!file.symlink(file.path('artifacts', basename(final)), link)) stop('Could not stage data pointer')
  if (!file.rename(link, pointer)) stop('Could not atomically replace data pointer')
  message('LAB ARTIFACT UPDATED: ', basename(final), ' (CPI ', cpi_run, '; PCE ', pce_run, '). Review and publish locally with python3 -m editor lab publish inflation-distribution')
  invisible(metadata)
}
