# Private release review: reference-month results, reconciliation with BLS Tables 6 and 7, and input/figure availability.
# Everything is computed from a saved run (weighted table + raw files). No network.

BLS_TABLE_URLS <- c(t06 = "https://www.bls.gov/news.release/cpi.t06.htm", t07 = "https://www.bls.gov/news.release/cpi.t07.htm")

# ---- release tables (fetched ONLY by refresh.R; parsed offline here) --------------------------------------------------------------------
fetch_release_tables <- function(raw_dir, email) {
  out <- list()
  for (k in names(BLS_TABLE_URLS)) {
    f <- file.path(raw_dir, paste0("cpi.", k, ".htm"))
    r <- tryCatch(httr::GET(BLS_TABLE_URLS[[k]], httr::user_agent(paste0("R CPI research (", email, ")")), httr::write_disk(f, overwrite = TRUE)), error = function(e) e)
    ok <- !inherits(r, "error") && httr::status_code(r) == 200
    if (!ok && file.exists(f)) unlink(f)
    out[[k]] <- list(file = if (ok) basename(f) else NULL, url = BLS_TABLE_URLS[[k]], ok = ok, retrieved_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"))
  }
  out
}
normalize_item_name <- function(x) stringr::str_squish(stringr::str_replace_all(x, ",\\s+and\\b", " and"))
parse_bls_table <- function(path) {   # port of scripts/01c_replicate_bls_tables.R::fetch_bls_table, reading a saved file
  html <- rvest::read_html(path)
  caption <- html |> rvest::html_element("table caption") |> rvest::html_text2()
  ref <- stringr::str_match(caption, "([A-Z][a-z]+ \\d{4})")[, 2]
  rows <- html |> rvest::html_element("table") |> rvest::html_elements("tr") |>
    lapply(\(x) rvest::html_elements(x, "th, td") |> rvest::html_text2() |> stringr::str_squish())
  rows <- Filter(\(x) length(x) == 7, rows)
  d <- tibble::tibble(raw_name = vapply(rows, `[`, "", 1), ri = vapply(rows, `[`, "", 2), pct = vapply(rows, `[`, "", 3), eff = vapply(rows, `[`, "", 4), se = vapply(rows, `[`, "", 5))
  d$nsa_only <- stringr::str_detect(d$raw_name, "\\(4\\)"); d$item_name <- normalize_item_name(stringr::str_remove_all(d$raw_name, "\\(\\d+\\)"))
  for (k in c("ri", "pct", "eff", "se")) d[[k]] <- suppressWarnings(as.numeric(d[[k]]))
  d$ref_month <- ref; d$raw_name <- NULL; d
}

tally <- function(label, mine, theirs, tol = 1e-9) {
  ok <- !is.na(mine) & !is.na(theirs)
  tibble::tibble(check = label, n = sum(ok), exact = sum(abs(mine[ok] - theirs[ok]) < tol), max_dev = if (any(ok)) max(abs(mine[ok] - theirs[ok])) else NA_real_)
}

# Port of replicate_bls_tables(), calendar-matched percent changes, offline. `se_table` = M1/MC rows of cu.aspect (via replay) or NULL.
reconcile_tables <- function(cpi, raw_dir, ref, se_table = NULL) {
  f6 <- file.path(raw_dir, "cpi.t06.htm"); f7 <- file.path(raw_dir, "cpi.t07.htm")
  if (!file.exists(f6) || !file.exists(f7)) return(list(status = "unavailable", reason = "BLS Tables 6 and 7 were not saved with this run."))
  t6 <- parse_bls_table(f6); t7 <- parse_bls_table(f7)
  scraped <- as.Date(paste("01", t6$ref_month[1]), format = "%d %B %Y")
  if (!identical(scraped, ref)) return(list(status = "unavailable", reason = sprintf("The saved Table 6 is for %s, not the reference month %s.", format(scraped, "%B %Y"), format(ref, "%B %Y"))))
  us <- cpi[cpi$area_code == "0000" & cpi$periodicity_code == "R" & cpi$period != "M13" & !is.na(cpi$date), ]
  lut <- unique(us[, c("item_code", "item_name")]); lut$item_name <- normalize_item_name(lut$item_name); lut <- lut[!duplicated(lut$item_name), ]
  shifted <- function(k, nm) { s <- us[!is.na(us$value), c("seasonal", "item_code", "date", "value")]; s$date <- seq_months(s$date, k); names(s)[4] <- nm; s }
  base <- us[!is.na(us$value), c("seasonal", "item_code", "date", "value")]
  pc <- base |> dplyr::left_join(shifted(1, "v_l1"), by = c("seasonal", "item_code", "date")) |> dplyr::left_join(shifted(12, "v_l12"), by = c("seasonal", "item_code", "date")) |>
    dplyr::filter(date == ref) |> dplyr::mutate(pct1 = (value / v_l1 - 1) * 100, pct12 = (value / v_l12 - 1) * 100)
  pc_sa <- pc[pc$seasonal == "S", c("item_code", "pct1")]; names(pc_sa)[2] <- "pct1_sa"
  pc_nsa <- pc[pc$seasonal == "U", c("item_code", "pct1", "pct12")]; names(pc_nsa)[2:3] <- c("pct1_nsa", "pct12_nsa")
  ours <- unique(us[us$date == ref & !is.na(us$weight), c("item_code", "weight", "weight_12mo")])
  ours <- ours[!duplicated(ours$item_code), ]
  e_sa <- us[us$date == ref & us$seasonal == "S", c("item_code", "effect_1m")]; e_nsa <- us[us$date == ref & us$seasonal == "U", c("item_code", "effect_12m")]
  j6 <- t6 |> dplyr::inner_join(lut, by = "item_name") |> dplyr::left_join(ours, by = "item_code") |> dplyr::left_join(e_sa, by = "item_code") |>
    dplyr::left_join(pc_sa, by = "item_code") |> dplyr::left_join(pc_nsa, by = "item_code")
  j7 <- t7 |> dplyr::inner_join(lut, by = "item_name") |> dplyr::left_join(ours, by = "item_code") |> dplyr::left_join(e_nsa, by = "item_code") |> dplyr::left_join(pc_nsa, by = "item_code")
  if (!is.null(se_table)) { se <- tidyr::pivot_wider(se_table[se_table$area_code == "0000" & se_table$date == ref, c("item_code", "aspect_type", "value_num")], names_from = aspect_type, values_from = value_num)
    j6 <- dplyr::left_join(j6, se, by = "item_code"); j7 <- dplyr::left_join(j7, se, by = "item_code") }
  else { j6$M1 <- NA_real_; j7$MC <- NA_real_ }
  j6$my_pct <- ifelse(j6$nsa_only | is.na(j6$pct1_sa), j6$pct1_nsa, j6$pct1_sa)
  res <- dplyr::bind_rows(tally("T6 relative importance", j6$weight, j6$ri), tally("T7 relative importance", j7$weight, j7$ri),
    tally("T6 1-month percent change", round(j6$my_pct, 1), j6$pct), tally("T7 12-month percent change", round(j7$pct12_nsa, 1), j7$pct),
    tally("T6 effect on all items", j6$effect_1m, j6$eff), tally("T7 effect on all items", j7$effect_12m, j7$eff),
    tally("T6 median standard error", j6$M1, j6$se), tally("T7 median standard error", j7$MC, j7$se))
  res$pass <- res$n > 0 & res$exact == res$n
  mism <- dplyr::bind_rows(
    j6[!is.na(j6$weight) & abs(j6$weight - j6$ri) > 1e-9 & !is.na(j6$ri), ] |> dplyr::transmute(table = "T6", check = "relative importance", item_name, published = ri, ours = weight),
    j6[!is.na(j6$my_pct) & !is.na(j6$pct) & abs(round(j6$my_pct, 1) - j6$pct) > 1e-9, ] |> dplyr::transmute(table = "T6", check = "1-month pct", item_name, published = pct, ours = round(my_pct, 1)),
    j7[!is.na(j7$pct12_nsa) & !is.na(j7$pct) & abs(round(j7$pct12_nsa, 1) - j7$pct) > 1e-9, ] |> dplyr::transmute(table = "T7", check = "12-month pct", item_name, published = pct, ours = round(pct12_nsa, 1)),
    j6[!is.na(j6$effect_1m) & !is.na(j6$eff) & abs(j6$effect_1m - j6$eff) > 1e-9, ] |> dplyr::transmute(table = "T6", check = "effect", item_name, published = eff, ours = effect_1m),
    j7[!is.na(j7$effect_12m) & !is.na(j7$eff) & abs(j7$effect_12m - j7$eff) > 1e-9, ] |> dplyr::transmute(table = "T7", check = "effect", item_name, published = eff, ours = effect_12m))
  list(status = if (all(res$pass)) "pass" else "discrepancies", summary = res, mismatches = mism, table6 = j6, table7 = j7,
       unmatched_t6 = setdiff(t6$item_name, lut$item_name), unmatched_t7 = setdiff(t7$item_name, lut$item_name),
       coverage = list(t6_rows = nrow(t6), t6_matched = nrow(j6), t7_rows = nrow(t7), t7_matched = nrow(j7)))
}

# ---- reference-month results -----------------------------------------------------------------------------------------------------
# Rows: headline and core. 1-month SA %, 3/6-month annualized SA %, 12-month NSA % (calendar-matched; NA => "unavailable" with the reason),
# published effects in pp. Previous month alongside, and changes from the previous release.
headline_table <- function(cpi, ref, gaps_index = character()) {
  sa <- us_series(cpi, "S"); nsa <- us_series(cpi, "U"); sa <- sa[!is.na(sa$date), ]; nsa <- nsa[!is.na(nsa$date), ]
  prev <- seq_months(ref, -1)
  one <- function(code, label) {
    s <- sa[sa$item_code == code, ]; u <- nsa[nsa$item_code == code, ]
    v <- function(d, m) { x <- d$value[d$date == m]; if (length(x) == 1 && !is.na(x)) x else NA_real_ }
    r <- function(m, k) { a <- v(s, m); b <- v(s, seq_months(m, -k)); if (is.na(a) || is.na(b)) NA_real_ else 100 * (a / b - 1) }
    ann <- function(m, k, p) { x <- r(m, k); if (is.na(x)) NA_real_ else 100 * ((1 + x / 100)^p - 1) }
    y12 <- function(m) { a <- v(u, m); b <- v(u, seq_months(m, -12)); if (is.na(a) || is.na(b)) NA_real_ else 100 * (a / b - 1) }
    y_why <- function(m) { if (!is.na(y12(m))) NULL else { miss <- if (is.na(v(u, seq_months(m, -12)))) seq_months(m, -12) else m
      paste0("unavailable: ", format(miss, "%B %Y"), " NSA index is absent", if (format(miss) %in% gaps_index) " (not collected)" else "") } }
    list(item = label, series = unique(c(s$series_id, u$series_id)),
      cur = list(m1 = r(ref, 1), m3a = ann(ref, 3, 4), m6a = ann(ref, 6, 2), y12 = y12(ref), y12_note = y_why(ref), eff1 = { x <- s$effect_1m[s$date == ref]; if (length(x)) x[1] else NA_real_ }),
      prev = list(m1 = r(prev, 1), m3a = ann(prev, 3, 4), m6a = ann(prev, 6, 2), y12 = y12(prev), y12_note = y_why(prev)))
  }
  list(one("SA0", "All items"), one("SA0L1E", "Core (all items less food and energy)"), one("SA0L12E4", "Supercore (less food, shelter, energy, used cars)"),
       one("SAF1", "Food"), one("SA0E", "Energy"), one("SACL1E", "Core goods"), one("SAH1", "Shelter"), one("SASLE", "Services less energy services"))
}

# Component effects (published), percentage points, at the reference month.
effects_table <- function(cpi, ref) {
  us <- cpi[cpi$area_code == "0000" & cpi$periodicity_code == "R" & !is.na(cpi$date) & cpi$date == ref, ]
  e1 <- us[us$seasonal == "S" & !is.na(us$effect_1m), c("item_code", "item_name", "item_display_level", "effect_1m")]
  e12 <- us[us$seasonal == "U" & !is.na(us$effect_12m), c("item_code", "effect_12m")]
  w <- unique(us[!is.na(us$weight), c("item_code", "weight")])
  out <- dplyr::left_join(dplyr::left_join(e1, e12, by = "item_code"), w[!duplicated(w$item_code), ], by = "item_code")
  out[order(-as.numeric(out$item_display_level == 1 | out$item_display_level == 2), -abs(out$effect_1m)), ]
}

compare_runs <- function(root, cur_cpi, cur_run_id, ref) {   # changes from the previous saved vintage, if any
  runs <- sort(list.dirs(file.path(root, "collections/cpi/data/runs"), recursive = FALSE, full.names = FALSE)); runs <- runs[grepl("^run-", runs) & runs != cur_run_id]
  runs <- runs[runs < cur_run_id]; if (!length(runs)) return(list(available = FALSE, reason = "no earlier saved run to compare with"))
  prev <- runs[length(runs)]; pm <- tryCatch(jsonlite::fromJSON(file.path(root, "collections/cpi/data/runs", prev, "manifest.json"), simplifyVector = FALSE), error = function(e) NULL)
  if (is.null(pm)) return(list(available = FALSE, reason = paste("could not read manifest of", prev)))
  p <- read_weighted(file.path(root, "collections/cpi/data/runs", prev, WEIGHTED_FILE))
  key <- function(d) { d <- d[d$area_code == "0000" & !is.na(d$value) & !is.na(d$date), c("series_id", "date", "value")]; paste(d$series_id, d$date) }
  a <- cur_cpi[cur_cpi$area_code == "0000" & !is.na(cur_cpi$value) & !is.na(cur_cpi$date), c("series_id", "date", "value")]; b <- p[p$area_code == "0000" & !is.na(p$value) & !is.na(p$date), c("series_id", "date", "value")]
  m <- merge(a, b, by = c("series_id", "date"), suffixes = c("", "_prev"))
  list(available = TRUE, previous_run = prev, previous_reference_month = pm$reference_month, common_observations = nrow(m), revised_values = sum(abs(m$value - m$value_prev) > 1e-9),
       new_observations = nrow(a) - nrow(m))
}
