# CES flat-file extraction and run loading. The network lives only in scripts/refresh.R; everything here is pure or offline.
# A run (data/runs/<run-id>/) holds normalized, filtered tables, NOT the raw flat files (the full CES pull is about 3 GB):
#   employment.csv   industry_code, industry_name, supersector_name, date, value      SA all employees, thousands, the diffusion industries
#   aux.csv          measure, industry_code, industry_name, date, value               measure = ahe_all | hours_all | ahe_nonsup | hours_nonsup
#   aggregates.csv   series, date, value                                              total_nonfarm, total_private (SA, thousands)
# plus manifest.json and SHA256SUMS. The filter rules are in config.yml (ces:).

CES_NEEDED <- c("industry_code", "industry_name", "supersector_name", "data_type_code", "seasonal", "value")

extract_ces_tables <- function(ces, cfg, diffusion_codes) {
  miss <- setdiff(CES_NEEDED, names(ces)); if (length(miss)) stop("CES flat-file pull lacks column(s): ", paste(miss, collapse = ", "), call. = FALSE)
  if (!"date" %in% names(ces)) ces$date <- as.Date(paste0(ces$year, "-", substr(ces$period, 2, 3), "-01"))
  ces <- ces[ces$seasonal == cfg$ces$seasonal & as.integer(format(ces$date, "%Y")) >= cfg$ces$start_year, ]
  ces$industry_code <- as.character(ces$industry_code)
  dt <- cfg$ces$data_types
  e <- ces[ces$data_type_code == dt$employment & ces$industry_code %in% diffusion_codes, c("industry_code", "industry_name", "supersector_name", "date", "value")]
  aux <- do.call(rbind, lapply(c("ahe_all", "hours_all", "ahe_nonsup", "hours_nonsup"), function(m) {
    x <- ces[ces$data_type_code == dt[[m]] & ces$industry_code %in% diffusion_codes, c("industry_code", "industry_name", "date", "value")]
    if (nrow(x)) cbind(measure = m, x, stringsAsFactors = FALSE) else NULL }))
  codes <- unlist(cfg$ces$aggregates)
  a <- ces[ces$data_type_code == dt$employment & ces$industry_code %in% codes, c("industry_code", "date", "value")]
  a$series <- names(codes)[match(a$industry_code, codes)]
  list(employment = e[order(e$industry_code, e$date), ], aux = aux[order(aux$measure, aux$industry_code, aux$date), ], aggregates = a[order(a$series, a$date), c("series", "date", "value")])
}

# Findings that make a run unusable ("error") or worth reading ("warn"). status is "complete" only with no error.
check_run <- function(tables, shares, cfg, reference_month) {
  f <- list(); add <- function(level, msg) f[[length(f) + 1]] <<- data.frame(level = level, message = msg)
  e <- tables$employment; a <- tables$aggregates
  if (!nrow(e)) add("error", "No employment rows were extracted.")
  else {
    n <- table(e$date); full <- as.Date(names(n)[n >= cfg$rules$min_industries_full_month])
    if (!length(full)) add("error", sprintf("No month has %d or more industries reporting.", cfg$rules$min_industries_full_month))
    missing <- setdiff(shares$industry_code, unique(e$industry_code))
    if (length(missing)) add("error", sprintf("%d industries in the shares file are absent from the CES pull: %s", length(missing), paste(head(missing, 5), collapse = ", ")))
    nm <- merge(unique(e[, c("industry_code", "industry_name")]), shares[, c("industry_code", "industry_name")], by = "industry_code", suffixes = c("_ces", "_shares"))
    bad <- nm[nm$industry_name_ces != nm$industry_name_shares, ]; if (nrow(bad)) add("error", sprintf("%d industry names differ between CES and the shares file (the posts join on code and name): %s", nrow(bad), paste(head(bad$industry_code, 5), collapse = ", ")))
    if (length(full) && as.integer(format(max(full), "%Y")) * 12 + as.integer(format(max(full), "%m")) < as.integer(substr(reference_month, 1, 4)) * 12 + as.integer(substr(reference_month, 6, 7)) - 3)
      add("warn", sprintf("The latest full month is %s, more than three months before the reference month %s.", format(max(full), "%Y-%m"), reference_month))
  }
  if (!nrow(a) || !all(c("total_nonfarm", "total_private") %in% a$series)) add("error", "Total nonfarm and total private employment are not both present.")
  else if (format(max(a$date), "%Y-%m") < reference_month) add("error", sprintf("Total nonfarm ends %s, before the reference month %s.", format(max(a$date), "%Y-%m"), reference_month))
  if (!nrow(tables$aux)) add("warn", "No wage or hours rows were extracted.")
  if (length(f)) do.call(rbind, f) else data.frame(level = character(), message = character())
}

read_table <- function(path) {
  h <- names(read.csv(path, nrows = 1)); d <- read.csv(path, stringsAsFactors = FALSE, colClasses = if ("industry_code" %in% h) c(industry_code = "character") else NA)
  d$date <- as.Date(d$date); d
}
load_run <- function(root, run_id) {
  dir <- file.path(root, "collections/immigration/data/runs", run_id)
  if (!dir.exists(dir)) stop("Run not found: ", run_id)
  list(dir = dir, manifest = jsonlite::fromJSON(file.path(dir, "manifest.json"), simplifyVector = FALSE), employment = read_table(file.path(dir, "employment.csv")),
       aux = read_table(file.path(dir, "aux.csv")), aggregates = read_table(file.path(dir, "aggregates.csv")))
}
verify_run_hashes <- function(dir) {
  sums <- readLines(file.path(dir, "SHA256SUMS")); bad <- character()
  for (ln in sums) { h <- sub(" .*", "", ln); p <- sub("^[^ ]+ ", "", ln); if (!file.exists(file.path(dir, p)) || sha256_file(file.path(dir, p)) != h) bad <- c(bad, p) }
  bad
}

# A stale run (status other than "complete") builds only as an explicit rehearsal; the build is then marked rehearsal. Returns the rehearsal flag.
assert_run_buildable <- function(man, rehearsal_flag = FALSE) {
  if (!identical(man$status, "complete") && !rehearsal_flag)
    stop("Run ", man$run_id, " has status '", man$status, "', not 'complete'. Fix the findings and refresh, or pass --rehearsal to build a practice (never publishable) build.", call. = FALSE)
  isTRUE(man$rehearsal) || rehearsal_flag
}
remove_failed_build <- function(bdir) if (dir.exists(bdir)) { unlock_dir(bdir); unlink(bdir, recursive = TRUE) }   # unlock_dir: collections/_shared/R/utils.R
