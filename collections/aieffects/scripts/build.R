#!/usr/bin/env Rscript
# OFFLINE. Builds the AI-effects question charts from immutable jobs, IPUMS, and frozen 1994-2019 BLS vintages.
# Usage: Rscript collections/aieffects/scripts/build.R [--ipums-run-id RUN_ID] [--jobs-run-id RUN_ID] [--rehearsal]

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(data.table)
  library(zoo)
  library(jsonlite)
  library(yaml)
})

find_root <- function() {
  a <- commandArgs(FALSE)
  f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- if (length(f)) normalizePath(dirname(f)) else getwd()
  while (!file.exists(file.path(d, "collections/_shared/R/utils.R"))) {
    p <- dirname(d)
    if (p == d) stop("Project root not found")
    d <- p
  }
  d
}

parse_args <- function(args) {
  out <- list(ipums_run_id = NULL, jobs_run_id = NULL, rehearsal = FALSE)
  i <- 1L
  while (i <= length(args)) {
    if (args[i] == "--ipums-run-id" && i < length(args)) {
      out$ipums_run_id <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--jobs-run-id" && i < length(args)) {
      out$jobs_run_id <- args[i + 1L]; i <- i + 2L
    } else if (args[i] == "--rehearsal") {
      out$rehearsal <- TRUE; i <- i + 1L
    } else {
      stop("Unknown argument: ", args[i])
    }
  }
  out
}

root <- find_root()
source(file.path(root, "collections/_shared/R/utils.R"))
source(file.path(root, "collections/_shared/R/registry.R"))
coll <- file.path(root, "collections/aieffects")
opts <- parse_args(commandArgs(trailingOnly = TRUE))

read_run_file <- function(name, rd, filename) {
  mp <- file.path(rd, "manifest.json")
  if (!file.exists(mp)) stop("Missing manifest in ", rd)
  m <- jsonlite::read_json(mp)
  if (!identical(m$status, "complete")) stop("Run is not complete: ", rd)
  fpath <- file.path(rd, filename)
  if (!file.exists(fpath)) stop("Missing ", filename, " in ", rd)
  sums <- readLines(file.path(rd, "SHA256SUMS"))
  hashes <- setNames(sub(" .*", "", sums), sub("^[^ ]+ ", "", sums))
  actual <- sha256_file(fpath)
  if (!identical(actual, unname(hashes[filename]))) stop("Checksum mismatch for ", fpath)
  ts <- m$retrieved_utc %||% m$imported_utc %||% m$finished_at %||% m$imported_at
  list(path = fpath, rehearsal = isTRUE(m$rehearsal),
       meta = list(run_id = basename(rd), reference_month = m$reference_month,
                   retrieved_utc = ts, file = filename, sha256 = actual))
}

resolve_run <- function(name, filename, explicit_id = NULL) {
  if (!is.null(explicit_id) && nzchar(explicit_id)) {
    rd <- file.path(root, "collections", name, "data/runs", explicit_id)
    if (!dir.exists(rd)) stop("Explicit run not found: ", rd)
    return(read_run_file(name, rd, filename))
  }
  # Prefer work/latest.txt when present so unbuilt trial runs never leak in.
  latest_txt <- file.path(root, "collections", name, "work/latest.txt")
  if (file.exists(latest_txt)) {
    txt <- paste(readLines(latest_txt, warn = FALSE), collapse = "\n")
    m <- regmatches(txt, regexpr("run=run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}", txt))
    if (length(m) == 1L && nzchar(m)) {
      rd <- file.path(root, "collections", name, "data/runs", sub("^run=", "", m))
      if (dir.exists(rd) && file.exists(file.path(rd, filename))) {
        res <- read_run_file(name, rd, filename)
        if (!res$rehearsal) return(res)
      }
    }
  }
  runs <- list.dirs(file.path(root, "collections", name, "data/runs"), recursive = FALSE, full.names = TRUE)
  cands <- list()
  for (rd in runs) {
    if (startsWith(basename(rd), ".")) next
    mp <- file.path(rd, "manifest.json")
    if (!file.exists(mp)) next
    m <- jsonlite::read_json(mp)
    if (!identical(m$status, "complete") || isTRUE(m$rehearsal) || isTRUE(m$draft)) next
    if (!file.exists(file.path(rd, filename))) next
    ts <- m$retrieved_utc %||% m$imported_utc %||% m$finished_at %||% m$imported_at %||% ""
    cands[[length(cands) + 1L]] <- list(ref = m$reference_month, ts = ts, dir = rd, run_id = basename(rd))
  }
  stopifnot(length(cands) > 0L)
  ord <- order(vapply(cands, `[[`, "", "ref"), vapply(cands, `[[`, "", "ts"), vapply(cands, `[[`, "", "run_id"), decreasing = TRUE)
  read_run_file(name, cands[[ord[1L]]]$dir, filename)
}

