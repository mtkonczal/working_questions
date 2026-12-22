# IPUMS CPS API extract definitions & download + auxiliary BLS series pull.
# Credentials: IPUMS_API_KEY and BLS_KEY read via Sys.getenv() (never logged or written to disk).
# BLS helper pattern adapted from collections/eci/R/bls_api.R (not sourced across collections).

suppressPackageStartupMessages({
  library(ipumsr)
  library(httr2)
  library(jsonlite)
  library(dplyr)
})

IPUMS_KNOWN_MISSING_YM <- c("2025-10")  # October 2025 lapse in appropriations: no CPS survey

# Return sorted basic monthly CPS sample names in [start_ym, end_ym], excluding March ASEC (_03s).
select_cps_basic_samples <- function(start_ym, end_ym, sample_info = NULL) {
  if (is.null(sample_info)) {
    key <- Sys.getenv("IPUMS_API_KEY")
    if (!nzchar(key)) stop("IPUMS_API_KEY is not set in the environment.")
    sample_info <- ipumsr::get_sample_info("cps")
  }
  names_all <- as.character(sample_info$name)
  basic <- names_all[grepl("^cps[0-9]{4}_[0-9]{2}[bs]$", names_all) & !grepl("_03s$", names_all)]
  ym <- sub("^cps([0-9]{4})_([0-9]{2})[bs]$", "\\1-\\2", basic)
  keep <- ym >= start_ym & ym <= end_ym
  df <- data.frame(name = basic[keep], ym = ym[keep], stringsAsFactors = FALSE)
  df <- df[order(df$ym, df$name), ]

  if (!(end_ym %in% df$ym)) {
    attr(df, "missing_target") <- TRUE
    return(df)
  }
  if (anyDuplicated(df$ym)) {
    dups <- unique(df$ym[duplicated(df$ym)])
    stop("Duplicate basic monthly CPS samples for year-month(s): ", paste(dups, collapse = ", "))
  }

  # Assert every calendar month in [start_ym, end_ym] is present except known missing survey months.
  expected_dates <- seq(as.Date(paste0(start_ym, "-01")), as.Date(paste0(end_ym, "-01")), by = "month")
  expected_ym <- format(expected_dates, "%Y-%m")
  missing_ym <- setdiff(expected_ym, df$ym)
  unexpected_missing <- setdiff(missing_ym, IPUMS_KNOWN_MISSING_YM)
  if (length(unexpected_missing)) {
    stop("Unexpected missing IPUMS CPS samples: ", paste(unexpected_missing, collapse = ", "))
  }
  attr(df, "missing_target") <- FALSE
  df
}

define_extract_a <- function(samples, ref_month) {
  ipumsr::define_extract_micro(
    collection = "cps",
    description = sprintf("Working Macro IPUMS Extract A (1989-%s): age/educ unemployment", ref_month),
    samples = samples,
    variables = c("YEAR", "MONTH", "AGE", "EMPSTAT", "LABFORCE", "EDUC", "WTFINL"),
    data_format = "fixed_width",
    data_structure = "rectangular",
    rectangular_on = "P"
  )
}

define_extract_b <- function(samples, ref_month) {
  plain_vars <- c(
    "YEAR", "MONTH", "MISH", "CPSID", "CPSIDP", "CPSIDV",
    "WTFINL", "EARNWT", "LNKFW1MWT",
    "AGE", "SEX", "CITIZEN", "STATEFIP", "NCHLT5", "YNGCH",
    "EMPSTAT", "LABFORCE", "DURUNEMP",
    "EDUC", "SCHLCOLL",
    "OCC", "IND", "IND1990",
    "EMPSAME", "ACTSAME",
    "UHRSWORKT", "UHRSWORKORG", "EARNWEEK2", "HOURWAGE2",
    "NILFACT", "WNLOOK", "WHYABSNT", "WHYPTLWK"
  )
  vars <- c(
    as.list(plain_vars),
    list(
      ipumsr::var_spec("EARNWEEK", data_quality_flags = TRUE),
      ipumsr::var_spec("HOURWAGE", data_quality_flags = TRUE)
    )
  )
  ipumsr::define_extract_micro(
    collection = "cps",
    description = sprintf("Working Macro IPUMS Extract B (2011-%s): core labor, wages, flows, switching, AI occs", ref_month),
    samples = samples,
    variables = vars,
    data_format = "fixed_width",
    data_structure = "rectangular",
    rectangular_on = "P"
  )
}

