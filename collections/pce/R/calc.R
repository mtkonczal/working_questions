# PCE transforms. Pure functions of a saved table extract: no network, no files, no globals.
#
# Source of truth for each rule is the sibling repo BEA-PCE-Inflation-Analysis (see collections/pce/INVENTORY.md and the verbatim
# copies under support/legacy_snapshot/). The empirical definitions are the source's, including the ones the inventory flags.
# Two intended departures, both recorded in DECISIONS.md:
#   * series are selected by SeriesCode + LineNo, never by label (twelve labels sit on two lines of Table 2.4.4U and the source's
#     label grouping runs lag() across them);
#   * the source's positional lags are kept, and assert_contiguous() stops the build if a series skips a month, so a positional
#     lag is always a calendar lag.

seq_months <- function(d, k) { lt <- as.POSIXlt(d); lt$mon <- lt$mon + k; as.Date(lt) }
lag_k <- function(x, k) if (k >= length(x)) rep(NA_real_, length(x)) else c(rep(NA_real_, k), x[seq_len(length(x) - k)])

# Every month between the first and the last date must be present exactly once.
assert_contiguous <- function(dates, what) {
  if (!length(dates)) stop(what, ": no observations.", call. = FALSE)
  if (is.unsorted(dates, strictly = TRUE)) stop(what, ": dates are not strictly increasing (duplicate or unsorted months).", call. = FALSE)
  cal <- seq(dates[1], dates[length(dates)], by = "month")
  if (length(cal) != length(dates) || any(cal != dates)) {
    miss <- cal[!cal %in% dates]
    stop(what, ": monthly dates are not contiguous (missing ", paste(format(utils::head(miss, 6), "%Y-%m"), collapse = ", "),
         if (length(miss) > 6) ", ..." else "", "). Positional lags would not be calendar lags; build stopped.", call. = FALSE)
  }
  invisible(TRUE)
}

# One series, one row per month, selected by table + SeriesCode + LineNo. Stops if the code is not on that line, if BEA has
# renamed it (the label is checked, not used for selection), if a value is missing, or if a month is skipped.
pick_series <- function(tables, table_id, code, line, label, what = code) {
  d <- tables[tables$TableId == table_id & tables$SeriesCode == code & tables$LineNo == line, c("date", "Value", "SeriesLabel")]
  if (!nrow(d)) stop("Series ", code, " is not on line ", line, " of ", table_id, " in this run (", what, ").", call. = FALSE)
  got <- unique(d$SeriesLabel)
  if (length(got) != 1 || !identical(got, label)) stop("Series ", code, " (", table_id, ":", line, ") is labelled '", paste(got, collapse = "' / '"),
    "', expected '", label, "'. BEA may have renamed or moved the line; check config.yml before building.", call. = FALSE)
  d <- d[order(d$date), ]
  if (anyNA(d$Value)) stop("Series ", code, " (", table_id, ":", line, ") has missing values.", call. = FALSE)
  assert_contiguous(d$date, paste0(code, " (", table_id, ":", line, ")"))
  data.frame(date = d$date, Value = d$Value)
}

# tidyusmacro::getPCEInflation (0.3.0) for ONE price series, computed on a clean one-row-per-month series:
#   PCEweight     = nominal PCE of the item / total nominal PCE, same month (Table 2.4.5U)
#   DataValue_P1  = (Value - lag(Value, 1)) / lag(Value, 1)
#   WDataValue_P1 = DataValue_P1 * lag(PCEweight, 1)          (1-month price change x PRIOR month's nominal share)
price_series <- function(tables, cfg, key) {
  s <- cfg$series$price[[key]]; if (is.null(s)) stop("Unknown price series key: ", key)
  tot <- cfg$series$price$total
  p <- pick_series(tables, cfg$tables$price, s$code, s$line, s$label, key)
  n <- pick_series(tables, cfg$tables$nominal, s$nominal_code, s$line, s$label, paste(key, "nominal"))
  t <- pick_series(tables, cfg$tables$nominal, tot$nominal_code, tot$line, tot$label, "total nominal PCE")
  w <- n$Value[match(p$date, n$date)] / t$Value[match(p$date, t$date)]
  p1 <- (p$Value - lag_k(p$Value, 1)) / lag_k(p$Value, 1)
  data.frame(date = p$date, DataValue = p$Value, PCEweight = w, DataValue_P1 = p1, WDataValue_P1 = p1 * lag_k(w, 1))
}

