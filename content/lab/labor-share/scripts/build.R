#!/usr/bin/env Rscript
# OFFLINE. Reads one saved run and writes the page's data:
#   data/components.json   every input series by year (the page computes each labor share from these with piece.js)
#   data/metadata.json     run id, vintage, units, sources
#   tests/fixtures.json    R reference values for every allowed choice combination (measures.test.cjs compares the JS engine)
# Prints identity checks and a comparison with Karabarbounis (2024) Table 3; stops loudly if an identity fails or a check is far off.
# Usage (repo root):  Rscript content/lab/labor-share/scripts/build.R --run-id run-YYYYMMDDTHHMMSSZ-xxxx

root <- (function() { a <- commandArgs(FALSE); f <- sub("^--file=", "", a[grepl("^--file=", a)])
  d <- normalizePath(dirname(f)); while (!file.exists(file.path(d, "collections", "_shared", "R", "utils.R"))) { p <- dirname(d); if (p == d) stop("Project root not found"); d <- p }; d })()
piece <- file.path(root, "content/lab/labor-share")
source(file.path(root, "collections/_shared/R/utils.R"))
for (f in c("series", "snapshot", "measures", "checks")) source(file.path(piece, "R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE)
getarg <- function(k) { i <- which(a == k); if (length(i)) a[i + 1] else NULL }
run_id <- getarg("--run-id"); if (is.null(run_id)) stop("--run-id is required")
dir <- file.path(piece, "runs", run_id); if (!dir.exists(dir)) stop("Run not found: ", dir)

# Hashes first: a run edited after the fact is not a vintage.
sums <- readLines(file.path(dir, "SHA256SUMS"))
for (l in sums) { h <- sub(" .*$", "", l); p <- sub("^[0-9a-f]+ ", "", l)
  if (!identical(sha256_file(file.path(dir, p)), h)) stop("Hash mismatch in run ", run_id, ": ", p) }
man <- jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE)
# Re-extract from the verified immutable raw/ files so new series in R/series.R work offline without touching the saved run.
raw_dir <- file.path(dir, "raw")
comp <- merge(extract_bea(read_bea_raw(raw_dir)), extract_bls(read_bls_raw(raw_dir)), by = "year", all.x = TRUE)

# Stop at the last year BEA has. Missing BLS years (CPS before 1948, LPC before 1947, current year) stay null; never filled.
comp <- comp[!is.na(comp$gdp), ]
cat(sprintf("Run %s: %d-%d (%d years)\n", run_id, min(comp$year), max(comp$year), nrow(comp)))

check_identities(comp)              # stops on failure
k <- compare_karabarbounis(comp)    # prints; stops if any raw change is more than 1.5 pp from the published Table 3
print(k, row.names = FALSE)

# --- page data ------------------------------------------------------------------------------------------------------------------
keys <- c(BEA_SERIES$key, BLS_SERIES$key)
num <- function(x) { x <- round(x, 6); x[is.na(x)] <- NA; x }
components <- list(schema = 1L, run_id = run_id, years = comp$year,
  series = setNames(lapply(keys, function(k) num(comp[[k]])), keys))
meta <- list(schema = 1L, run_id = run_id, retrieved_utc = man$retrieved_utc, bea_last_year = man$bea$last_year,
  units = list(bea = "billions of current dollars", cps = "thousands of persons, annual average, not seasonally adjusted",
               bls_index = "index, 2017 = 100"),
  sources = c(
    setNames(lapply(seq_len(nrow(BEA_SERIES)), function(i) list(agency = "BEA", code = BEA_SERIES$code[i], table_line = BEA_SERIES$where[i],
      label = BEA_SERIES$label[i])), BEA_SERIES$key),
    setNames(lapply(seq_len(nrow(BLS_SERIES)), function(i) list(agency = "BLS", code = BLS_SERIES$id[i], label = BLS_SERIES$title[i])), BLS_SERIES$key)),
  karabarbounis_check = k)
dd <- file.path(piece, "data")
jsonlite::write_json(components, file.path(dd, "components.json"), auto_unbox = TRUE, digits = NA, na = "null")
write_json_pretty(meta, file.path(dd, "metadata.json"))

# --- quarterly data (from BEA nipadataQ.txt if available) ----------------------------------------------------------------------
q_raw <- getarg("--quarterly-raw")
if (is.null(q_raw)) {
  gdp_runs <- sort(list.files(file.path(root, "collections/gdp/data/runs"), pattern = "^run-", full.names = TRUE))
  if (length(gdp_runs)) {
    cand <- file.path(tail(gdp_runs, 1), "raw", "nipadataQ.txt")
    if (file.exists(cand)) q_raw <- cand
  }
}
if (!is.null(q_raw) && file.exists(q_raw)) {
  qd <- readr::read_csv(q_raw, col_types = readr::cols(`%SeriesCode` = "c", Period = "c", Value = readr::col_number()), progress = FALSE)
  names(qd)[names(qd) == "%SeriesCode"] <- "SeriesCode"
  q_codes <- intersect(BEA_SERIES$code, unique(qd$SeriesCode))
  q_sub <- BEA_SERIES[BEA_SERIES$code %in% q_codes, ]
  q_periods <- sort(unique(qd$Period[qd$SeriesCode == "A191RC"]))
  q_series <- setNames(lapply(seq_len(nrow(q_sub)), function(i) {
    d <- qd[qd$SeriesCode == q_sub$code[i], c("Period", "Value")]
    m <- match(q_periods, d$Period)
    num(d$Value[m] / 1000)
  }), q_sub$key)
  quarterly <- list(schema = 1L, source = basename(dirname(dirname(q_raw))), quarters = q_periods, series = q_series)
  jsonlite::write_json(quarterly, file.path(dd, "quarterly.json"), auto_unbox = TRUE, digits = NA, na = "null")
  cat(sprintf("Wrote data/quarterly.json (%d series, %s..%s).\n", length(q_series), q_periods[1], tail(q_periods, 1)))
}

# --- fixtures for the JS engine ------------------------------------------------------------------------------------------------
ch <- all_choices()
fx <- lapply(ch, function(x) list(choices = x, values = num(labor_share(comp, x))))
jsonlite::write_json(list(run_id = run_id, years = comp$year, cases = fx), file.path(piece, "tests", "fixtures.json"),
                     auto_unbox = TRUE, digits = NA, na = "null")
cat(sprintf("\nWrote data/components.json (%d series), data/metadata.json, tests/fixtures.json (%d combinations).\n", length(keys), length(fx)))
cat("Next: node content/lab/labor-share/tests/measures.test.cjs\n")
