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
for (f in c("series", "measures", "checks")) source(file.path(piece, "R", paste0(f, ".R")))

a <- commandArgs(trailingOnly = TRUE)
run_id <- { i <- which(a == "--run-id"); if (length(i)) a[i + 1] else stop("--run-id is required") }
dir <- file.path(piece, "runs", run_id); if (!dir.exists(dir)) stop("Run not found: ", dir)

# Hashes first: a run edited after the fact is not a vintage.
sums <- readLines(file.path(dir, "SHA256SUMS"))
for (l in sums) { h <- sub(" .*$", "", l); p <- sub("^[0-9a-f]+ ", "", l)
  if (!identical(sha256_file(file.path(dir, p)), h)) stop("Hash mismatch in run ", run_id, ": ", p) }
man <- jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE)
comp <- as.data.frame(readr::read_csv(file.path(dir, "components.csv"), show_col_types = FALSE, progress = FALSE))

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

# --- fixtures for the JS engine ------------------------------------------------------------------------------------------------
ch <- all_choices()
fx <- lapply(ch, function(x) list(choices = x, values = num(labor_share(comp, x))))
jsonlite::write_json(list(run_id = run_id, years = comp$year, cases = fx), file.path(piece, "tests", "fixtures.json"),
                     auto_unbox = TRUE, digits = NA, na = "null")
cat(sprintf("\nWrote data/components.json (%d series), data/metadata.json, tests/fixtures.json (%d combinations).\n", length(keys), length(fx)))
cat("Next: node content/lab/labor-share/tests/measures.test.cjs\n")