# Context for the builders: every configured series, resolved once, cut off at the reference month.
# A run fetched after a later release still builds the month it was asked for; the manifest records the file's own latest month.
make_context <- function(tables, cfg, root, ref, table_titles = NULL) {
  tables <- tables[tables$date <= ref, ]
  price <- lapply(setNames(nm = names(cfg$series$price)), \(k) price_series(tables, cfg, k))
  real <- lapply(setNames(nm = names(cfg$series$real)), \(k) { s <- cfg$series$real[[k]]; pick_series(tables, cfg$tables$real, s$code, s$line, s$label, paste("real", k)) })
  tot <- cfg$series$price$total
  list(cfg = cfg, root = root, ref = ref, price = price, real = real, table_titles = table_titles,
       nominal_total = pick_series(tables, cfg$tables$nominal, tot$nominal_code, tot$line, tot$label, "total nominal PCE"))
}

# Base year of the chained dollars, read from the data rather than hard-coded (a comprehensive update can change it): the one full
# calendar year in which real PCE equals nominal PCE on average. (The Table 2.8.6 title in TablesRegister.txt does not name the year.)
chained_base_year <- function(ctx) {
  m <- merge(ctx$real$total, ctx$nominal_total, by = "date", suffixes = c("_real", "_nominal")); m$year <- format(m$date, "%Y")
  a <- stats::aggregate(cbind(Value_real, Value_nominal) ~ year, m, mean); n <- table(m$year)
  a <- a[n[a$year] == 12 & abs(a$Value_real / a$Value_nominal - 1) < 1e-4, ]
  if (nrow(a) != 1) stop("Could not identify the chained-dollar base year: ", nrow(a), " full years have real PCE equal to nominal PCE.", call. = FALSE)
  a$year
}

# ---- hand-built "services excluding energy and housing" price index (3_nhs_supercore.R:9-18) -----------------------------------------
# implied 1-month change = (contribution of services ex energy - contribution of housing) / (share of services ex energy - share of housing),
# chained from the first month with a value. Numerator uses lagged shares (through WDataValue_P1), denominator same-month shares: the
# source's rule, kept as coded (INVENTORY.md flag 4).
nhs_index <- function(ctx) {
  s <- ctx$price$services_ex_energy; h <- ctx$price$housing
  if (!identical(s$date, h$date)) stop("Services excluding energy and Housing do not cover the same months.", call. = FALSE)
  d <- data.frame(date = s$date, nhsWP1 = s$WDataValue_P1 - h$WDataValue_P1, nhs_weight = s$PCEweight - h$PCEweight)
  d$index <- d$nhsWP1 / d$nhs_weight + 1
  d <- d[!is.na(d$index), ]
  assert_contiguous(d$date, "hand-built non-housing services index")
  d$index <- cumprod(d$index)
  d
}

# 1-, 3- and 6-month annualized changes of an index (1_three_dashboard_graphics.R:55-81, 3_nhs_supercore.R:27-39), as fractions.
momentum_rates <- function(date, index) {
  data.frame(date = date, m1 = (index / lag_k(index, 1))^12 - 1, m3 = (index / lag_k(index, 3))^4 - 1, m6 = (index / lag_k(index, 6))^2 - 1)
}

# tidyusmacro::logLinearProjection (0.3.0): OLS of log(value) on as.numeric(date) over start <= date <= end (inclusive);
# exp(fitted) for every date >= start, NA before.
loglinear_projection <- function(date, value, start, end) {
  start <- as.Date(start); end <- as.Date(end); fit_rows <- date >= start & date <= end
  if (sum(fit_rows) < 2) stop("Trend window ", format(start), " to ", format(end), " holds fewer than two observations.", call. = FALSE)
  fit <- stats::lm(lv ~ t, data = data.frame(lv = log(value[fit_rows]), t = as.numeric(date[fit_rows])))
  out <- rep(NA_real_, length(date)); keep <- date >= start
  out[keep] <- exp(stats::predict(fit, newdata = data.frame(t = as.numeric(date[keep]))))
  out
}

