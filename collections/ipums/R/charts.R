suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
})

PALETTE <- c("#2c3254", "#19765b", "#ad492f", "#755292")
WAGE_LABELS <- c(p10 = "10th percentile", p20 = "20th percentile", p40 = "40th percentile", p50 = "Median")
AGE_BANDS <- c("16-21", "22-27", "28-34", "35-44", "45-54", "55-64", "65+")

month_date <- function(year, month) as.Date(sprintf("%04d-%02d-01", year, month))
labels_for <- function(x) setNames(gsub("-", "–", x, fixed = TRUE), x)
readable_samples <- c(
  "22-25 BA only, not enrolled" = "Ages 22–25, BA only, out of school",
  "22-27 BA+, not enrolled" = "Ages 22–27, BA or higher, out of school",
  "22-27 BA+, all enrollment" = "Ages 22–27, BA or higher, all"
)

# Calendar-month trailing k-month average over observed months; tolerates one missing month (Oct 2025).
cal_ma <- function(dates, vals, k_months) {
  n <- length(dates)
  out <- rep(NA_real_, n)
  for (k in seq_len(n)) {
    start_d <- seq(dates[k], by = sprintf("-%d months", k_months - 1L), length.out = 2L)[2L]
    idx <- which(dates >= start_d & dates <= dates[k])
    if (length(idx) >= k_months - 1L && dates[1L] <= start_d) out[k] <- mean(vals[idx], na.rm = TRUE)
  }
  out
}
cal_ma12 <- function(dates, vals) cal_ma(dates, vals, 12L)

# Multiplicative calendar-month factors, averaging 1 across months. Year effects keep trends and
# recessions out of the seasonal; training stops in 2019 so recent changes are not absorbed into it.
seasonal_factors <- function(dates, vals, train_years) {
  yr <- as.integer(format(dates, "%Y")); mo <- as.integer(format(dates, "%m"))
  tr <- data.frame(y = log(vals), yr = factor(yr), mo = factor(mo, levels = 1:12))[
    yr >= train_years[[1]] & yr <= train_years[[2]], ]
  stopifnot(all(is.finite(tr$y)), all(table(tr$mo) >= 10L))
  b <- coef(lm(y ~ yr + mo, data = tr))
  f <- exp(c(0, unname(b[paste0("mo", 2:12)])))
  (f / mean(f))[mo]
}

latest_span_caption <- function(latest_label, extra = NULL) {
  parts <- c("CPS via IPUMS", paste0("calendar years; latest ", latest_label))
  if (!is.null(extra) && nzchar(extra)) parts <- c(parts, extra)
  paste0(paste(parts, collapse = ", "), ". Mike Konczal.")
}

# Data already have published units here. Missing calendar months remain null.
line <- function(d, labels, annual = FALSE, recent = NULL, caption = NULL) {
  d <- filter(d, series %in% names(labels))
  stopifnot(nrow(d) > 0, !anyNA(d$date), all(is.na(d$value) | is.finite(d$value)),
            !anyDuplicated(d[c("date", "series")]),
            setequal(unique(d$series[is.finite(d$value)]), names(labels)))
  wide <- pivot_wider(d[c("date", "series", "value")], names_from = "series", values_from = "value")
  if (!annual) wide <- complete(wide, date = seq(min(d$date), max(d$date), by = "month"))
  keys <- paste0("s", seq_along(labels))
  wide <- arrange(wide[, c("date", names(labels))], date)
  wide$date <- format(wide$date, "%Y-%m-%d")
  names(wide) <- c("date", keys)
  series <- lapply(seq_along(keys), function(i) {
    list(key = keys[i], label = unname(labels[i]), color = PALETTE[i],
         dash = c(NA_character_, "7 4", "3 3", "10 3 3 3")[i])
  })
  series[[1]]$dash <- NULL
  windows <- if (is.null(recent)) NULL else list(
    list(id = "recent", label = paste("Since", recent), start = sprintf("%04d-01-01", recent)),
    list(id = "full", label = "Full history")
  )
  out <- list(
    spec = list(type = "line", series = series, annual = annual, bridge_gaps = FALSE,
                show_latest = TRUE, windows = windows, default_window = if (!is.null(windows)) "recent",
                data = wide),
    csv = arrange(d, date, series),
    latest = format(max(d$date[is.finite(d$value)]), "%Y-%m")
  )
  if (!is.null(caption)) out$caption <- caption
  out
}

wide_values <- function(d, labels, scale = 1) {
  pivot_longer(d[c("date", names(labels))], cols = -date, names_to = "series", values_to = "value") |>
    mutate(value = value * scale)
}