# ---- Verify inputs -------------------------------------------------------------------
bls_hist_path <- file.path(coll, "support/bls_unrate_1994_2019.csv")
bls_hist_meta <- jsonlite::read_json(file.path(coll, "support/bls_unrate_1994_2019.json"))
if (!identical(sha256_file(bls_hist_path), bls_hist_meta$sha256)) stop("Checksum mismatch for bls_unrate_1994_2019.csv")

jobs_src <- resolve_run("jobs", "series_long.csv", opts$jobs_run_id)
ipums_age_src <- resolve_run("ipums", "age_unemployment.csv", opts$ipums_run_id)
is_rehearsal <- isTRUE(opts$rehearsal) || isTRUE(jobs_src$rehearsal) || isTRUE(ipums_age_src$rehearsal)

reg <- load_registry(root, "aieffects")
stamp <- format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC")
run_id <- new_id("run")
build_id <- new_id("build")
run_dir <- file.path(coll, "data/runs", run_id)
run_stage <- file.path(coll, "data/runs", paste0(".", run_id))
bdir <- file.path(coll, "work/builds", build_id)
bstage <- file.path(coll, "work/builds", paste0(".", build_id))

# Build inside hidden staging dirs; only install via atomic rename after manifest + SHA256SUMS succeed.
dir.create(run_stage, recursive = TRUE, showWarnings = FALSE)
create_immutable_dir(bstage)
cleanup_stages <- function() {
  if (dir.exists(bstage)) { Sys.chmod(bstage, "0755"); unlink(bstage, recursive = TRUE) }
  if (dir.exists(run_stage)) { Sys.chmod(run_stage, "0755"); unlink(run_stage, recursive = TRUE) }
}

results <- list()
emit_chart <- function(id, spec, csv_df, summary_list) {
  cdir <- file.path(bstage, "charts", id)
  dir.create(cdir, recursive = TRUE)
  write_json_pretty(spec, file.path(cdir, "spec.json"))
  write.csv(csv_df, file.path(cdir, "data.csv"), row.names = FALSE)
  write_json_pretty(list(id = id, run_id = run_id, summary = summary_list), file.path(cdir, "metadata.json"))
  results[[id]] <<- list(status = "built", summary = summary_list)
}

