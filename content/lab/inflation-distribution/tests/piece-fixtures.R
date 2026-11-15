# Writes R reference values (slice_reference) for the piece test. From the repo root:
#   Rscript content/lab/inflation-distribution/tests/piece-fixtures.R
suppressPackageStartupMessages(library(jsonlite))
source('content/lab/inflation-distribution/R/export.R')
dir <- 'content/lab/inflation-distribution/data'
M <- read_artifact(dir)
cases <- list(list('CPI', '2026-10', 1), list('CPI', '2026-08', 12), list('CPI', '2026-09', 12), list('CPI', '2026-10', 12), list('CPI', '2025-12', 1),
              list('PCE', '2026-09', 1), list('PCE', '2026-09', 12))
out <- lapply(cases, function(cs) {
  r <- slice_reference(M[[cs[[1]]]], as.Date(paste0(cs[[2]], '-01')), cs[[3]], threshold = 0.03, trim = 0.25)
  list(measure = cs[[1]], month = cs[[2]], window = cs[[3]], threshold = 0.03, trim = 0.25, weight_month = r$weight_month, weight_month_requested = r$weight_month_requested, n_items = r$n_items,
       covered = r$covered_weight_share, available = r$available, headline = r$headline, weighted_mean = r$weighted_mean,
       weighted_median = r$weighted_median, trimmed_mean = r$trimmed_mean, n_above = r$n_above, share_above = r$weight_share_above,
       hist_count = r$histogram$count, hist_share = r$histogram$weight_share)
})
write_json(out, 'content/lab/inflation-distribution/tests/piece-fixtures.json', digits = NA, auto_unbox = TRUE, na = 'null')
cat('wrote', length(out), 'fixtures\n')