graduate <- function(d, ch, ref) {
  p <- ch$params
  d <- filter(d, sample %in% unlist(p$samples))
  annual <- "window" %in% names(d)
  cap <- NULL
  if (annual) {
    if ("trailing12_calendar" %in% d$window) {
      d <- filter(d, window == "trailing12_calendar")
      d$date <- as.Date(d$period_end)
      latest_lbl <- d$label[which.max(d$date)]
      cap <- latest_span_caption(latest_lbl, "Oct 2025 missing")
    } else {
      d <- filter(d, window == "January-September")
      stopifnot(all(d$n_months == 9L))
      d$date <- month_date(d$year, 9L)
    }
    expected <- if (p$measure == "pooled_epop") 100 * (d$lf - d$unemp) / d$population else 100 * d$unemp / d$lf
  } else {
    d$date <- as.Date(d$date)
    expected <- 100 * d$unemp / d$lf
  }
  stopifnot(nrow(d) > 0L, isTRUE(all.equal(d[[p$measure]], expected, tolerance = 1e-10)))
  line(transmute(d, date, series = sample, value = .data[[p$measure]]), readable_samples[unlist(p$samples)],
       annual = annual, recent = if (!annual) 2019L, caption = cap)
}

residual <- function(d, ch, ref) {
  d <- filter(d, edu_group == "College+", center_age %in% c(22, 25, 30))
  labels <- c(`22` = "Centered at age 22", `25` = "Centered at age 25", `30` = "Centered at age 30")
  line(transmute(d, date = as.Date(date), series = as.character(center_age), value = 100 * resid),
       labels, annual = TRUE, recent = 2012L)
}

youth_ratio <- function(d, ch, ref) {
  p <- ch$params
  d <- filter(d, date >= sprintf("%04d-01-01", p$first_year), age >= 16, educ > 1)
  stopifnot(all(d$unemp >= 0 & d$lf >= d$unemp))
  overall <- d |> group_by(date) |>
    summarise(overall_lf = sum(lf), overall_unemployed = sum(unemp), .groups = "drop")
  z <- d |> filter(between(age, p$ages[[1]], p$ages[[2]])) |>
    mutate(series = if_else(educ >= p$college_min_code, "college", "noncollege")) |>
    group_by(date, series) |>
    summarise(young_lf = sum(lf), young_unemployed = sum(unemp), .groups = "drop") |>
    inner_join(overall, by = "date") |>
    mutate(date = as.Date(date)) |>
    arrange(series, date) |>
    mutate(overall_rate = overall_unemployed / overall_lf,
           young_rate = young_unemployed / young_lf, monthly_ratio = young_rate / overall_rate)
  stopifnot(all(is.finite(z$monthly_ratio)), all(z$overall_rate > 0),
            all(table(z$date) == 2L))
  # Trailing 12 calendar months over observed months (Nov 2025 retained; Oct 2025 missing).
  # Raw 3- and 6-month ratios are dominated by the graduation calendar, so those tabs are adjusted;
  # a full 12 months already averages the seasonal out.
  z <- z |> group_by(series) |>
    mutate(value = cal_ma12(date, monthly_ratio),
           seasonal_factor = seasonal_factors(date, monthly_ratio, p$seasonal_train),
           ratio_sa = monthly_ratio / seasonal_factor,
           value_sa3 = cal_ma(date, ratio_sa, 3L), value_sa6 = cal_ma(date, ratio_sa, 6L)) |>
    ungroup()
  labels <- c(college = "Bachelor’s degree or higher", noncollege = "No bachelor’s degree")
  sa_rows <- function(col) line(filter(mutate(z, value = .data[[col]]), !is.na(value)), labels)$spec$data
  view_sa3 <- sa_rows("value_sa3"); view_sa6 <- sa_rows("value_sa6")
  z <- filter(z, !is.na(value))
  out <- line(z, labels)
  out$spec$ref_lines <- list(list(value = 1, label = "Overall rate"))
  series_colors <- c("#0f5c66", "#d55e00")
  out$spec$series <- unname(Map(function(s, col) { s$color <- col; s$dash <- NULL; s }, out$spec$series, series_colors)) # both lines solid, System 2 palette matching aieffects-age-misses
  sa_sub <- "Unemployment rate at ages 22–27 divided by the overall rate, %d-month average, seasonally adjusted."
  out$spec$views <- list(
    list(label = "12-month", subtitle = ch$subtitle, series = out$spec$series, data = out$spec$data),
    list(label = "6-month", subtitle = sprintf(sa_sub, 6L), series = out$spec$series, data = view_sa6),
    list(label = "3-month", subtitle = sprintf(sa_sub, 3L), series = out$spec$series, data = view_sa3)
  )
  out$spec$y <- list(suffix = "×", decimals = 2L, tick_decimals = 1L)
  out
}

