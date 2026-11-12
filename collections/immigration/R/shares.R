# The frozen immigration shares (support/PROVENANCE.md). Loading verifies the SHA-256 and selects columns explicitly:
# the file's stale CES `value` column and its foreign-born share are never returned, so they cannot reach a calculation.
SHARE_COLUMNS <- c("industry_code", "industry_name", "supersector_name", "acs_pct_noncitizen")

load_shares <- function(path, expected_sha256) {
  got <- sha256_file(path)
  if (!identical(got, expected_sha256)) stop("The immigration shares file changed: sha256 ", got, " is not the frozen ", expected_sha256, ". Nothing built.", call. = FALSE)
  d <- read.csv(path, stringsAsFactors = FALSE, colClasses = c(industry_code = "character"))
  miss <- setdiff(SHARE_COLUMNS, names(d)); if (length(miss)) stop("Shares file lacks column(s): ", paste(miss, collapse = ", "), call. = FALSE)
  d <- d[, SHARE_COLUMNS]
  if (anyNA(d$acs_pct_noncitizen) || anyDuplicated(d$industry_code)) stop("Shares file has a missing share or a duplicate industry code.", call. = FALSE)
  tibble::as_tibble(d)
}
