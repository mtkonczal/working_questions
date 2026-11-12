# One-off extraction of the offline test fixtures from the two blog repos (needs them on disk; the tests themselves never do).
# Run from anywhere: Rscript collections/immigration/tests/fixtures/make_fixtures.R <github-dir>
# Fixtures (see PROVENANCE.md next to this file):
#   may_vintage_*   from blogs_2026_05_tracking_noncitizen_jobs/data (CES through 2026-06, latest full month 2026-05). This is the vintage that
#                   reproduces the April and May posts' published numbers.
#   april_vintage_* from blogs_2026_04_noncitizens_by_industry/data (CES through 2026-09). Used ONLY for wage and hours consistency checks:
#                   the wage and hours caches exist only in this repo and no published April number can be reproduced from them.
suppressPackageStartupMessages(library(dplyr))
gh <- commandArgs(trailingOnly = TRUE)[1]; here <- "collections/immigration/tests/fixtures"
may <- file.path(gh, "blogs_2026_05_tracking_noncitizen_jobs/data"); apr <- file.path(gh, "blogs_2026_04_noncitizens_by_industry/data")
emp_cols <- c("industry_code", "industry_name", "supersector_name", "date", "value")
w <- function(x, f) { con <- gzfile(file.path(here, f), "w"); write.csv(x, con, row.names = FALSE); close(con) }
e <- readRDS(file.path(may, "ces_diffusion.rds")) %>% select(all_of(emp_cols)) %>% mutate(industry_code = as.character(industry_code)) %>% arrange(industry_code, date)
w(e, "may_vintage_employment.csv.gz")
write.csv(readRDS(file.path(may, "ces_aggregates.rds")) %>% arrange(series, date), file.path(here, "may_vintage_aggregates.csv"), row.names = FALSE)
e2 <- readRDS(file.path(apr, "ces_diffusion.rds")) %>% select(all_of(emp_cols)) %>% mutate(industry_code = as.character(industry_code)) %>% filter(date >= "2022-01-01") %>% arrange(industry_code, date)
w(e2, "april_vintage_employment.csv.gz")
for (nm in c("nonsup_wages", "wages", "nonsup_hours")) {
  x <- readRDS(file.path(apr, paste0("ces_", nm, ".rds"))) %>% select(industry_code, industry_name, date, value) %>% mutate(industry_code = as.character(industry_code)) %>% filter(date >= "2022-01-01") %>% arrange(industry_code, date)
  w(x, paste0("april_vintage_", nm, ".csv.gz"))
}
cat("wrote fixtures to", here, "\n")