age_profile <- function(d, ch, ref) {
  p <- ch$params
  ages <- seq(p$center_ages[[1]], p$center_ages[[2]])
  monthly <- d |> mutate(date = as.Date(date)) |>
    filter(between(age, min(ages) - 1L, max(ages) + 1L)) |>
    group_by(date, age) |> summarise(employed = sum(employed), population = sum(population), .groups = "drop")
  end <- max(monthly$date)
  last_year <- as.integer(format(end, "%Y"))
  years <- seq(as.integer(format(min(monthly$date), "%Y")), last_year)
  expected <- bind_rows(lapply(years, function(year) {
    through <- if (year == last_year) end else month_date(year, 12L)
    tibble(year = year, date = sort(seq(through, by = "-1 month", length.out = 12L)))
  }))
  gaps <- as.Date(unlist(p$missing_months))
  observed <- filter(expected, !date %in% gaps)
  coverage <- count(monthly, date)
  stopifnot(setequal(monthly$date, observed$date), all(coverage$n == length(ages) + 2L),
            all(monthly$employed >= 0 & monthly$employed <= monthly$population))
  periods <- expected |> group_by(year) |>
    summarise(period_start = min(date), period_end = max(date), months_observed = sum(!date %in% gaps),
              missing_months = paste(format(date[date %in% gaps], "%B %Y"), collapse = ", "),
              .groups = "drop") |>
    mutate(label = if_else(year == last_year & format(period_end, "%m") != "12",
                           paste(format(period_start, "%b %Y"), format(period_end, "%b %Y"), sep = "–"),
                           as.character(year)))
  # Pool person-month weights across ages and months before computing the rate.
  pooled <- monthly |> inner_join(observed, by = "date", relationship = "many-to-many") |> group_by(year, age) |>
    summarise(employed = sum(employed), population = sum(population), .groups = "drop")
  bands <- bind_rows(lapply(-1:1, function(offset) mutate(pooled, center_age = age + offset)))
  z <- bands |> filter(center_age %in% ages) |> group_by(year, center_age) |>
    summarise(employed = sum(employed), population = sum(population), age_count = n(), .groups = "drop") |>
    mutate(value = 100 * employed / population)
  stopifnot(all(z$age_count == 3L), all(z$population > 0),
            all(c(last_year, p$comparison_year) %in% z$year))
  spec <- list(type = "age_profile", year = last_year, compare_year = p$comparison_year,
               periods = periods,
               data = select(z, year, age = center_age, rate = value))
  list(spec = spec, csv = left_join(select(z, year, center_age, employed, population, value),
                                   select(periods, -label), by = "year"),
       latest = format(end, "%Y-%m"))
}

mothers <- function(d, ch, ref) {
  p <- ch$params
  groups <- unlist(p$groups)
  d <- filter(d, sex == 2, age_band == p$ages, education == "All", children %in% groups)
  numerator <- if (p$measure == "participation") d$lf else d$employed
  stopifnot(isTRUE(all.equal(d[[p$measure]], 100 * numerator / d$population, tolerance = 1e-10)))
  labels <- c("Under 3" = "Own child under 3", "Under 5" = "Own child under 5",
              "Under 6" = "Own child under 6", "No resident minor children" = "No resident own child under 18")
  line(transmute(d, date = as.Date(date), series = children, value = .data[[p$measure]]),
       labels[groups], recent = 2022L)
}

native_mothers <- function(d, ch, ref) {
  d <- filter(d, window_months == 12)
  line(transmute(d, date = as.Date(date), series = as.character(kid5), value = epop,
                 months_observed), c(`1` = "Child under 5", `0` = "No child under 5"), recent = 2020L)
}

