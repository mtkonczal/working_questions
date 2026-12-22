# Stream-collapse IPUMS CPS Extract A (1989+) and Extract B (2011+) into all
# aggregate tables for collections/ipums and downstream collections/deportations.
#
# Supports two modes:
#   mode = "parity"     : reproduces the legacy September/August 2026 pilot rules
#                         (truncated to each table's saved end month) for strict 1e-9 verification.
#   mode = "production" : applies the locked monthly rules:
#                         - trailing 12 calendar months (pooling observed months) for the latest
#                           annual/pooled point vs canonical Jan-Dec calendar years for prior years
#                         - November 2025 retained uniformly everywhere
#                         - October 2025 missing (never interpolated)
#                         - CITIZEN %in% 1:3 (native-born), 4:5 (foreign-born), 5 (noncitizen)

suppressPackageStartupMessages({
  library(data.table)
  library(ipumsr)
  library(lubridate)
})

# Static 50-state FIPS crosswalk (DC = 11 excluded to match h11_state_exposure_panel.csv).
US_STATES_50 <- data.table::data.table(
  STATEFIP = c(1L,2L,4L,5L,6L,8L,9L,10L,12L,13L,15L,16L,17L,18L,19L,20L,21L,22L,23L,24L,
               25L,26L,27L,28L,29L,30L,31L,32L,33L,34L,35L,36L,37L,38L,39L,40L,41L,42L,44L,45L,
               46L,47L,48L,49L,50L,51L,53L,54L,55L,56L),
  state_name = c("Alabama","Alaska","Arizona","Arkansas","California","Colorado","Connecticut",
                 "Delaware","Florida","Georgia","Hawaii","Idaho","Illinois","Indiana","Iowa",
                 "Kansas","Kentucky","Louisiana","Maine","Maryland","Massachusetts","Michigan",
                 "Minnesota","Mississippi","Missouri","Montana","Nebraska","Nevada","New Hampshire",
                 "New Jersey","New Mexico","New York","North Carolina","North Dakota","Ohio",
                 "Oklahoma","Oregon","Pennsylvania","Rhode Island","South Carolina","South Dakota",
                 "Tennessee","Texas","Utah","Vermont","Virginia","Washington","West Virginia",
                 "Wisconsin","Wyoming"),
  abb = c("AL","AK","AZ","AR","CA","CO","CT","DE","FL","GA","HI","ID","IL","IN","IA","KS","KY",
          "LA","ME","MD","MA","MI","MN","MS","MO","MT","NE","NV","NH","NJ","NM","NY","NC","ND",
          "OH","OK","OR","PA","RI","SC","SD","TN","TX","UT","VT","VA","WA","WV","WI","WY")
)

INDUSTRY_LABELS <- c(
  "111" = "Crop production", "112" = "Animal production", "113" = "Forestry and logging",
  "212+unspecified" = "Mining except oil/gas plus unspecified mining",
  "114" = "Fishing and hunting", "115" = "Agriculture/forestry support",
  "211" = "Oil and gas extraction", "212" = "Mining except oil/gas", "213" = "Mining support",
  "221" = "Utilities", "23" = "Construction", "311" = "Food manufacturing",
  "312" = "Beverage/tobacco manufacturing", "313+315" = "Textiles and apparel (combined)",
  "314" = "Textile product mills", "316" = "Leather products", "321" = "Wood products",
  "322" = "Paper manufacturing", "323" = "Printing", "324" = "Petroleum/coal products",
  "325" = "Chemical manufacturing", "326" = "Plastics/rubber", "327" = "Nonmetallic mineral products",
  "331" = "Primary metals", "332" = "Fabricated metal products", "333" = "Machinery",
  "334" = "Computer/electronic manufacturing", "335" = "Electrical equipment",
  "336" = "Transportation equipment", "337" = "Furniture", "339" = "Miscellaneous manufacturing",
  "423" = "Durable-goods wholesale", "424" = "Nondurable-goods wholesale",
  "425" = "Wholesale agents/brokers", "44-45" = "Retail (combined)",
  "481" = "Air transportation", "482" = "Rail transportation", "483" = "Water transportation",
  "484" = "Trucking", "485" = "Transit/ground passenger transport", "486" = "Pipeline transportation",
  "487" = "Scenic transportation", "488" = "Transportation support", "491" = "Postal service",
  "492" = "Couriers/messengers", "493" = "Warehousing/storage", "51" = "Information (combined)",
  "521+522" = "Banking/credit (combined)", "523+525" = "Investments/funds (combined)",
  "524" = "Insurance", "531" = "Real estate", "532+533" = "Rental/leasing (combined)",
  "541" = "Professional/scientific/technical services", "551" = "Management of companies",
  "561" = "Administrative/support services", "562" = "Waste management",
  "611" = "Educational services", "621" = "Ambulatory health care", "622" = "Hospitals",
  "623" = "Nursing/residential care", "624" = "Social assistance",
  "711" = "Performing arts/sports", "712" = "Museums/historical sites",
  "713" = "Amusement/recreation", "721" = "Accommodation", "722" = "Food services",
  "811" = "Repair/maintenance", "812" = "Personal/laundry services",
  "813" = "Membership organizations", "814" = "Private households", "92" = "Public administration"
)
DETAIL_IND_CODES <- c(7270L,7280L,7290L,7370L,7380L,7390L,7460L,7470L,7480L,7580L,7590L,7670L,7680L,7770L)

# Build annual + trailing-12-calendar-month window map for a monthly date table.
# Prior years: Jan-Dec (all observed months). Latest year (if ref month < 12): trailing 12 calendar months
# ending ref_date, duplicating overlapping prior-year months (e.g. Dec 2025 appears in both 2025 and 2026).
# When ref month == 12, the latest point IS the calendar year (never emitted twice).
build_annual_windows <- function(obs_dates, start_year, ref_date) {
  obs_dates <- sort(unique(as.Date(obs_dates)))
  obs_dates <- obs_dates[obs_dates <= ref_date & as.integer(format(obs_dates, "%Y")) >= start_year]
  last_year <- as.integer(format(ref_date, "%Y"))
  last_mo <- as.integer(format(ref_date, "%m"))
  years <- seq(start_year, last_year)

  rows <- lapply(years, function(yr) {
    if (yr == last_year && last_mo < 12L) {
      p_end <- ref_date
      p_start <- seq(ref_date, by = "-11 months", length.out = 2L)[2L]
      lbl <- paste0(format(p_start, "%b %Y"), "–", format(p_end, "%b %Y"))
    } else {
      p_start <- as.Date(sprintf("%04d-01-01", yr))
      p_end <- as.Date(sprintf("%04d-12-01", yr))
      lbl <- as.character(yr)
    }
    in_win <- obs_dates[obs_dates >= p_start & obs_dates <= p_end]
    if (!length(in_win)) return(NULL)
    data.table::data.table(
      year = as.integer(yr),
      date = in_win,
      period_start = format(p_start, "%Y-%m-%d"),
      period_end = format(p_end, "%Y-%m-%d"),
      months_observed = length(in_win),
      label = lbl
    )
  })
  data.table::rbindlist(rows)
}

# Exact band-smoothed weighted percentiles from 67_nominal_wage_percentiles_monthly.R.
WAGE_PCTS <- c(0.10, 0.20, 0.40, 0.50)
band_pcts <- function(x, w) {
  o <- order(x); x <- x[o]; cw <- cumsum(w[o]) / sum(w)
  sapply(WAGE_PCTS, function(p) mean(sapply(seq(p - .02, p + .02, by = .005),
                                            function(q) x[which(cw >= q)[1L]])))
}

weighted_median_age <- function(a, w) {
  o <- order(a)
  a[o][which(cumsum(w[o]) >= sum(w) / 2)[1L]]
}

# Calendar-month trailing 12-month average of monthly rates over observed months.
cal_ma12 <- function(dates, vals) {
  n <- length(dates)
  out <- rep(NA_real_, n)
  for (k in seq_len(n)) {
    start_d <- seq(dates[k], by = "-11 months", length.out = 2L)[2L]
    idx <- which(dates >= start_d & dates <= dates[k])
    if (length(idx) >= 11L && dates[1L] <= start_d) out[k] <- mean(vals[idx], na.rm = TRUE)
  }
  out
}