tryCatch({
# ---- 0. Prime-age employment & participation with major AI model releases ------------
rel_cfg <- yaml::read_yaml(file.path(coll, "model_releases.yml"))
lab_colors <- c(OpenAI = "#d55e00", Anthropic = "#2f7eb2")
build_vlines <- function(lab_name) {
  lapply(Filter(function(r) isTRUE(r$show_on_chart) && identical(r$lab, lab_name), rel_cfg$releases), function(r) {
    v <- list(date = r$date, label = r$label, color = unname(lab_colors[lab_name] %||% "#8b95a0"))
    if (!is.null(r$dy)) v$dy <- as.integer(r$dy)
    if (!is.null(r$align)) v$align <- r$align
    v
  })
}
vlines_openai <- build_vlines("OpenAI")
vlines_anthropic <- build_vlines("Anthropic")

prime_raw <- read.csv(jobs_src$path, stringsAsFactors = FALSE) |>
  dplyr::filter(series_id %in% c("LNS12300060", "LNS11300060")) |>
  dplyr::transmute(series_id, date = as.Date(date), value = as.numeric(value)) |>
  dplyr::filter(date >= as.Date("2021-01-01"), !is.na(value)) |>
  tidyr::pivot_wider(names_from = series_id, values_from = value) |>
  dplyr::rename(epop = LNS12300060, lfpr = LNS11300060) |>
  dplyr::arrange(date)
stopifnot(nrow(prime_raw) > 0L)

prime_rows <- lapply(seq_len(nrow(prime_raw)), function(i) {
  list(date = format(prime_raw$date[i]),
       epop = round(prime_raw$epop[i], 2),
       lfpr = round(prime_raw$lfpr[i], 2))
})

epop_s <- list(list(key = "epop", label = "Prime-age employment rate (ages 25–54)", color = "#0f5c66"))
lfpr_s <- list(list(key = "lfpr", label = "Prime-age participation rate (ages 25–54)", color = "#0f5c66"))
ai_windows <- list(
  list(id = "2022", label = "Since Jan 2022", start = "2022-01-01"),
  list(id = "2021", label = "Since Jan 2021", start = "2021-01-01")
)
epop_hi <- ceiling((max(prime_raw$epop, na.rm = TRUE) + 0.8) * 2) / 2
epop_lo <- floor((min(prime_raw$epop, na.rm = TRUE) - 0.3) * 2) / 2
lfpr_hi <- ceiling((max(prime_raw$lfpr, na.rm = TRUE) + 0.6) * 2) / 2
lfpr_lo <- floor((min(prime_raw$lfpr, na.rm = TRUE) - 0.3) * 2) / 2

spec_releases <- list(
  schema = 1L, id = "aieffects-model-releases", type = "line",
  title = reg[["aieffects-model-releases"]]$title_neutral,
  subtitle = "Prime-age (25–54) employment-to-population ratio (%), with GPT models launches.",
  caption = "BLS, CPS, seasonally adjusted. Vertical lines mark major OpenAI (GPT) or Anthropic (Claude) launches. Mike Konczal.",
  series = epop_s,
  y = list(suffix = "%", decimals = 1L, domain = c(epop_lo, epop_hi)),
  vlines = vlines_openai,
  vline_sets = list(
    list(label = "GPT models", vlines = vlines_openai),
    list(label = "Claude models", vlines = vlines_anthropic)
  ),
  show_latest = TRUE,
  windows = ai_windows, default_window = "2021",
  views = list(
    list(label = "Employment rate",
         subtitle = "Prime-age (25–54) employment-to-population ratio (%), with {launches} launches.",
         series = epop_s, y = list(suffix = "%", decimals = 1L, domain = c(epop_lo, epop_hi)),
         windows = ai_windows, default_window = "2021"),
    list(label = "Participation rate",
         subtitle = "Prime-age (25–54) labor force participation rate (%), with {launches} launches.",
         series = lfpr_s, y = list(suffix = "%", decimals = 1L, domain = c(lfpr_lo, lfpr_hi)),
         windows = ai_windows, default_window = "2021")
  ),
  data = prime_rows
)
emit_chart("aieffects-model-releases", spec_releases, prime_raw, list(
  latest_observation = format(max(prime_raw$date), "%Y-%m"),
  latest_epop_pct = round(tail(prime_raw$epop, 1), 1),
  latest_lfpr_pct = round(tail(prime_raw$lfpr, 1), 1),
  n_openai_releases = length(vlines_openai),
  n_anthropic_releases = length(vlines_anthropic)
))

# ---- 1. Figure 2: Actual minus predicted unemployment by demographic/education group -
fig2_map <- c(
  LNS14000001 = "Men",
  LNS14000002 = "Women",
  LNS14000003 = "White",
  LNS14000006 = "Black",
  LNS14000009 = "Hispanic",
  LNS14000012 = "Age 16–19",
  LNS14000036 = "Age 20–24",
  LNS14000089 = "Age 25–34",
  LNS14000091 = "Age 35–44",
  LNS14000093 = "Age 45–54",
  LNS14024230 = "Age 55+",
  LNS14027659 = "< High school (25+)",
  LNS14027660 = "HS only (25+)",
  LNS14027689 = "Some college (25+)",
  LNS14027662 = "BA+ (25+)"
)
fig2_ids <- c("LNS14000000", names(fig2_map))

bls_hist <- read.csv(bls_hist_path, stringsAsFactors = FALSE) |>
  dplyr::mutate(date = as.Date(date), value = as.numeric(value))
jobs_long <- read.csv(jobs_src$path, stringsAsFactors = FALSE) |>
  dplyr::filter(series_id %in% fig2_ids) |>
  dplyr::transmute(series_id, date = as.Date(date), value = as.numeric(value)) |>
  dplyr::filter(!is.na(value))

bls_all <- dplyr::bind_rows(bls_hist, jobs_long) |>
  dplyr::distinct(series_id, date, .keep_all = TRUE) |>
  dplyr::arrange(series_id, date)

tot <- bls_all |>
  dplyr::filter(series_id == "LNS14000000") |>
  dplyr::select(date, total_u = value)

panel2 <- bls_all |>
  dplyr::filter(series_id != "LNS14000000") |>
  dplyr::inner_join(tot, by = "date") |>
  dplyr::filter(value > 0, total_u > 0)

# Fit log-log model per group on 1994-2019 with Duan smearing factor so predictions target E[u|u_total].
fit2 <- lapply(names(fig2_map), function(sid) {
  d <- panel2 |> dplyr::filter(series_id == sid) |> dplyr::arrange(date)
  tr <- d |> dplyr::filter(dplyr::between(as.integer(format(date, "%Y")), 1994L, 2019L))
  stopifnot(nrow(tr) >= 120L)
  mod <- lm(log(value) ~ log(total_u), data = tr)
  smear <- mean(exp(residuals(mod)))
  d$pred <- exp(predict(mod, newdata = d)) * smear
  d$diff <- d$value - d$pred
  d$label <- unname(fig2_map[sid])
  d
}) |> dplyr::bind_rows()

latest_bls <- max(fit2$date)
make_fig2_view <- function(k_months) {
  obs_dates <- tail(sort(unique(fit2$date)), k_months)
  sub <- fit2 |>
    dplyr::filter(date %in% obs_dates) |>
    dplyr::group_by(series_id, label) |>
    dplyr::summarise(actual = mean(value), predicted = mean(pred), value = mean(diff), n = dplyr::n(), .groups = "drop") |>
    dplyr::arrange(dplyr::desc(value)) |>
    dplyr::mutate(order = dplyr::row_number())
  span_txt <- sprintf("%s–%s", format(min(obs_dates), "%b %Y"), format(max(obs_dates), "%b %Y"))
  rows <- lapply(seq_len(nrow(sub)), function(i) {
    list(group = "all", name = sub$label[i], value = round(sub$value[i], 3), order = sub$order[i],
         tip = sprintf("%s (%s)\nActual: %.2f%% | Predicted: %.2f%%\nGap: %+.2f pp",
                       sub$label[i], span_txt, sub$actual[i], sub$predicted[i], sub$value[i]))
  })
  list(
    view = list(
      label = sprintf("Last %d months", k_months),
      subtitle = sprintf("Actual minus predicted unemployment, %d-month average (%s), percentage points.", k_months, span_txt),
      groups = list(list(id = "all", label = "")),
      data = rows
    ),
    df = dplyr::mutate(sub, window = sprintf("%dm", k_months))
  )
}

v2_6 <- make_fig2_view(6L)
v2_3 <- make_fig2_view(3L)
v2_12 <- make_fig2_view(12L)
fig2_csv <- dplyr::bind_rows(v2_6$df, v2_3$df, v2_12$df)

spec_fig2 <- list(
  schema = 1L, id = "aieffects-unrate-misses", type = "category_bar",
  title = reg[["aieffects-unrate-misses"]]$title_neutral,
  subtitle = v2_6$view$subtitle,
  caption = "BLS, CPS, seasonally adjusted. Log-log model trained 1994–2019. Mike Konczal.",
  panel_columns = 1L, margin_left = 165L, row_height = 26L, bar_padding = 0.22,
  color = "#0f5c66",
  y = list(suffix = " pp", decimals = 2L, signed = TRUE),
  groups = list(list(id = "all", label = "")),
  views = list(v2_6$view, v2_3$view, v2_12$view),
  data = v2_6$view$data
)

top6 <- v2_6$df[1, ]; bot6 <- v2_6$df[nrow(v2_6$df), ]
emit_chart("aieffects-unrate-misses", spec_fig2, fig2_csv, list(
  latest_observation = format(latest_bls, "%Y-%m"),
  top_6m_group = top6$label, top_6m_pp = round(top6$value, 2),
  bottom_6m_group = bot6$label, bottom_6m_pp = round(bot6$value, 2),
  ba_plus_6m_pp = round(v2_6$df$value[v2_6$df$series_id == "LNS14027662"], 2),
  age_20_24_6m_pp = round(v2_6$df$value[v2_6$df$series_id == "LNS14000036"], 2)
))

# ---- 2. Figure 5: Actual minus projected unemployment by age (IPUMS) -----------------
# November 2025 is retained uniformly across all IPUMS and AI-effects charts (October 2025 missing).
# 3-month and 6-month views use monthly log-log models with calendar-month fixed effects (1992-2019).
# 12-month view uses the unadjusted trailing 12-calendar-month average over observed months.
dt <- data.table::fread(ipums_age_src$path)
stopifnot(nrow(dt) > 0L)
dt[, date := as.Date(date)]
dt[, g := data.table::fcase(educ >= 110L, "college", educ >= 72L, "hs_plus", default = "no_hs")]

# Calendar-month trailing 12-month average (over observed months, so Oct 2025 gap averages 11 months).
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

overall_m <- dt[, .(u_all = sum(unemp) / sum(lf)), by = date][order(date)]
overall_m[, u_all_ma12 := cal_ma12(date, u_all)]

age_specs <- dplyr::bind_rows(
  tibble::tibble(g = "college", age = 22:64),
  tibble::tibble(g = "hs_plus", age = 19:64)
)

fig5_list <- lapply(seq_len(nrow(age_specs)), function(i) {
  grp <- age_specs$g[i]
  ca <- age_specs$age[i]
  b <- dt[g == grp & age >= ca - 1L & age <= ca + 1L, .(u_band = sum(unemp) / sum(lf)), by = date][order(date)]
  b[, u_band_ma12 := cal_ma12(date, u_band)]
  m <- merge(b, overall_m, by = "date")
  m[, yr := as.integer(format(date, "%Y"))]
  m[, mo := factor(format(date, "%m"))]

  # Monthly + calendar-month FE model (1992-2019) for 3m and 6m windows
  mm <- m[yr >= 1992L & u_band > 0 & u_all > 0]
  fm <- lm(log(u_band) ~ log(u_all) + mo, data = mm[yr <= 2019L])
  smear_m <- mean(exp(residuals(fm)))
  mm[, resid_m := 100 * (u_band - exp(predict(fm, newdata = mm)) * smear_m)]

  # Unadjusted trailing 12-calendar-month average model (1992-2019) for the 12-month endpoint
  m12 <- m[yr >= 1992L & !is.na(u_band_ma12) & !is.na(u_all_ma12)]
  f12 <- lm(log(u_band_ma12) ~ log(u_all_ma12), data = m12[yr <= 2019L])
  smear_12 <- mean(exp(residuals(f12)))
  m12[, resid_12 := 100 * (u_band_ma12 - exp(predict(f12, newdata = m12)) * smear_12)]

  tibble::tibble(
    edu_group = grp, age = ca,
    r3 = mean(tail(mm$resid_m, 3L)),
    r6 = mean(tail(mm$resid_m, 6L)),
    r12 = tail(m12$resid_12, 1L)
  )
}) |> dplyr::bind_rows()

latest_ipums <- max(overall_m$date)
obs_3 <- tail(overall_m$date, 3L)
obs_6 <- tail(overall_m$date, 6L)
start_12 <- seq(latest_ipums, by = "-11 months", length.out = 2L)[2L]

fig5_wide <- fig5_list |>
  tidyr::pivot_wider(names_from = edu_group, values_from = c(r3, r6, r12)) |>
  dplyr::arrange(age)

make_fig5_rows <- function(col_c, col_h) {
  lapply(seq_len(nrow(fig5_wide)), function(i) {
    r <- list(age = fig5_wide$age[i])
    if (!is.na(fig5_wide[[col_c]][i])) r$college <- round(fig5_wide[[col_c]][i], 3)
    if (!is.na(fig5_wide[[col_h]][i])) r$hs_plus <- round(fig5_wide[[col_h]][i], 3)
    r
  })
}

fig5_series <- list(
  list(key = "college", label = "College+", color = "#0f5c66"),
  list(key = "hs_plus", label = "HS+ (no BA)", color = "#d55e00")
)

v5_6 <- list(
  label = "Last 6 months",
  subtitle = sprintf("Gap from rate implied by overall unemployment, %s–%s average (seasonal controls), percentage points.",
                     format(min(obs_6), "%b %Y"), format(max(obs_6), "%b %Y")),
  series = fig5_series,
  data = make_fig5_rows("r6_college", "r6_hs_plus")
)
v5_3 <- list(
  label = "Last 3 months",
  subtitle = sprintf("Gap from rate implied by overall unemployment, %s–%s average (seasonal controls), percentage points.",
                     format(min(obs_3), "%b %Y"), format(max(obs_3), "%b %Y")),
  series = fig5_series,
  data = make_fig5_rows("r3_college", "r3_hs_plus")
)
v5_12 <- list(
  label = "Last 12 months (unadjusted)",
  subtitle = sprintf("Gap from rate implied by overall unemployment, %s–%s average (not seasonally adjusted), percentage points.",
                     format(start_12, "%b %Y"), format(latest_ipums, "%b %Y")),
  series = fig5_series,
  data = make_fig5_rows("r12_college", "r12_hs_plus")
)

spec_fig5 <- list(
  schema = 1L, id = "aieffects-age-misses", type = "numeric_line",
  title = reg[["aieffects-age-misses"]]$title_neutral,
  subtitle = v5_6$subtitle,
  caption = "CPS microdata via IPUMS (includes students). Log-log model trained 1992–2019; Oct 2025 missing. Mike Konczal.",
  x_key = "age", x_label = "Center age (3-year band)", x_domain = c(19L, 64L), x_band_half = 1L,
  series = fig5_series,
  y = list(suffix = " pp", decimals = 1L, signed = TRUE),
  ref_lines = list(list(value = 0, color = "#444444", solid = TRUE)),
  views = list(v5_6, v5_3, v5_12),
  data = v5_6$data
)

a22 <- fig5_wide[fig5_wide$age == 22L, ]
emit_chart("aieffects-age-misses", spec_fig5, fig5_wide, list(
  latest_observation = format(latest_ipums, "%Y-%m"),
  age22_college_6m_pp = round(a22$r6_college, 2),
  age22_hs_6m_pp = round(a22$r6_hs_plus, 2),
  age22_college_3m_pp = round(a22$r3_college, 2),
  age22_hs_3m_pp = round(a22$r3_hs_plus, 2),
  age22_college_12m_pp = round(a22$r12_college, 2),
  age22_hs_12m_pp = round(a22$r12_hs_plus, 2)
))

# ---- 3. Recent college graduates (22-27): actual vs predicted unemployment (IPUMS) ---
# Trailing 12-calendar-month average unemployment rate for college graduates ages 22-27 (includes students)
# compared with log-log OLS prediction from overall 16+ unemployment, trained 1992-2019 with Duan smearing.
grad22_27 <- dt[g == "college" & age >= 22L & age <= 27L, .(u_grad = sum(unemp) / sum(lf)), by = date][order(date)]
grad22_27[, u_grad_ma12 := cal_ma12(date, u_grad)]
pred_df <- merge(grad22_27, overall_m, by = "date")
pred_df[, yr := as.integer(format(date, "%Y"))]
pred_df <- pred_df[yr >= 1992L & !is.na(u_grad_ma12) & !is.na(u_all_ma12)]
f_pred <- lm(log(u_grad_ma12) ~ log(u_all_ma12), data = pred_df[yr <= 2019L])
smear_p <- mean(exp(residuals(f_pred)))
pred_df[, `:=`(
  actual = 100 * u_grad_ma12,
  predicted = 100 * exp(predict(f_pred, newdata = pred_df)) * smear_p
)]
pred_plot <- pred_df[date >= as.Date("2010-01-01"), .(date, actual, predicted)]

pred_rows <- lapply(seq_len(nrow(pred_plot)), function(i) {
  list(date = format(pred_plot$date[i]),
       actual = round(pred_plot$actual[i], 3),
       predicted = round(pred_plot$predicted[i], 3))
})
spec_pred <- list(
  schema = 1L, id = "aieffects-young-college-predicted", type = "line",
  title = reg[["aieffects-young-college-predicted"]]$title_neutral,
  subtitle = "Trailing 12-month unemployment rate, percent.",
  caption = "CPS microdata via IPUMS (ages 22–27, BA+, includes students). Log-log model trained 1992–2019; Oct 2025 missing. Mike Konczal.",
  series = list(
    list(key = "actual", label = "Actual", color = "#0f5c66"),
    list(key = "predicted", label = "Predicted from overall rate", color = "#d55e00", dash = "5 4")
  ),
  y = list(suffix = "%", decimals = 1L),
  show_latest = TRUE,
  windows = list(
    list(id = "2018", label = "Since 2018", start = "2018-01-01"),
    list(id = "max", label = "Max (2010)", start = NULL)
  ),
  default_window = "max",
  data = pred_rows
)
last_p <- pred_plot[.N]
emit_chart("aieffects-young-college-predicted", spec_pred, as.data.frame(pred_plot), list(
  latest_observation = format(last_p$date, "%Y-%m"),
  actual_pct = round(last_p$actual, 1),
  predicted_pct = round(last_p$predicted, 1),
  gap_pp = round(last_p$actual - last_p$predicted, 1)
))

# ---- Finalize run + immutable build atomically ---------------------------------------
stopifnot(setequal(names(results), names(reg)))
ref_month <- max(jobs_src$meta$reference_month, ipums_age_src$meta$reference_month)
ts_vals <- c(jobs_src$meta$retrieved_utc, ipums_age_src$meta$retrieved_utc, bls_hist_meta$retrieved_utc)
ts_vals <- ts_vals[nzchar(ts_vals) & !is.na(ts_vals)]
meta <- list(
  run_id = run_id,
  reference_month = ref_month,
  rehearsal = is_rehearsal,
  retrieved_utc = if (length(ts_vals)) max(ts_vals) else stamp,
  inputs = list(
    jobs = jobs_src$meta,
    ipums_age = ipums_age_src$meta,
    bls_history_1994_2019 = list(file = "support/bls_unrate_1994_2019.csv", sha256 = bls_hist_meta$sha256)
  )
)
write_json_pretty(c(meta, list(status = "complete")), file.path(run_stage, "manifest.json"))
write_json_pretty(c(meta, list(build_id = build_id, run_status = "complete", built_at = stamp, results = results)),
                  file.path(bstage, "manifest.json"))
files <- sort(list.files(bstage, recursive = TRUE))
hashes <- vapply(files, function(p) sha256_file(file.path(bstage, p)), "")
writeLines(paste(hashes, files), file.path(bstage, "SHA256SUMS"))
if (!file.rename(run_stage, run_dir)) stop("Failed to install run: ", run_dir)
if (!file.rename(bstage, bdir)) stop("Failed to install build: ", bdir)
lock_dir(bdir)

cat(sprintf("Build: %s (ref %s%s)\n", build_id, ref_month, if (is_rehearsal) " [REHEARSAL]" else ""))
cat(sprintf("  Figure 2 (BLS through %s, 6m): top=%s (%+.2f pp), BA+=%+.2f pp, Age 20-24=%+.2f pp\n",
            format(latest_bls, "%Y-%m"), top6$label, top6$value,
            v2_6$df$value[v2_6$df$series_id == "LNS14027662"],
            v2_6$df$value[v2_6$df$series_id == "LNS14000036"]))
cat(sprintf("  Figure 5 (IPUMS through %s, age 22): College+ 6m=%+.2f / 3m=%+.2f / 12m(unadj)=%+.2f pp | HS+ 6m=%+.2f / 3m=%+.2f / 12m(unadj)=%+.2f pp\n",
            format(latest_ipums, "%Y-%m"),
            a22$r6_college, a22$r3_college, a22$r12_college,
            a22$r6_hs_plus, a22$r3_hs_plus, a22$r12_hs_plus))
}, error = function(e) {
  cleanup_stages()
  stop(conditionMessage(e), call. = FALSE)
})