age_distribution <- function(d, ch, ref) {
  # Determine true latest period from the data itself (never hardcode latest = ref).
  d <- filter(d, group == "TOTAL", population == ch$params$population)
  latest_year <- max(d$year)
  years <- c(2019L, latest_year)
  d <- filter(d, year %in% years)
  sums <- summarise(group_by(d, year), total = sum(share), n = n_distinct(age_band))
  stopifnot(nrow(d) == length(years) * length(AGE_BANDS), nrow(sums) == length(years),
            all(sums$n == length(AGE_BANDS)), all(abs(sums$total - 100) < 1e-8))
  has_meta <- all(c("period_end", "label") %in% names(d))
  if (has_meta) {
    latest_rows <- d[d$year == latest_year, ]
    true_latest <- format(max(as.Date(latest_rows$period_end)), "%Y-%m")
    grp_labels <- setNames(
      vapply(years, function(y) as.character(d$label[d$year == y][1L]), character(1L)),
      as.character(years)
    )
    cap <- sprintf("CPS via IPUMS, 2019 vs. %s. Mike Konczal.", grp_labels[[as.character(latest_year)]])
  } else {
    true_latest <- sprintf("%04d-09", latest_year)
    grp_labels <- setNames(as.character(years), as.character(years))
    cap <- NULL
  }
  bars <- transmute(d, group = as.character(year), name = gsub("-", "–", age_band, fixed = TRUE),
                    value = share, order = match(age_band, AGE_BANDS),
                    tip = sprintf("%s\nAges %s: %.1f%%", unname(grp_labels[as.character(year)]), name, value))
  out <- list(
    spec = list(type = "category_bar", panel_columns = 2L, color = PALETTE[1],
                groups = lapply(as.character(years), function(y) list(id = y, label = unname(grp_labels[y]))),
                data = arrange(bars, group, order)),
    csv = arrange(d, year, match(age_band, AGE_BANDS)),
    latest = true_latest
  )
  if (!is.null(cap)) out$caption <- cap
  out
}

employment_by_age <- function(d, ch, ref) {
  # Pool the original weighted totals inside the three conventional age groups.
  z <- d |> mutate(date = as.Date(date), series = cut(age, c(15, 24, 54, Inf), labels = c("16-24", "25-54", "55+"))) |>
    group_by(date, series) |> summarise(population = sum(population), employed = sum(employed), .groups = "drop")
  stopifnot(!anyNA(z$series), all(z$population > 0), all(z$employed <= z$population))
  bands <- c("16-24", "25-54", "55+")
  line(mutate(z, series = as.character(series), value = 100 * employed / population), labels_for(bands), recent = 2019L)
}

industry <- function(d, ch, ref) {
  labels <- c(D7380 = "Computer systems design", D7470 = "Advertising and PR",
              D7580 = "Employment services", D7590 = "Business support")
  d <- filter(d, population == "All employed", group %in% names(labels))
  cap <- NULL
  if ("period_end" %in% names(d)) {
    d$date <- as.Date(d$period_end)
    cap <- latest_span_caption(d$label[which.max(d$date)], "Oct 2025 missing")
  } else {
    d$date <- month_date(d$year, 9L)
  }
  line(transmute(d, date, series = group, value = young_share), labels, annual = TRUE, caption = cap)
}

wages <- function(d, ch, ref) {
  d <- filter(d, window == ch$params$window)
  stopifnot(isTRUE(all.equal(d$yoy, d$wage / d$wage_lag12 - 1, tolerance = 1e-10)))
  line(transmute(d, date = as.Date(date), series = pctile, value = 100 * yoy, months_observed = months),
       WAGE_LABELS, recent = 2022L)
}

columns <- function(d, ch, ref) {
  p <- ch$params
  labels <- unlist(p$labels)
  fields <- unlist(p$date)
  annual <- length(fields) == 1L && fields[1] != "date"
  cap <- NULL
  if (annual) {
    if ("period_end" %in% names(d)) {
      d$date <- as.Date(d$period_end)
      if ("label" %in% names(d)) cap <- latest_span_caption(d$label[which.max(d$date)], "Oct 2025 missing")
    } else {
      year <- d[[fields[1]]]
      month <- ifelse(year == max(year), p$end_month %||% 12L, p$comparison_month %||% 12L)
      d$date <- month_date(year, month)
    }
  } else {
    d$date <- if (identical(fields, "date")) as.Date(d$date) else month_date(d[[fields[1]]], d[[fields[2]]])
  }
  scale <- p$scale %||% 1
  if (!is.null(p$group)) {
    z <- transmute(d, date, series = .data[[p$group]], value = .data[[p$measure]] * scale)
  } else {
    z <- wide_values(d, labels, scale)
  }
  line(z, labels, annual = annual, recent = if (!annual && min(z$date) < as.Date("2019-01-01")) 2019L, caption = cap)
}

BUILDERS <- list(graduate = graduate, residual = residual, youth_ratio = youth_ratio, age_profile = age_profile,
                 mothers = mothers, native_mothers = native_mothers,
                 age_distribution = age_distribution, age_employment = employment_by_age,
                 industry = industry, wages = wages, columns = columns)