# ---- Extract A collapse: age_unemployment + age_residuals ----------------------------
collapse_extract_a <- function(ddi_a_path, ref_month, mode = c("production", "parity")) {
  mode <- match.arg(mode)
  cutoff_date <- if (mode == "parity") as.Date("2026-09-01") else as.Date(paste0(ref_month, "-01"))
  ddi <- ipumsr::read_ipums_ddi(ddi_a_path)
  chunks <- list()
  idx <- 0L
  cb <- function(x, pos) {
    idx <<- idx + 1L
    dt <- data.table::as.data.table(x)
    for (col in names(dt)) data.table::set(dt, j = col, value = as.numeric(dt[[col]]))
    dt <- dt[AGE >= 16 & EDUC >= 2 & EDUC <= 125]
    if (!nrow(dt)) return(invisible(NULL))
    dt[, date := as.Date(sprintf("%04d-%02d-01", as.integer(YEAR), as.integer(MONTH)))]
    dt <- dt[date <= cutoff_date]
    if (!nrow(dt)) return(invisible(NULL))
    dt[, `:=`(
      u_w = WTFINL * (EMPSTAT %in% c(20, 21, 22)),
      lf_w = WTFINL * (LABFORCE == 2)
    )]
    chunks[[idx]] <<- dt[, .(unemp = sum(u_w), lf = sum(lf_w)),
                         by = .(date, age = as.integer(AGE), educ = as.integer(EDUC))]
    invisible(NULL)
  }
  ipumsr::read_ipums_micro_chunked(
    ddi, callback = ipumsr::IpumsSideEffectCallback$new(cb),
    vars = c("YEAR", "MONTH", "AGE", "EMPSTAT", "LABFORCE", "EDUC", "WTFINL"),
    chunk_size = 2000000L, verbose = FALSE
  )
  age_unemp <- data.table::rbindlist(chunks)[, .(unemp = sum(unemp), lf = sum(lf)), by = .(date, age, educ)]
  data.table::setorder(age_unemp, date, age, educ)
  rm(chunks); invisible(gc())

  # Verify exact monthly coverage in Extract A: max(date) >= cutoff_date and only 2025-10 missing
  obs_a <- sort(unique(age_unemp$date))
  if (!length(obs_a) || max(obs_a) != cutoff_date) {
    stop("Extract A coverage mismatch: max date is ", if (length(obs_a)) format(max(obs_a), "%Y-%m") else "none",
         ", expected ", format(cutoff_date, "%Y-%m"))
  }
  exp_a <- seq(as.Date("1989-01-01"), cutoff_date, by = "month")
  miss_a <- setdiff(format(exp_a, "%Y-%m"), format(obs_a, "%Y-%m"))
  if (length(setdiff(miss_a, "2025-10"))) {
    stop("Extract A has unexpected missing month(s): ", paste(setdiff(miss_a, "2025-10"), collapse = ", "))
  }

  # Compute age_residuals from age_unemployment
  age_res <- build_age_residuals(age_unemp, mode = mode)
  list(age_unemployment = age_unemp, age_residuals = age_res)
}

build_age_residuals <- function(age_unemp, mode = c("production", "parity")) {
  mode <- match.arg(mode)
  dt <- data.table::copy(age_unemp)
  dt[, date := as.Date(date)]
  if (mode == "parity") {
    dt <- dt[date != as.Date("2025-11-01")]
  }
  dt[, edu_group := data.table::fcase(
    educ >= 110L, "College+",
    educ >= 72L, "HS+ (no BA)",
    default = "< HS"
  )]
  overall <- dt[, .(u_all_m = sum(unemp) / sum(lf)), by = date][order(date)]
  if (mode == "parity") {
    overall[, u_all := zoo::rollmeanr(u_all_m, k = 12L, fill = NA)]
  } else {
    overall[, u_all := cal_ma12(date, u_all_m)]
  }
  latest_d <- max(overall$date)

  specs <- data.table::rbindlist(list(
    data.table::data.table(edu_group = "College+", center_age = 22:64),
    data.table::data.table(edu_group = "HS+ (no BA)", center_age = 19:64),
    data.table::data.table(edu_group = "< HS", center_age = 19:64)
  ))

  out <- lapply(seq_len(nrow(specs)), function(i) {
    eg <- specs$edu_group[i]; ca <- specs$center_age[i]
    b <- dt[edu_group == eg & age >= ca - 1L & age <= ca + 1L,
            .(u_band_m = sum(unemp) / sum(lf)), by = date][order(date)]
    if (mode == "parity") {
      b[, u_band := zoo::rollmeanr(u_band_m, k = 12L, fill = NA)]
    } else {
      b[, u_band := cal_ma12(date, u_band_m)]
    }
    m <- merge(b, overall[, .(date, u_all)], by = "date")
    m <- m[!is.na(u_band) & !is.na(u_all) & u_band > 0 & u_all > 0]
    m[, year := as.integer(format(date, "%Y"))]
    fit <- stats::lm(log(u_band) ~ log(u_all), data = m[year <= 2019L])
    slope_val <- unname(stats::coef(fit)[2L])
    m[, pred := exp(stats::predict(fit, newdata = m))]
    m[, `:=`(edu_group = eg, center_age = ca, slope = slope_val,
             resid = u_band - pred, year_lab = as.character(year))]
    m[format(date, "%m") == "12" | date == latest_d,
      .(date, u_band, u_all, pred, edu_group, center_age, slope, resid, year, year_lab)]
  })
  res <- data.table::rbindlist(out)
  data.table::setorder(res, edu_group, center_age, date)
  res
}