download_ipums_pair <- function(ref_month, dest_dir) {
  dir.create(dest_dir, recursive = TRUE, showWarnings = FALSE)
  info <- ipumsr::get_sample_info("cps")
  sa <- select_cps_basic_samples("1989-01", ref_month, info)
  if (isTRUE(attr(sa, "missing_target"))) {
    return(list(status = "not_posted", target = ref_month))
  }
  sb <- select_cps_basic_samples("2011-01", ref_month, info)
  if (isTRUE(attr(sb, "missing_target"))) {
    return(list(status = "not_posted", target = ref_month))
  }

  cat(sprintf("Submitting IPUMS Extract A (%d samples, 1989-01..%s) and Extract B (%d samples, 2011-01..%s)...\n",
              nrow(sa), ref_month, nrow(sb), ref_month))
  sub_a <- ipumsr::submit_extract(define_extract_a(sa$name, ref_month))
  sub_b <- ipumsr::submit_extract(define_extract_b(sb$name, ref_month))
  cat(sprintf("Submitted Extract A #%d and Extract B #%d; waiting for IPUMS...\n",
              sub_a$number, sub_b$number))

  ready_a <- ipumsr::wait_for_extract(sub_a, verbose = TRUE)
  dir_a <- file.path(dest_dir, "extract_a")
  dir.create(dir_a, recursive = TRUE, showWarnings = FALSE)
  ddi_a <- ipumsr::download_extract(ready_a, download_dir = dir_a, overwrite = TRUE)

  ready_b <- ipumsr::wait_for_extract(sub_b, verbose = TRUE)
  dir_b <- file.path(dest_dir, "extract_b")
  dir.create(dir_b, recursive = TRUE, showWarnings = FALSE)
  ddi_b <- ipumsr::download_extract(ready_b, download_dir = dir_b, overwrite = TRUE)

  list(
    status = "ok",
    extract_a = list(number = sub_a$number, n_samples = nrow(sa), ddi = unname(ddi_a[1L])),
    extract_b = list(number = sub_b$number, n_samples = nrow(sb), ddi = unname(ddi_b[1L]))
  )
}

# ---- Auxiliary BLS v2 series (CUUR0000SA0 + official native-born prime-age EPOP) ----
BLS_URL <- "https://api.bls.gov/publicAPI/v2/timeseries/data/"
IPUMS_BLS_SERIES <- c(
  "CUUR0000SA0",
  "LNU00073417", "LNU00073418", "LNU00073419",
  "LNU02073417", "LNU02073418", "LNU02073419"
)

bls_post_aux <- function(series, start_year, end_year, max_tries = 3L) {
  key <- Sys.getenv("BLS_KEY")
  if (!nzchar(key)) stop("BLS_KEY is not set in the environment.")
  body <- list(seriesid = as.list(series), startyear = as.character(start_year),
               endyear = as.character(end_year), registrationkey = key)
  last_err <- NULL
  for (i in seq_len(max_tries)) {
    resp <- tryCatch(
      httr2::request(BLS_URL) |>
        httr2::req_body_json(body) |>
        httr2::req_timeout(60) |>
        httr2::req_error(is_error = \(r) FALSE) |>
        httr2::req_perform(),
      error = function(e) e
    )
    if (inherits(resp, "error")) {
      last_err <- conditionMessage(resp)
    } else if (httr2::resp_status(resp) == 200L) {
      txt <- httr2::resp_body_string(resp)
      parsed <- jsonlite::fromJSON(txt, simplifyVector = FALSE)
      if (identical(parsed$status, "REQUEST_SUCCEEDED")) {
        return(list(ok = TRUE, raw = txt, parsed = parsed))
      }
      last_err <- paste("BLS status:", parsed$status, paste(unlist(parsed$message), collapse = " | "))
    } else {
      last_err <- paste("HTTP", httr2::resp_status(resp))
    }
    Sys.sleep(2^i)
  }
  stop("BLS API request failed: ", gsub(key, "<redacted>", last_err %||% "unknown", fixed = TRUE))
}