# ---- contribution table (4_inflation_chart.R) -----------------------------------------------------------------------------------------
# For one category (date, DataValue, PCEweight sorted by date), every column of the source table, as fractions.
#   m1/m3/m6/m12: (index ratio over k months, annualized by 12/k) x the share ONE month before the latest month (whatever k is).
#   since_d: latest over December of the prior year, annualized by 12 / months elapsed, x the share one month before the latest month.
#   yoy_2024: Dec 2024 over Dec 2023, not annualized, x the November 2024 share.
#   a_1819: Dec 2019 over Dec 2017, annualized over 24 months, x the November 2019 share.
# Compound-then-weight, unlike the three-categories chart (weight-then-compound): INVENTORY.md flag 1, kept as coded.
TABLE_MEASURES <- c("m1_ann", "m3_ann", "m6_ann", "m12_ann", "since_d", "yoy_2024", "a_1819")
contrib_columns <- function(x) {
  n <- nrow(x); latest <- x$date[n]
  w_tm1 <- { l <- lag_k(x$PCEweight, 1); ifelse(is.na(l), x$PCEweight, l) }      # lagged_weight(): lag 1, same month when there is none
  roll <- function(k) { raw <- x$DataValue[n] / lag_k(x$DataValue, k)[n] - 1; ((1 + raw)^(12 / k) - 1) * w_tm1[n] }
  fixed <- function(start, end, annualize) {
    v1 <- x$DataValue[x$date == end]; v0 <- x$DataValue[x$date == start]
    if (!length(v1) || !length(v0)) return(NA_real_)
    raw <- v1 / v0 - 1
    if (annualize) { span <- 12L * (as.integer(format(end, "%Y")) - as.integer(format(start, "%Y"))) + (as.integer(format(end, "%m")) - as.integer(format(start, "%m")))
      if (span <= 0) return(NA_real_); rate <- (1 + raw)^(12 / span) - 1 } else rate <- raw
    w_lag1 <- x$PCEweight[x$date == seq_months(end, -1)]; w_end <- x$PCEweight[x$date == end]
    w <- if (length(w_lag1) == 1) w_lag1 else w_end
    if (!length(w)) return(NA_real_)
    rate * w
  }
  dec_anchor <- as.Date(paste0(as.integer(format(latest, "%Y")) - 1L, "-12-01"))
  c(m1_ann = roll(1), m3_ann = roll(3), m6_ann = roll(6), m12_ann = roll(12), since_d = fixed(dec_anchor, latest, TRUE),
    yoy_2024 = fixed(as.Date("2023-12-01"), as.Date("2024-12-01"), FALSE), a_1819 = fixed(as.Date("2017-12-01"), as.Date("2019-12-01"), TRUE))
}

# The assembled table: five rows in the source's order; Core Non-Housing Services = services excluding energy minus housing, column by column.
# Returns fractions (multiply by 100 for display) plus the latest month and the label of the since-December column.
contribution_table <- function(ctx) {
  rows <- c(`Total PCE Inflation` = "total", `Food and Energy` = "food_energy", `Core Goods` = "core_goods", Housing = "housing")
  latest <- max(ctx$price$total$date)
  for (k in c(rows, "services_ex_energy")) if (max(ctx$price[[k]]$date) != latest) stop("Contribution table inputs end in different months.", call. = FALSE)
  m <- t(vapply(rows, \(k) contrib_columns(ctx$price[[k]]), numeric(length(TABLE_MEASURES))))
  nhs <- contrib_columns(ctx$price$services_ex_energy) - contrib_columns(ctx$price$housing)
  m <- rbind(m, `Core Non-Housing Services` = nhs)[c("Total PCE Inflation", "Food and Energy", "Core Goods", "Core Non-Housing Services", "Housing"), ]
  out <- data.frame(row = rownames(m), m, row.names = NULL, check.names = FALSE)
  yr <- format(latest, "%Y")
  list(table = out, latest = latest, since_label = if (format(latest, "%m") == "12") yr else paste0(yr, " (So far)"))
}

# The contribution table with airlines broken out of Core Non-Housing Services (same methodology, same columns, same weights).
# Airlines = PCE air transportation (Table 2.4.4U/2.4.5U line 207), contributed exactly as every other row: compound-then-weight, lagged nominal share.
# "Core Non-Housing Services excluding Airlines" = Core Non-Housing Services minus Airlines, column by column, the same subtraction that builds
# Core Non-Housing Services from services excluding energy and housing. Airlines sit inside services excluding energy, so the pieces tie to the parent
# exactly. Rows come back in display order with an `indent` level; fractions as in contribution_table().
contribution_table_airlines <- function(ctx) {
  base <- contribution_table(ctx); t <- base$table
  if (max(ctx$price$airlines$date) != base$latest) stop("Airlines input ends in a different month than the other contribution table inputs.", call. = FALSE)
  air <- contrib_columns(ctx$price$airlines)
  nhs <- unlist(t[t$row == "Core Non-Housing Services", TABLE_MEASURES]); names(nhs) <- TABLE_MEASURES
  mk <- function(label, v, indent) data.frame(row = label, as.list(v), indent = indent, check.names = FALSE)
  at <- function(label) cbind(t[t$row == label, ], indent = 0L)
  out <- rbind(at("Total PCE Inflation"), at("Food and Energy"), at("Core Goods"), at("Core Non-Housing Services"),
               mk("Airlines", air, 1L), mk("Core Non-Housing Services excluding Airlines", nhs - air, 1L), at("Housing"))
  rownames(out) <- NULL
  list(table = out, latest = base$latest, since_label = base$since_label)
}