# ---- Extract B streaming collapse: all 16 remaining IPUMS tables + 2 deportations ----
collapse_extract_b <- function(ddi_b_path, ref_month, cpi_nsa, support_dir, mode = c("production", "parity")) {
  mode <- match.arg(mode)
  ref_date <- as.Date(paste0(ref_month, "-01"))
  cut_sep <- if (mode == "parity") as.Date("2026-09-01") else ref_date
  cut_aug <- if (mode == "parity") as.Date("2026-08-01") else ref_date

  ddi <- ipumsr::read_ipums_ddi(ddi_b_path)

  # Chunk accumulators (small collapsed tables or thin filtered subsets)
  acc_age_emp   <- list()
  acc_grad      <- list()
  acc_mothers   <- list()
  acc_moth_nat  <- list()
  acc_ind       <- list()
  acc_wages     <- list()
  acc_flows     <- list()
  acc_dur       <- list()
  acc_psex      <- list()
  acc_nat       <- list()
  acc_con       <- list()
  acc_switch    <- list()
  acc_dep_educ  <- list()
  acc_dep_state <- list()

  q_total_by_m <- list()
  q_imp_by_m   <- list()
  idx <- 0L

  b_vars <- c(
    "YEAR", "MONTH", "MISH", "CPSID", "CPSIDP", "CPSIDV",
    "WTFINL", "EARNWT", "LNKFW1MWT",
    "AGE", "SEX", "CITIZEN", "STATEFIP", "NCHLT5", "YNGCH",
    "EMPSTAT", "LABFORCE", "DURUNEMP",
    "EDUC", "SCHLCOLL",
    "OCC", "IND", "IND1990",
    "EMPSAME", "ACTSAME",
    "UHRSWORKT", "UHRSWORKORG", "EARNWEEK2", "HOURWAGE2",
    "QEARNWEE", "QHOURWAG",
    "NILFACT", "WNLOOK", "WHYABSNT", "WHYPTLWK"
  )
  num_cols <- c("CPSID", "CPSIDP", "CPSIDV", "WTFINL", "EARNWT", "LNKFW1MWT", "EARNWEEK2", "HOURWAGE2")

  cb <- function(x, pos) {
    idx <<- idx + 1L
    dt <- data.table::as.data.table(x)
    # Strip haven_labelled cleanly via bare numeric first (avoids vctrs lossy double->integer error)
    for (col in names(dt)) {
      v <- as.numeric(dt[[col]])
      if (col %in% num_cols) {
        data.table::set(dt, j = col, value = v)
      } else {
        data.table::set(dt, j = col, value = as.integer(v))
      }
    }
    dt <- dt[AGE >= 16L]
    if (!nrow(dt)) return(invisible(NULL))

    dt[, date := as.Date(sprintf("%04d-%02d-01", YEAR, MONTH))]
    dt <- dt[date <= ref_date]
    if (!nrow(dt)) return(invisible(NULL))

    dt[, `:=`(
      emp = as.integer(EMPSTAT %in% c(10L, 12L)),
      unemp = as.integer(EMPSTAT %in% c(20L, 21L, 22L)),
      inlf = as.integer(LABFORCE == 2L),
      nilf = as.integer(!is.na(LABFORCE) & LABFORCE != 0L & LABFORCE != 2L),
      civ = EMPSTAT %in% c(10L, 12L, 20L, 21L, 22L, 30L, 31L, 32L, 33L, 34L, 35L, 36L),
      native = as.integer(CITIZEN %in% c(1L, 2L, 3L)),
      foreign = as.integer(CITIZEN %in% c(4L, 5L)),
      noncit = as.integer(CITIZEN == 5L)
    )]

    # 3.3 age_employment (YEAR >= 2016, EDUC 2-125, civilian)
    s <- dt[YEAR >= 2016L & date <= cut_sep & civ & EDUC >= 2L & EDUC <= 125L]
    if (nrow(s)) {
      acc_age_emp[[idx]] <<- s[, .(
        population = sum(WTFINL),
        employed = sum(WTFINL * emp),
        unemp = sum(WTFINL * unemp),
        lf = sum(WTFINL * inlf),
        n_population = as.numeric(.N),
        n_employed = as.numeric(sum(emp)),
        n_unemp = as.numeric(sum(unemp)),
        n_lf = as.numeric(sum(inlf))
      ), by = .(date, age = AGE, educ = EDUC)]
    }

    # 3.4 graduates (YEAR >= 2017, civilian, AGE 22-27, EDUC 111-125)
    s <- dt[YEAR >= 2017L & date <= cut_sep & civ & AGE >= 22L & AGE <= 27L & EDUC >= 111L & EDUC <= 125L]
    if (nrow(s)) {
      acc_grad[[idx]] <<- s[, .(
        population = sum(WTFINL),
        unemp = sum(WTFINL * unemp),
        lf = sum(WTFINL * inlf),
        n = .N
      ), by = .(date, year = YEAR, month = MONTH, age = AGE,
                ba_only = (EDUC == 111L), not_enrolled = (!is.na(SCHLCOLL) & SCHLCOLL == 5L))]
    }

    # 3.6 mothers (YEAR >= 2017, AGE 16-54, EDUC 2-125, civilian)
    s <- dt[YEAR >= 2017L & date <= cut_sep & civ & AGE >= 16L & AGE <= 54L & EDUC >= 2L & EDUC <= 125L]
    if (nrow(s)) {
      # Verify IPUMS YNGCH / NCHLT5 consistency
      bad_child <- s[((!is.na(YNGCH) & YNGCH < 5L) != (!is.na(NCHLT5) & NCHLT5 > 0L))]
      if (nrow(bad_child)) stop("YNGCH < 5 inconsistent with NCHLT5 > 0 in ", nrow(bad_child), " rows")
      s[, `:=`(
        age_sub = data.table::fcase(AGE < 25L, "16-24", AGE <= 44L, "25-44", default = "45-54"),
        child_cell = data.table::fcase(
          !is.na(YNGCH) & YNGCH < 3L, 0L,
          !is.na(YNGCH) & YNGCH <= 4L, 1L,
          !is.na(YNGCH) & YNGCH == 5L, 2L,
          !is.na(YNGCH) & YNGCH <= 17L, 3L,
          default = 4L
        ),
        ba_plus = as.integer(EDUC >= 111L),
        f_home = as.integer(inlf == 0L & !is.na(NILFACT) & NILFACT == 4L),
        f_wjob = as.integer(inlf == 0L & !is.na(WNLOOK) & WNLOOK >= 1L & WNLOOK <= 11L),
        f_ccnl = as.integer(inlf == 0L & !is.na(WNLOOK) & WNLOOK == 6L),
        f_fmnl = as.integer(inlf == 0L & !is.na(WNLOOK) & WNLOOK == 7L),
        f_abcc = as.integer(emp == 1L & !is.na(WHYABSNT) & WHYABSNT == 7L),
        f_ptcc = as.integer(emp == 1L & !is.na(WHYPTLWK) & WHYPTLWK == 121L)
      )]
      acc_mothers[[idx]] <<- s[, .(
        population = sum(WTFINL),
        employed = sum(WTFINL * emp),
        unemp = sum(WTFINL * unemp),
        lf = sum(WTFINL * inlf),
        n_population = .N,
        n_employed = sum(emp),
        n_unemp = sum(unemp),
        n_lf = sum(inlf),
        home_family = sum(WTFINL * f_home),
        want_job_known_reason = sum(WTFINL * f_wjob),
        childcare_not_looking = sum(WTFINL * f_ccnl),
        family_not_looking = sum(WTFINL * f_fmnl),
        absent_childcare = sum(WTFINL * f_abcc),
        parttime_childcare = sum(WTFINL * f_ptcc),
        n_home_family = sum(f_home),
        n_want_job_known_reason = sum(f_wjob),
        n_childcare_not_looking = sum(f_ccnl),
        n_family_not_looking = sum(f_fmnl),
        n_absent_childcare = sum(f_abcc),
        n_parttime_childcare = sum(f_ptcc)
      ), by = .(date, year = YEAR, month = MONTH, sex = SEX, age_sub, child_cell, ba_plus)]
    }

    # 3.7 mothers_native (YEAR >= 2015, SEX 2, AGE 25-54, CITIZEN 1-3; NO civilian/EDUC filter)
    s <- dt[YEAR >= 2015L & date <= cut_sep & SEX == 2L & AGE >= 25L & AGE <= 54L & native == 1L]
    if (nrow(s)) {
      acc_moth_nat[[idx]] <<- s[, .(
        emp_w = sum(WTFINL * emp),
        pop_w = sum(WTFINL),
        n = .N
      ), by = .(date, kid5 = as.integer(NCHLT5 > 0L))]
    }

    # 3.8 & 3.9 age_profiles / age_distribution (YEAR >= 2018, AGE >= 16, emp, WTFINL > 0)
    s <- dt[YEAR >= 2018L & date <= cut_sep & emp == 1L & WTFINL > 0]
    if (mode == "parity") s <- s[MONTH <= 9L]
    if (nrow(s)) {
      acc_ind[[idx]] <<- s[, .(date, year = YEAR, month = MONTH, age = AGE,
                               ba = (EDUC >= 111L & EDUC <= 125L),
                               ind = IND, hh = CPSID, wtfinl = WTFINL)]
    }

    # 3.10, 3.11, 3.12 wages (YEAR >= 2018, MISH 4 or 8, AGE >= 16, emp)
    s <- dt[YEAR >= 2018L & date <= cut_aug & MISH %in% c(4L, 8L) & emp == 1L]
    if (nrow(s)) {
      imp <- ((!is.na(s$QEARNWEE) & s$QEARNWEE > 0L) | (!is.na(s$QHOURWAG) & s$QHOURWAG > 0L))
      q_total_by_m[[idx]] <<- s[, .(n_tot = .N), by = date]
      q_imp_by_m[[idx]]   <<- s[imp, .(n_imp = .N), by = date]
      acc_wages[[idx]] <<- s[, .(date, year = YEAR, mish = MISH, CPSIDP, native,
                                 EARNWT, UHRSWORKT, UHRSWORKORG, EARNWEEK2, HOURWAGE2,
                                 imputed = imp)]
    }

    # 3.13 flows (YEAR >= 2015, AGE >= 16, CPSIDP > 0; no age prefilter — filter prime age on origin only)
    s <- dt[YEAR >= 2015L & date <= cut_aug & CPSIDP > 0]
    if (nrow(s)) {
      acc_flows[[idx]] <<- s[, .(CPSIDP, date, MISH, AGE, emp, unemp, nilf, native, foreign,
                                 noncollege = as.integer(EDUC > 1L & EDUC < 111L),
                                 prime = as.integer(AGE >= 25L & AGE <= 54L),
                                 LNKFW1MWT, WTFINL)]
    }

    # 3.14 duration (YEAR >= 2015, unemp, DURUNEMP < 999, prime age)
    s <- dt[YEAR >= 2015L & date <= cut_aug & unemp == 1L & !is.na(DURUNEMP) & DURUNEMP < 999L &
              AGE >= 25L & AGE <= 54L]
    if (nrow(s)) {
      acc_dur[[idx]] <<- s[, .(
        sum_w = sum(WTFINL),
        sum_dur_w = sum(WTFINL * DURUNEMP),
        sum_27p_w = sum(WTFINL * (DURUNEMP >= 27L)),
        n = .N
      ), by = .(date, yr = YEAR, grp = data.table::fifelse(native == 1L, "Native", "Foreign-born"))]
    }

    # 3.15 prime_sex (YEAR >= 2023, AGE 25-54, CITIZEN 1-3)
    s <- dt[YEAR >= 2023L & date <= cut_aug & AGE >= 25L & AGE <= 54L & native == 1L]
    if (nrow(s)) {
      acc_psex[[idx]] <<- s[, .(
        emp_w = sum(WTFINL * emp),
        pop_w = sum(WTFINL)
      ), by = .(sex = data.table::fifelse(SEX == 1L, "Men", "Women"), yr = YEAR, mo = MONTH)]
    }

    # 3.16 nativity (YEAR >= 2015, AGE >= 16; NO civilian filter)
    s <- dt[YEAR >= 2015L & date <= cut_aug]
    if (nrow(s)) {
      acc_nat[[idx]] <<- s[, .(
        emp_nat = sum(WTFINL * emp * native) / 1000,
        emp_for = sum(WTFINL * emp * foreign) / 1000,
        emp_tot = sum(WTFINL * emp) / 1000,
        pop_nat = sum(WTFINL * native) / 1000,
        pop_for = sum(WTFINL * foreign) / 1000,
        lf_nat  = sum(WTFINL * inlf * native) / 1000,
        un_nat  = sum(WTFINL * unemp * native) / 1000,
        n_noncit = sum(noncit),
        n_native = sum(native),
        n_total  = .N
      ), by = .(yr = YEAR, mo = MONTH)]
    }

    # 3.17 construction (YEAR >= 2015, AGE >= 16, IND1990 == 60)
    s <- dt[YEAR >= 2015L & date <= cut_aug]
    if (mode == "parity") s <- s[MONTH <= 8L]
    if (nrow(s)) {
      s[, `:=`(
        con = as.integer(emp == 1L & !is.na(IND1990) & IND1990 == 60L),
        prime = as.integer(AGE >= 25L & AGE <= 54L),
        male = as.integer(SEX == 1L),
        noba = as.integer(!is.na(EDUC) & EDUC > 1L & EDUC < 111L),
        youth = as.integer(AGE <= 24L),
        uhrs_ok = as.integer(!is.na(UHRSWORKT) & UHRSWORKT < 997L),
        uhrs_val = data.table::fifelse(!is.na(UHRSWORKT) & UHRSWORKT < 997L, as.numeric(UHRSWORKT), 0)
      )]
      acc_con[[idx]] <<- s[, .(
        A_num = sum(WTFINL * con * native * prime * male),
        A_den = sum(WTFINL * native * prime * male),
        B_num = sum(WTFINL * con * native * prime * male * noba),
        B_den = sum(WTFINL * native * prime * male * noba),
        C_num = sum(WTFINL * con * native * prime),
        C_den = sum(WTFINL * native * prime),
        C2_num = sum(WTFINL * con * native * prime * (1L - male)),
        C2_den = sum(WTFINL * native * prime * (1L - male)),
        G_num = sum(WTFINL * con * native * youth),
        G_den = sum(WTFINL * native * youth),
        D_nat_w = sum(WTFINL * con * native),
        D_for_w = sum(WTFINL * con * foreign),
        E_num = sum(WTFINL * con * native * uhrs_val),
        E_den = sum(WTFINL * con * native * uhrs_ok),
        F_num = sum(WTFINL * con * foreign),
        F_den = sum(WTFINL * con),
        n_nat_prime_men_con = sum(con * native * prime * male)
      ), by = .(date, yr = YEAR)]
    }

    # 3.18 switching (YEAR >= 2011, emp, AGE >= 16, OCC 10-9799, IND 170-9669, CPSIDV > 0)
    s <- dt[date <= cut_sep & emp == 1L & CPSIDV > 0 &
              OCC >= 10L & OCC <= 9799L & IND >= 170L & IND <= 9669L]
    if (nrow(s)) {
      acc_switch[[idx]] <<- s[, .(CPSIDV, date, MISH, SEX, AGE, OCC, IND,
                                  EMPSAME, ACTSAME, WTFINL, LNKFW1MWT)]
    }

    # 4a deportations: h5_native_unrate_educ3_monthly (YEAR >= 2023, AGE 25-54, CITIZEN 1-3, LABFORCE 2)
    s <- dt[YEAR >= 2023L & date <= cut_aug & AGE >= 25L & AGE <= 54L & native == 1L & inlf == 1L &
              EDUC >= 2L & EDUC <= 110L]
    if (nrow(s)) {
      s[, educ3 := data.table::fcase(
        EDUC <= 72L, "Less than high school",
        EDUC == 73L, "High school diploma",
        default = "Some college or associate"
      )]
      acc_dep_educ[[idx]] <<- s[, .(
        unemp_w = sum(WTFINL * unemp),
        lf_w = sum(WTFINL),
        n_lf = .N
      ), by = .(educ3, year = YEAR, month = MONTH, date)]
    }

    # 4b deportations: h11_state_exposure_panel (50 states, no DC, YEAR >= 2022, AGE >= 16)
    s <- dt[YEAR >= 2022L & date <= cut_aug & STATEFIP != 11L]
    if (nrow(s)) {
      s[, `:=`(
        pa = as.integer(AGE >= 25L & AGE <= 54L),
        menoba = as.integer(AGE >= 25L & AGE <= 54L & native == 1L & SEX == 1L &
                            !is.na(EDUC) & EDUC >= 2L & EDUC <= 110L)
      )]
      acc_dep_state[[idx]] <<- s[, .(
        emp16_w = sum(WTFINL * emp),
        emp16_nc_w = sum(WTFINL * emp * noncit),
        pa_pop_w = sum(WTFINL * pa),
        pa_nc_emp_w = sum(WTFINL * pa * emp * noncit),
        pa_nat_pop_w = sum(WTFINL * pa * native),
        pa_nat_emp_w = sum(WTFINL * pa * native * emp),
        pa_menoba_pop_w = sum(WTFINL * menoba),
        pa_menoba_emp_w = sum(WTFINL * menoba * emp)
      ), by = .(STATEFIP, date)]
    }

    invisible(NULL)
  }

  ipumsr::read_ipums_micro_chunked(
    ddi, callback = ipumsr::IpumsSideEffectCallback$new(cb),
    vars = dplyr::all_of(b_vars),
    chunk_size = 1000000L, verbose = FALSE
  )

  # Assert exact monthly coverage in Extract B (2011-01..ref_date with only 2025-10 missing)
  obs_b_dates <- sort(unique(data.table::rbindlist(lapply(acc_switch, function(z) data.table::data.table(date = unique(z$date))))$date))
  expected_b_end <- if (mode == "parity") cut_sep else ref_date
  if (!length(obs_b_dates) || max(obs_b_dates) != expected_b_end) {
    stop("Extract B coverage mismatch: max date is ", if (length(obs_b_dates)) format(max(obs_b_dates), "%Y-%m") else "none",
         ", expected ", format(expected_b_end, "%Y-%m"))
  }
  exp_b <- seq(as.Date("2011-01-01"), expected_b_end, by = "month")
  miss_b <- setdiff(format(exp_b, "%Y-%m"), format(obs_b_dates, "%Y-%m"))
  if (length(setdiff(miss_b, "2025-10"))) {
    stop("Extract B has unexpected missing month(s): ", paste(setdiff(miss_b, "2025-10"), collapse = ", "))
  }

  # Assert earnings imputation flags are active in every month (guards against silent IPUMS flag drop).
  qt <- data.table::rbindlist(q_total_by_m)[, .(n_tot = sum(n_tot)), by = date]
  qi <- data.table::rbindlist(q_imp_by_m)[, .(n_imp = sum(n_imp)), by = date]
  qm <- merge(qt, qi, by = "date", all.x = TRUE)
  qm[is.na(n_imp), n_imp := 0L]
  if (any(qm$n_imp <= 0L)) {
    stop("Earnings quality flags (QEARNWEE/QHOURWAG) showed zero imputed records in: ",
         paste(format(qm[n_imp <= 0L]$date, "%Y-%m"), collapse = ", "))
  }

  out <- list()

  # ---- 3.3 age_employment ----
  ae <- data.table::rbindlist(acc_age_emp)[, .(
    population = sum(population), employed = sum(employed), unemp = sum(unemp), lf = sum(lf),
    n_population = sum(n_population), n_employed = sum(n_employed),
    n_unemp = sum(n_unemp), n_lf = sum(n_lf)
  ), by = .(date, age, educ)]
  data.table::setorder(ae, date, age, educ)
  out$age_employment <- ae
  rm(acc_age_emp); invisible(gc())

  # ---- 3.4 graduates & 3.5 graduates_matched ----
  g_base <- data.table::rbindlist(acc_grad)[, .(
    population = sum(population), unemp = sum(unemp), lf = sum(lf), n = sum(n)
  ), by = .(date, year, month, age, ba_only, not_enrolled)]
  rm(acc_grad); invisible(gc())

  make_grad_sample <- function(cond_dt, lbl) {
    cond_dt[, .(
      population = sum(population), unemp = sum(unemp), lf = sum(lf), n = sum(n)
    ), by = .(date, year, month)][, `:=`(
      sample = lbl,
      unemployment = 100 * unemp / lf,
      epop = 100 * (lf - unemp) / population,
      participation = 100 * lf / population
    )]
  }
  grads <- data.table::rbindlist(list(
    make_grad_sample(g_base[age <= 24L], "22-24 BA+, all enrollment"),
    make_grad_sample(g_base, "22-27 BA+, all enrollment"),
    make_grad_sample(g_base[not_enrolled == TRUE], "22-27 BA+, not enrolled"),
    make_grad_sample(g_base[age <= 25L & ba_only == TRUE & not_enrolled == TRUE], "22-25 BA only, not enrolled"),
    make_grad_sample(g_base[ba_only == TRUE & not_enrolled == TRUE], "22-27 BA only, not enrolled")
  ))
  data.table::setorder(grads, sample, date)
  data.table::setcolorder(grads, c("date","year","month","population","unemp","lf","n",
                                   "sample","unemployment","epop","participation"))
  out$graduates <- grads

  if (mode == "parity") {
    win_defs <- list(
      "January-September" = 1:9,
      "January-August" = 1:8,
      "July-September" = 7:9,
      "June-August" = 6:8
    )
    gm <- data.table::rbindlist(lapply(names(win_defs), function(wn) {
      grads[month %in% win_defs[[wn]], .(
        n_months = .N,
        unemployment = mean(unemployment),
        epop = mean(epop),
        participation = mean(participation),
        population = mean(population),
        unemp = mean(unemp),
        lf = mean(lf),
        mean_n = mean(n)
      ), by = .(sample, year)][, `:=`(
        window = wn,
        pooled_unemployment = 100 * unemp / lf,
        pooled_epop = 100 * (lf - unemp) / population
      )]
    }))
    data.table::setcolorder(gm, c("sample","year","n_months","unemployment","epop","participation",
                                  "population","unemp","lf","mean_n","window",
                                  "pooled_unemployment","pooled_epop"))
  } else {
    wmap <- build_annual_windows(grads$date, 2017L, cut_sep)
    gw <- merge(grads[, !c("year"), with = FALSE], wmap, by = "date", allow.cartesian = TRUE)
    gm <- gw[, .(
      n_months = .N,
      unemployment = mean(unemployment),
      epop = mean(epop),
      participation = mean(participation),
      population = mean(population),
      unemp = mean(unemp),
      lf = mean(lf),
      mean_n = mean(n),
      period_start = period_start[1L],
      period_end = period_end[1L],
      months_observed = months_observed[1L],
      label = label[1L]
    ), by = .(sample, year)][, `:=`(
      window = "trailing12_calendar",
      pooled_unemployment = 100 * unemp / lf,
      pooled_epop = 100 * (lf - unemp) / population
    )]
    data.table::setorder(gm, sample, year)
    data.table::setcolorder(gm, c("sample","year","n_months","unemployment","epop","participation",
                                  "population","unemp","lf","mean_n","window",
                                  "pooled_unemployment","pooled_epop",
                                  "period_start","period_end","months_observed","label"))
  }
  out$graduates_matched <- gm

  # ---- 3.6 mothers ----
  mb <- data.table::rbindlist(acc_mothers)[, lapply(.SD, sum),
    by = .(date, year, month, sex, age_sub, child_cell, ba_plus)]
  rm(acc_mothers); invisible(gc())

  age_map <- list("16-54" = c("16-24","25-44","45-54"),
                  "25-54" = c("25-44","45-54"),
                  "25-44" = c("25-44"))
  child_map <- list("All" = 0:4, "Under 3" = 0L, "Under 5" = 0:1, "Under 6" = 0:2,
                    "Youngest 6-17" = 3L, "No resident minor children" = 4L)
  educ_map <- list("All" = 0:1, "BA+" = 1L, "No BA" = 0L)
  sum_cols <- c("population","employed","unemp","lf","n_population","n_employed","n_unemp","n_lf",
                "home_family","want_job_known_reason","childcare_not_looking","family_not_looking",
                "absent_childcare","parttime_childcare","n_home_family","n_want_job_known_reason",
                "n_childcare_not_looking","n_family_not_looking","n_absent_childcare","n_parttime_childcare")
  m_list <- list()
  k <- 0L
  for (ab in names(age_map)) {
    s_a <- mb[age_sub %in% age_map[[ab]]]
    for (ch in names(child_map)) {
      s_c <- s_a[child_cell %in% child_map[[ch]]]
      for (ed in names(educ_map)) {
        k <- k + 1L
        s_e <- s_c[ba_plus %in% educ_map[[ed]]]
        agg <- s_e[, lapply(.SD, sum), by = .(date, year, month, sex), .SDcols = sum_cols]
        agg[, `:=`(age_band = ab, children = ch, education = ed)]
        m_list[[k]] <- agg
      }
    }
  }
  moth <- data.table::rbindlist(m_list)
  moth[, `:=`(
    participation = 100 * lf / population,
    epop = 100 * employed / population,
    unemployment = 100 * unemp / lf,
    home_family_pct = 100 * home_family / population,
    childcare_not_looking_pct = 100 * childcare_not_looking / population,
    family_not_looking_pct = 100 * family_not_looking / population,
    absent_childcare_pct = 100 * absent_childcare / population,
    parttime_childcare_pct = 100 * parttime_childcare / population,
    childcare_share_known_wantjob = data.table::fifelse(
      want_job_known_reason > 0, 100 * childcare_not_looking / want_job_known_reason, NA_real_)
  )]
  data.table::setorder(moth, date, sex, age_band, children, education)
  data.table::setcolorder(moth, c(
    "date","population","employed","unemp","lf","n_population","n_employed","n_unemp","n_lf",
    "home_family","want_job_known_reason","childcare_not_looking","family_not_looking",
    "absent_childcare","parttime_childcare","n_home_family","n_want_job_known_reason",
    "n_childcare_not_looking","n_family_not_looking","n_absent_childcare","n_parttime_childcare",
    "sex","age_band","children","education","participation","epop","unemployment",
    "home_family_pct","childcare_not_looking_pct","family_not_looking_pct",
    "absent_childcare_pct","parttime_childcare_pct","childcare_share_known_wantjob","year","month"
  ))
  out$mothers <- moth

  # ---- 3.7 mothers_native ----
  mn_m <- data.table::rbindlist(acc_moth_nat)[, .(
    emp_w = sum(emp_w), pop_w = sum(pop_w), n = sum(n)
  ), by = .(date, kid5)]
  rm(acc_moth_nat); invisible(gc())
  end_dates <- seq(as.Date("2018-01-01"), max(mn_m$date), by = "month")
  mn_rows <- list(); kk <- 0L
  for (W in c(6L, 12L)) {
    for (td in end_dates) {
      td <- as.Date(td, origin = "1970-01-01")
      lo <- seq(td, by = "-1 month", length.out = W)[W]
      sub <- mn_m[date >= lo & date <= td]
      kk <- kk + 1L
      mn_rows[[kk]] <- sub[, .(
        epop = 100 * sum(emp_w) / sum(pop_w),
        months_observed = .N,
        n = sum(n)
      ), by = kid5][, `:=`(date = td, window_months = W, expected_months = W)]
    }
  }
  mn_out <- data.table::rbindlist(mn_rows)
  data.table::setorder(mn_out, window_months, date, kid5)
  data.table::setcolorder(mn_out, c("kid5","epop","months_observed","n","date","window_months","expected_months"))
  out$mothers_native <- mn_out

  # ---- 3.8 age_profiles & 3.9 age_distribution ----
  ind_dt <- data.table::rbindlist(acc_ind)
  rm(acc_ind); invisible(gc())
  xwalk <- data.table::fread(file.path(support_dir, "industry_crosswalk.csv"))
  # Set code vintage from survey year BEFORE pooling across Dec 2025 / 2026!
  ind_dt[, vintage := data.table::fcase(year <= 2019L, 2012L, year <= 2024L, 2017L, default = 2022L)]
  ind_dt <- merge(ind_dt, xwalk[, .(vintage, ind, group)], by = c("vintage", "ind"), all.x = TRUE)
  if (anyNA(ind_dt$group)) {
    bad <- unique(ind_dt[is.na(group), .(vintage, ind)])
    stop("Unmapped CPS industry codes in age_profiles: ",
         paste(sprintf("%d:%d", bad$vintage, bad$ind), collapse = ", "))
  }
  det_lbls <- unique(xwalk[vintage == 2022L & ind %in% DETAIL_IND_CODES,
                           .(group = paste0("D", ind), description)])
  all_ind_labels <- c(INDUSTRY_LABELS, stats::setNames(det_lbls$description, det_lbls$group),
                      "TOTAL" = "All industries")

  if (mode == "parity") {
    ind_dt[, `:=`(win_year = year, months_observed = 9L,
                  period_start = sprintf("%04d-01-01", year),
                  period_end = sprintf("%04d-09-01", year),
                  label = sprintf("Jan–Sep %d", year))]
    ind_w <- ind_dt
  } else {
    wmap_ind <- build_annual_windows(ind_dt$date, 2018L, cut_sep)
    data.table::setnames(wmap_ind, "year", "win_year")
    ind_w <- merge(ind_dt, wmap_ind, by = "date", allow.cartesian = TRUE)
  }

  summarize_ind_scope <- function(z, scope_name) {
    zc <- data.table::copy(z)
    if (scope_name == "Total") zc[, group := "TOTAL"]
    if (scope_name == "Detailed supplement") {
      zc <- zc[ind %in% DETAIL_IND_CODES]
      zc[, group := paste0("D", ind)]
    }
    data.table::rbindlist(lapply(c("All employed", "BA+"), function(pop) {
      zz <- if (pop == "BA+") zc[ba == TRUE] else zc
      a <- zz[, .(
        n_person_months = .N,
        employment = sum(wtfinl) / months_observed[1L],
        young_employment = sum(wtfinl * (age >= 22L & age <= 27L)) / months_observed[1L],
        age30_54_employment = sum(wtfinl * (age >= 30L & age <= 54L)) / months_observed[1L],
        young_share = 100 * sum(wtfinl * (age >= 22L & age <= 27L)) / sum(wtfinl),
        under30_share = 100 * sum(wtfinl * (age < 30L)) / sum(wtfinl),
        age55plus_share = 100 * sum(wtfinl * (age >= 55L)) / sum(wtfinl),
        median_age = weighted_median_age(age, wtfinl),
        mean_age_16_64 = sum(wtfinl * age * (age <= 64L)) / sum(wtfinl * (age <= 64L)),
        period_start = period_start[1L],
        period_end = period_end[1L],
        months_observed = months_observed[1L],
        label = label[1L]
      ), by = .(year = win_year, group)]
      h <- zz[, .(w = sum(wtfinl), y = sum(wtfinl * (age >= 22L & age <= 27L))),
              by = .(year = win_year, group, hh)]
      h <- merge(h, a[, .(year, group, p = young_share / 100)], by = c("year", "group"))
      se <- h[, .(
        n_households = .N,
        young_share_se = if (.N > 1L) 100 * sqrt(.N / (.N - 1L) * sum((y - p * w)^2)) / sum(w) else NA_real_
      ), by = .(year, group)]
      res <- merge(a, se, by = c("year", "group"))
      res[, `:=`(population = pop, scope = scope_name)]
      res
    }))
  }
  ap <- data.table::rbindlist(lapply(c("Industry groups", "Detailed supplement", "Total"),
                                     function(sc) summarize_ind_scope(ind_w, sc)))
  ap[, industry := unname(all_ind_labels[group])]
  ap[is.na(industry), industry := group]
  ap[, exact_naics3 := grepl("^[0-9]{3}$", group)]
  if (mode == "parity") {
    ap[, c("period_start","period_end","months_observed","label") := NULL]
    data.table::setcolorder(ap, c("year","group","n_person_months","employment","young_employment",
                                  "age30_54_employment","young_share","under30_share","age55plus_share",
                                  "median_age","mean_age_16_64","n_households","young_share_se",
                                  "population","scope","industry","exact_naics3"))
  } else {
    data.table::setcolorder(ap, c("year","group","n_person_months","employment","young_employment",
                                  "age30_54_employment","young_share","under30_share","age55plus_share",
                                  "median_age","mean_age_16_64","n_households","young_share_se",
                                  "population","scope","industry","exact_naics3",
                                  "period_start","period_end","months_observed","label"))
  }
  data.table::setorder(ap, scope, population, year, group)
  out$age_profiles <- ap

  # 3.9 age_distribution
  ind_w[, age_band := data.table::fcase(
    age <= 21L, "16-21", age <= 27L, "22-27", age <= 34L, "28-34",
    age <= 44L, "35-44", age <= 54L, "45-54", age <= 64L, "55-64", default = "65+"
  )]
  dist_groups_det <- c(7380L, 7470L, 7580L, 7590L)
  make_dist <- function(zz, pop) {
    d1 <- zz[, .(employment = sum(wtfinl) / months_observed[1L], n_person_months = .N,
                 period_start = period_start[1L], period_end = period_end[1L],
                 months_observed = months_observed[1L], label = label[1L]),
             by = .(group, year = win_year, age_band)]
    d2 <- zz[ind %in% dist_groups_det,
             .(employment = sum(wtfinl) / months_observed[1L], n_person_months = .N,
               period_start = period_start[1L], period_end = period_end[1L],
               months_observed = months_observed[1L], label = label[1L]),
             by = .(group = paste0("D", ind), year = win_year, age_band)]
    d3 <- zz[, .(employment = sum(wtfinl) / months_observed[1L], n_person_months = .N,
                 period_start = period_start[1L], period_end = period_end[1L],
                 months_observed = months_observed[1L], label = label[1L]),
             by = .(year = win_year, age_band)][, group := "TOTAL"]
    dd <- data.table::rbindlist(list(d1, d2, d3), use.names = TRUE)
    dd[, share := 100 * employment / sum(employment), by = .(group, year)]
    dd[, population := pop]
    dd
  }
  ad <- data.table::rbindlist(list(make_dist(ind_w, "All employed"), make_dist(ind_w[ba == TRUE], "BA+")))
  ad[, industry := unname(all_ind_labels[group])]
  ad[is.na(industry), industry := group]
  if (mode == "parity") {
    ad[, c("period_start","period_end","months_observed","label") := NULL]
    data.table::setcolorder(ad, c("group","year","age_band","employment","n_person_months",
                                  "share","population","industry"))
  } else {
    data.table::setcolorder(ad, c("group","year","age_band","employment","n_person_months",
                                  "share","population","industry",
                                  "period_start","period_end","months_observed","label"))
  }
  data.table::setorder(ad, population, group, year, age_band)
  out$age_distribution <- ad
  rm(ind_dt, ind_w); invisible(gc())

  # ---- 3.10 wage_nominal, 3.11 wage_real, 3.12 wage_linked ----
  wd <- data.table::rbindlist(acc_wages)
  rm(acc_wages); invisible(gc())
  wd[, `:=`(
    ew = data.table::fifelse(!is.na(EARNWEEK2) & EARNWEEK2 > 0 & EARNWEEK2 < 999999, EARNWEEK2, NA_real_),
    hw = data.table::fifelse(!is.na(HOURWAGE2) & HOURWAGE2 > 0 & HOURWAGE2 < 999, HOURWAGE2, NA_real_),
    uh = data.table::fifelse(!is.na(UHRSWORKORG) & UHRSWORKORG > 0L & UHRSWORKORG < 997L, as.numeric(UHRSWORKORG), NA_real_),
    uhrs = data.table::fifelse(!is.na(UHRSWORKT) & UHRSWORKT < 997L, as.numeric(UHRSWORKT), NA_real_)
  )]
  wd[, hours := data.table::fifelse(!is.na(uh), uh, uhrs)]
  wd[, wage := data.table::fifelse(!is.na(hw), hw, data.table::fifelse(!is.na(hours) & hours >= 1, ew / hours, NA_real_))]
  wd <- wd[!imputed & !is.na(wage) & wage >= 2 & wage < 500]

  # 3.10 wage_nominal (YEAR >= 2020, native, EARNWT > 0)
  wn_in <- wd[year >= 2020L & native == 1L & !is.na(EARNWT) & EARNWT > 0]
  ends_n <- seq(as.Date("2021-06-01"), max(wn_in$date), by = "month")
  roll_wage <- function(dat, val_col, ends_vec, W) {
    data.table::rbindlist(lapply(ends_vec, function(td) {
      lo <- seq(td, by = "-1 month", length.out = W)[W]
      sub <- dat[date >= lo & date <= td]
      if (!nrow(sub)) return(NULL)
      data.table::data.table(
        date = td, window = W, pctile = paste0("p", 100 * WAGE_PCTS),
        wage = band_pcts(sub[[val_col]], sub$EARNWT),
        n = nrow(sub), months = data.table::uniqueN(sub$date)
      )
    }))
  }
  wn <- data.table::rbindlist(list(roll_wage(wn_in, "wage", ends_n, 6L),
                                   roll_wage(wn_in, "wage", ends_n, 12L)))
  data.table::setorder(wn, window, pctile, date)
  wn[, lag_date := date %m-% months(12)]
  wn[, wage_lag12 := wn[.(window, pctile, lag_date), on = .(window, pctile, date), x.wage]]
  wn[, `:=`(yoy = wage / wage_lag12 - 1, lag_date = NULL)]
  wn <- wn[date >= as.Date("2023-01-01")]
  out$wage_nominal <- wn

  # 3.11 wage_real (YEAR >= 2018, native, EARNWT > 0, CPI-U NSA deflated)
  cpi_dt <- data.table::as.data.table(cpi_nsa)
  cpi_dt[, date := as.Date(date)]
  wr_in <- wd[year >= 2018L & native == 1L & !is.na(EARNWT) & EARNWT > 0]
  wr_in <- merge(wr_in, cpi_dt[, .(date, cpi)], by = "date", all.x = TRUE)
  if (anyNA(wr_in$cpi)) {
    stop("Missing CPI-U NSA (CUUR0000SA0) for wage month(s): ",
         paste(format(sort(unique(wr_in[is.na(cpi)]$date)), "%Y-%m"), collapse = ", "))
  }
  base_date <- if (mode == "parity") as.Date("2026-08-01") else max(cpi_dt$date[cpi_dt$date <= cut_aug])
  base_cpi <- cpi_dt[date == base_date]$cpi[1L]
  if (is.na(base_cpi)) stop("Missing base CPI for ", format(base_date, "%Y-%m"))
  wr_in[, real_wage := wage * base_cpi / cpi]
  ends_r <- seq(as.Date("2018-06-01"), max(wr_in$date), by = "month")
  wr <- data.table::rbindlist(list(roll_wage(wr_in, "real_wage", ends_r, 6L),
                                   roll_wage(wr_in, "real_wage", ends_r, 12L)))
  data.table::setorder(wr, window, pctile, date)
  wr[, lag_date := date %m-% months(12)]
  wr[, wage_lag12 := wr[.(window, pctile, lag_date), on = .(window, pctile, date), x.wage]]
  wr[, `:=`(yoy = wage / wage_lag12 - 1, lag_date = NULL)]
  wr <- wr[!is.na(yoy)]
  out$wage_real <- wr

  # 3.12 wage_linked (YEAR >= 2021, NO EARNWT filter, native at MISH 4 only)
  wl_in <- wd[year >= 2021L & CPSIDP > 0]
  m4 <- wl_in[mish == 4L & native == 1L, .(CPSIDP, d0 = date, w0 = wage)]
  m4[, date := d0 %m+% months(12)]
  m8 <- wl_in[mish == 8L, .(CPSIDP, date, w1 = wage)]
  lk_w <- merge(m4, m8, by = c("CPSIDP", "date"))
  lk_w[, dl := log(w1 / w0)]
  data.table::setorder(lk_w, d0, w0, CPSIDP)
  lk_w[, q1 := (data.table::frank(w0, ties.method = "first") / .N) <= 0.25, by = d0]
  wl <- lk_w[, .(
    med_all = stats::median(dl),
    n_all = .N,
    med_q1 = stats::median(dl[q1]),
    n_q1 = sum(q1)
  ), by = date][order(date)]
  # 6-calendar-month rolling average of medians present (Oct 2026 has no link -> gap)
  wl[, `:=`(
    ma6_all = vapply(seq_len(.N), function(i) {
      lo <- seq(date[i], by = "-1 month", length.out = 6L)[6L]
      mean(med_all[date >= lo & date <= date[i]])
    }, numeric(1L)),
    ma6_q1 = vapply(seq_len(.N), function(i) {
      lo <- seq(date[i], by = "-1 month", length.out = 6L)[6L]
      mean(med_q1[date >= lo & date <= date[i]])
    }, numeric(1L))
  )]
  out$wage_linked <- wl
  rm(wd, wn_in, wr_in, wl_in, m4, m8, lk_w); invisible(gc())

  # ---- 3.13 flows ----
  fl <- data.table::rbindlist(acc_flows)
  rm(acc_flows); invisible(gc())
  data.table::setorder(fl, CPSIDP, date)
  fl[, `:=`(
    next_date = data.table::shift(date, -1L),
    next_mish = data.table::shift(MISH, -1L),
    next_emp = data.table::shift(emp, -1L),
    next_unemp = data.table::shift(unemp, -1L),
    next_nilf = data.table::shift(nilf, -1L)
  ), by = CPSIDP]
  fl <- fl[!is.na(next_date) & next_date == (date %m+% months(1)) & next_mish == MISH + 1L]
  fl[, wt := data.table::fifelse(!is.na(LNKFW1MWT) & LNKFW1MWT > 0, LNKFW1MWT, WTFINL)]
  calc_flows <- function(sub, lbl) {
    sub[, .(
      UE = sum(wt * unemp * next_emp) / sum(wt * unemp),
      UN = sum(wt * unemp * next_nilf) / sum(wt * unemp),
      EU = sum(wt * emp * next_unemp) / sum(wt * emp),
      EN = sum(wt * emp * next_nilf) / sum(wt * emp),
      NE = sum(wt * nilf * next_emp) / sum(wt * nilf),
      n_u = sum(unemp)
    ), by = date][, grp := lbl][]
  }
  flows_out <- data.table::rbindlist(list(
    calc_flows(fl[native == 1L & prime == 1L], "Native prime-age"),
    calc_flows(fl[foreign == 1L & prime == 1L], "Foreign-born prime-age"),
    calc_flows(fl[native == 1L & prime == 1L & noncollege == 1L], "Native prime, no BA")
  ))
  data.table::setorder(flows_out, grp, date)
  out$flows <- flows_out
  rm(fl); invisible(gc())

  # ---- 3.14 duration ----
  dur_m <- data.table::rbindlist(acc_dur)[, .(
    sum_w = sum(sum_w), sum_dur_w = sum(sum_dur_w), sum_27p_w = sum(sum_27p_w), n = sum(n)
  ), by = .(date, yr, grp)]
  rm(acc_dur); invisible(gc())
  if (mode == "parity") {
    dur_out <- dur_m[, .(
      mean_dur = sum(sum_dur_w) / sum(sum_w),
      share_27plus = sum(sum_27p_w) / sum(sum_w),
      n = sum(n)
    ), by = .(yr, grp)][order(grp, yr)]
  } else {
    wmap_d <- build_annual_windows(dur_m$date, 2015L, cut_aug)
    dw <- merge(dur_m, wmap_d, by = "date", allow.cartesian = TRUE)
    dur_out <- dw[, .(
      mean_dur = sum(sum_dur_w) / sum(sum_w),
      share_27plus = sum(sum_27p_w) / sum(sum_w),
      n = sum(n),
      period_start = period_start[1L],
      period_end = period_end[1L],
      months_observed = months_observed[1L],
      label = label[1L]
    ), by = .(yr = year, grp)][order(grp, yr)]
  }
  out$duration <- dur_out

  # ---- 3.15 prime_sex ----
  ps <- data.table::rbindlist(acc_psex)[, .(emp_w = sum(emp_w), pop_w = sum(pop_w)), by = .(sex, yr, mo)]
  ps[, `:=`(epop = emp_w / pop_w, pop_k = pop_w / 1000)]
  ps <- ps[, .(sex, yr, mo, epop, pop_k)][order(sex, yr, mo)]
  out$prime_sex <- ps
  rm(acc_psex)

  # ---- 3.16 nativity ----
  nat <- data.table::rbindlist(acc_nat)[, lapply(.SD, sum), by = .(yr, mo)]
  nat[, `:=`(epop_nat = emp_nat / pop_nat, unrate_nat = un_nat / lf_nat)]
  data.table::setorder(nat, yr, mo)
  data.table::setcolorder(nat, c("yr","mo","emp_nat","emp_for","emp_tot","pop_nat","pop_for",
                                 "lf_nat","un_nat","n_noncit","n_native","n_total",
                                 "epop_nat","unrate_nat"))
  out$nativity <- nat
  rm(acc_nat)

  # ---- 3.17 construction ----
  cm <- data.table::rbindlist(acc_con)[, lapply(.SD, sum), by = .(date, yr)]
  rm(acc_con); invisible(gc())
  if (mode == "parity") {
    con_out <- cm[, .(
      A_nat_prime_men_con_rate = sum(A_num) / sum(A_den),
      B_nat_prime_men_noba_rate = sum(B_num) / sum(B_den),
      C_nat_prime_all_con_rate = sum(C_num) / sum(C_den),
      C2_nat_prime_women_con_rate = sum(C2_num) / sum(C2_den),
      G_nat_youth_con_rate = sum(G_num) / sum(G_den),
      D_nat_con_emp_mil = sum(D_nat_w) / 1e6 / 8,
      D_for_con_emp_mil = sum(D_for_w) / 1e6 / 8,
      E_nat_con_hours = sum(E_num) / sum(E_den),
      F_for_share_con = sum(F_num) / sum(F_den),
      n_nat_prime_men_con = sum(n_nat_prime_men_con)
    ), by = yr][order(yr)]
  } else {
    wmap_c <- build_annual_windows(cm$date, 2015L, cut_aug)
    cw <- merge(cm, wmap_c, by = "date", allow.cartesian = TRUE)
    con_out <- cw[, .(
      A_nat_prime_men_con_rate = sum(A_num) / sum(A_den),
      B_nat_prime_men_noba_rate = sum(B_num) / sum(B_den),
      C_nat_prime_all_con_rate = sum(C_num) / sum(C_den),
      C2_nat_prime_women_con_rate = sum(C2_num) / sum(C2_den),
      G_nat_youth_con_rate = sum(G_num) / sum(G_den),
      D_nat_con_emp_mil = sum(D_nat_w) / 1e6 / months_observed[1L],
      D_for_con_emp_mil = sum(D_for_w) / 1e6 / months_observed[1L],
      E_nat_con_hours = sum(E_num) / sum(E_den),
      F_for_share_con = sum(F_num) / sum(F_den),
      n_nat_prime_men_con = sum(n_nat_prime_men_con),
      period_start = period_start[1L],
      period_end = period_end[1L],
      months_observed = months_observed[1L],
      label = label[1L]
    ), by = .(yr = year)][order(yr)]
  }
  out$construction <- con_out

  # ---- 3.18 switching ----
  sw <- data.table::rbindlist(acc_switch)
  rm(acc_switch); invisible(gc())
  data.table::setorder(sw, CPSIDV, date)
  sw[, `:=`(
    prev_date = data.table::shift(date, 1L),
    prev_mish = data.table::shift(MISH, 1L),
    prev_sex  = data.table::shift(SEX, 1L),
    prev_age  = data.table::shift(AGE, 1L),
    prev_occ  = data.table::shift(OCC, 1L),
    prev_ind  = data.table::shift(IND, 1L),
    prev_wt   = data.table::shift(WTFINL, 1L),
    prev_lwt  = data.table::shift(LNKFW1MWT, 1L)
  ), by = CPSIDV]
  # CPSIDV already validates longitudinal age/sex/race consistency (including 80->85 topcode jumps);
  # matches 3_build_links.R where `AGE - AGE_0 %between% c(0, 1)` evaluated as non-filtering.
  sw <- sw[!is.na(prev_date) &
             date == (prev_date %m+% months(1)) &
             MISH %in% c(2L, 3L, 4L, 6L, 7L, 8L) &
             prev_mish == MISH - 1L &
             SEX == prev_sex]
  sw <- sw[EMPSAME %in% c(1L, 2L) & (EMPSAME == 1L | ACTSAME %in% c(1L, 2L))]
  # Drop Census code-vintage transition months
  sw <- sw[!date %in% as.Date(c("2014-01-01", "2020-01-01", "2025-01-01"))]

  occ_breaks <- c(10L,500L,1000L,1300L,1600L,2000L,2100L,2200L,2600L,3000L,3600L,3700L,
                  4000L,4200L,4300L,4700L,5000L,6000L,6200L,7000L,7700L,9000L)
  ind_breaks <- c(170L,370L,570L,770L,1070L,4070L,4670L,6070L,6470L,6870L,7070L,7270L,
                  7570L,7580L,7860L,7970L,8560L,8660L,8770L,9370L)
  sw[, `:=`(
    occ_m = as.integer(findInterval(OCC, occ_breaks) != findInterval(prev_occ, occ_breaks)),
    ind_s = as.integer(findInterval(IND, ind_breaks) != findInterval(prev_ind, ind_breaks)),
    is_mover = as.integer(EMPSAME == 1L),
    is_duty  = as.integer(EMPSAME == 2L & ACTSAME == 2L),
    wt = data.table::fifelse(!is.na(prev_lwt) & prev_lwt > 0, prev_lwt, prev_wt)
  )]
  noise <- data.table::fread(file.path(support_dir, "noise_pooled.csv"))
  e_occ <- if ("occ_major" %in% names(noise)) noise$occ_major[1L] else stop("Missing occ_major in noise_pooled.csv")
  e_ind <- if ("ind_sector" %in% names(noise)) noise$ind_sector[1L] else stop("Missing ind_sector in noise_pooled.csv")
  adj_noise <- function(obs, e) pmax((obs - e) / (1 - e), 0)

  sw_out <- sw[, .(
    n = .N,
    mover = sum(wt * is_mover) / sum(wt),
    duty  = sum(wt * is_duty) / sum(wt),
    occ_raw = sum(wt * occ_m) / sum(wt),
    ind_raw = sum(wt * ind_s) / sum(wt),
    occ_mover_raw = sum(wt * is_mover * occ_m) / sum(wt * is_mover),
    ind_mover_raw = sum(wt * is_mover * ind_s) / sum(wt * is_mover),
    occ_duty_raw  = sum(wt * is_duty * occ_m) / sum(wt * is_duty)
  ), by = date][order(date)]
  sw_out[, `:=`(
    occ_adj = mover * adj_noise(occ_mover_raw, e_occ) + duty * adj_noise(occ_duty_raw, e_occ),
    occ_adj_within = duty * adj_noise(occ_duty_raw, e_occ),
    ind_adj = mover * adj_noise(ind_mover_raw, e_ind)
  )]
  out$switching <- sw_out
  rm(sw); invisible(gc())

  # ---- 4a deportations: dep_educ3_unrate (h5_native_unrate_educ3_monthly) ----
  de <- data.table::rbindlist(acc_dep_educ)[, .(
    unemp_w = sum(unemp_w), lf_w = sum(lf_w), n_lf = sum(n_lf)
  ), by = .(educ3, year, month, date)][order(educ3, date)]
  rm(acc_dep_educ)
  de[, unrate := unemp_w / lf_w]
  de[, c("unrate_3m", "months_in_window") := {
    u3 <- numeric(.N); nm <- integer(.N)
    for (i in seq_len(.N)) {
      lo <- seq(date[i], by = "-1 month", length.out = 3L)[3L]
      j <- which(date >= lo & date <= date[i])
      u3[i] <- sum(unemp_w[j]) / sum(lf_w[j])
      nm[i] <- length(j)
    }
    list(u3, nm)
  }, by = educ3]
  out$dep_educ3_unrate <- de[, .(educ3, year, month, unrate, unrate_3m, months_in_window, n_lf)]

  # ---- 4b deportations: dep_state_exposure (h11_state_exposure_panel) ----
  ds <- data.table::rbindlist(acc_dep_state)[, lapply(.SD, sum), by = .(STATEFIP, date)]
  rm(acc_dep_state); invisible(gc())
  e_base <- ds[date >= as.Date("2022-01-01") & date <= as.Date("2024-12-01"),
               .(E = sum(emp16_nc_w) / sum(emp16_w)), by = STATEFIP]
  post_end <- cut_aug
  post_start <- seq(post_end, by = "-11 months", length.out = 2L)[2L]
  agg_state_win <- function(sub, suffix) {
    nm <- data.table::uniqueN(sub$date)
    r <- sub[, .(
      nc_emp_pp = 100 * sum(pa_nc_emp_w) / sum(pa_pop_w),
      nat_epop = 100 * sum(pa_nat_emp_w) / sum(pa_nat_pop_w),
      nat_share = sum(pa_nat_pop_w) / sum(pa_pop_w),
      nat_menoba_epop = 100 * sum(pa_menoba_emp_w) / sum(pa_menoba_pop_w),
      pop = sum(pa_pop_w) / nm
    ), by = STATEFIP]
    data.table::setnames(r, c("nc_emp_pp","nat_epop","nat_share","nat_menoba_epop","pop"),
                         paste0(c("nc_emp_pp","nat_epop","nat_share","nat_menoba_epop","pop"), suffix))
    r
  }
  s_pre  <- agg_state_win(ds[date >= as.Date("2024-01-01") & date <= as.Date("2024-12-01")], "_pre")
  s_post <- agg_state_win(ds[date >= post_start & date <= post_end], "_post")
  sp <- merge(US_STATES_50, s_pre, by = "STATEFIP")
  sp <- merge(sp, s_post, by = "STATEFIP")
  sp <- merge(sp, e_base, by = "STATEFIP")
  sp[, `:=`(
    d_nc = nc_emp_pp_post - nc_emp_pp_pre,
    d_nat_epop = nat_epop_post - nat_epop_pre,
    d_nat_menoba = nat_menoba_epop_post - nat_menoba_epop_pre,
    nat_jobs_beyond_pop = (nat_epop_post - nat_epop_pre) * nat_share_pre,
    E10 = 10 * E
  )]
  data.table::setorder(sp, state_name)
  cols_sp <- c("state_name","nc_emp_pp_pre","nat_epop_pre","nat_share_pre","nat_menoba_epop_pre","pop_pre",
               "nc_emp_pp_post","nat_epop_post","nat_share_post","nat_menoba_epop_post","pop_post",
               "E","d_nc","d_nat_epop","d_nat_menoba","nat_jobs_beyond_pop","E10","abb")
  if (mode == "production") {
    sp[, `:=`(post_start = format(post_start, "%Y-%m-%d"),
              post_end = format(post_end, "%Y-%m-%d"))]
    cols_sp <- c(cols_sp, "post_start", "post_end")
  }
  out$dep_state_exposure <- sp[, ..cols_sp]

  out
}