fetch_aux_bls <- function(ref_month, raw_out_path = NULL) {
  end_year <- as.integer(substr(ref_month, 1L, 4L))
  res <- bls_post_aux(IPUMS_BLS_SERIES, start_year = 2017L, end_year = end_year)
  if (!is.null(raw_out_path)) writeLines(res$raw, raw_out_path, useBytes = TRUE)
  rows <- list()
  for (s in res$parsed$Results$series) {
    for (d in s$data) {
      if (!grepl("^M(0[1-9]|1[0-2])$", d$period)) next
      rows[[length(rows) + 1L]] <- data.frame(
        series_id = s$seriesID,
        year = as.integer(d$year),
        month = as.integer(substr(d$period, 2L, 3L)),
        value = suppressWarnings(as.numeric(d$value)),
        stringsAsFactors = FALSE
      )
    }
  }
  df <- dplyr::bind_rows(rows)
  df$date <- as.Date(sprintf("%04d-%02d-01", df$year, df$month))
  df <- df[order(df$series_id, df$date), ]

  # CPI-U NSA table (truncated at ref_month so saved CPI and real-wage base match the run)
  target_d <- as.Date(paste0(ref_month, "-01"))
  cpi_nsa <- df |>
    dplyr::filter(series_id == "CUUR0000SA0", !is.na(value), date <= target_d) |>
    dplyr::select(date, year, month, cpi = value)

  # Official native-born prime-age EPOP (25-34, 35-44, 45-54), keeping Oct 2025 as an NA row
  nat_ids <- c("LNU00073417", "LNU00073418", "LNU00073419",
               "LNU02073417", "LNU02073418", "LNU02073419")
  nat <- df |>
    dplyr::filter(series_id %in% nat_ids, date >= as.Date("2018-01-01"), date <= as.Date(paste0(ref_month, "-01")))
  all_dates <- data.frame(date = seq(as.Date("2018-01-01"), as.Date(paste0(ref_month, "-01")), by = "month"))
  pop_df <- nat |>
    dplyr::filter(series_id %in% c("LNU00073417", "LNU00073418", "LNU00073419")) |>
    dplyr::group_by(date) |>
    dplyr::summarise(ppop_nat = if (dplyr::n() == 3L && all(!is.na(value))) sum(value) else NA_real_, .groups = "drop")
  emp_df <- nat |>
    dplyr::filter(series_id %in% c("LNU02073417", "LNU02073418", "LNU02073419")) |>
    dplyr::group_by(date) |>
    dplyr::summarise(pemp_nat = if (dplyr::n() == 3L && all(!is.na(value))) sum(value) else NA_real_, .groups = "drop")
  epop_official <- all_dates |>
    dplyr::left_join(pop_df, by = "date") |>
    dplyr::left_join(emp_df, by = "date") |>
    dplyr::mutate(prime_epop_nat = pemp_nat / ppop_nat)

  max_cpi <- max(cpi_nsa$date)
  max_nat <- max(epop_official$date[!is.na(epop_official$prime_epop_nat)])
  target_d <- as.Date(paste0(ref_month, "-01"))
  if (max_cpi < target_d) stop("BLS CPI-U NSA (CUUR0000SA0) only reaches ", format(max_cpi, "%Y-%m"), " < ", ref_month)
  if (max_nat < target_d) stop("BLS native-born prime-age EPOP only reaches ", format(max_nat, "%Y-%m"), " < ", ref_month)

  list(cpi_nsa = cpi_nsa, native_prime_epop_official = epop_official)
}
