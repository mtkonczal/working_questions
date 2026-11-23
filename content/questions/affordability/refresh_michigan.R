# From the repository root: Rscript content/questions/affordability/refresh_michigan.R
# Optional argument: directory in which to save dated survey vintages.
main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) > 1L) stop("Expected at most one output directory.")
  root <- if (length(args)) args[[1]] else ".editor-work/affordability/michigan"
  dir.create(root, recursive = TRUE, showWarnings = FALSE)
  stamp <- format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC")
  dest <- file.path(root, stamp)
  stage <- tempfile("staging-", tmpdir = root)
  if (!dir.create(stage)) stop("Cannot create staging directory.")
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)

  tables <- "https://data.sca.isr.umich.edu/tables.php"
  catalog <- rvest::read_html(tables)
  workbook_url <- function(id) {
    selector <- sprintf('a[data-docname="%s"][data-doctype="table: xls"]', id)
    links <- rvest::html_attr(rvest::html_elements(catalog, selector), "href")
    if (length(links) != 1L) stop("Expected one Excel link for ", id)
    xml2::url_absolute(links, tables)
  }
  urls <- c("tbmics.csv" = "https://www.sca.isr.umich.edu/files/tbmics.csv",
            "tbmiccice.csv" = "https://www.sca.isr.umich.edu/files/tbmiccice.csv",
            "table7.xls" = workbook_url("YB 7"),
            "age.xls" = workbook_url("RB 3n"), "party.xls" = workbook_url("RB 5b"))
  paths <- file.path(stage, names(urls))
  for (i in seq_along(urls)) {
    if (download.file(urls[[i]], paths[i], mode = "wb", quiet = TRUE) != 0)
      stop("Download failed for ", names(urls)[i])
  }

  read_index <- function(path, measures) {
    x <- read.csv(path)
    stopifnot(identical(names(x), c("Month", "YYYY", measures)))
    date <- as.Date(sprintf("%04d-%02d-01", x$YYYY, match(x$Month, month.name)))
    stopifnot(!anyNA(date), !anyDuplicated(date),
              all(vapply(x[measures], is.numeric, logical(1))))
    data.frame(date, x[measures])
  }
  headline <- read_index(paths[1], "ICS_ALL")
  components <- read_index(paths[2], c("ICC", "ICE"))
  stopifnot(max(headline$date) == max(components$date))
  # Preserve irregular early observations and unavailable historical components.
  indices <- merge(headline, components, by = "date", all = TRUE)
  stopifnot(all(is.finite(unlist(tail(indices[-1], 1)))))
  write.csv(indices, file.path(stage, "indices.csv"), row.names = FALSE, na = "")

  # Michigan's monthly Table 7 is a rolling window. Each reason is a share
  # of respondents. Respondents can give multiple reasons.
  cells <- as.matrix(readxl::read_excel(paths[3], col_names = FALSE,
                                        col_types = "text", .name_repair = "minimal"))
  months_row <- which(rowSums(matrix(cells %in% month.abb, nrow = nrow(cells))) >= 12)
  stopifnot(length(months_row) == 1L)
  cols <- which(cells[months_row, ] %in% month.abb)
  date <- as.Date(sprintf("%04d-%02d-01", as.integer(cells[months_row + 1L, cols]),
                          match(cells[months_row, cols], month.abb)))
  reasons <- data.frame(date)
  labels <- c(higher_prices_pct = "Higher prices", lower_income_pct = "Income lower")
  for (key in names(labels)) {
    row <- which(trimws(cells[, 1]) == labels[[key]])
    stopifnot(length(row) == 1L)
    values <- as.numeric(sub("%$", "", cells[row, cols]))
    stopifnot(all(is.finite(values) & values >= 0 & values <= 100))
    reasons[[key]] <- values
  }
  stopifnot(identical(date, seq(min(date), max(date), by = "month")))
  write.csv(reasons, file.path(stage, "finance_reasons.csv"), row.names = FALSE)
  # Historical (RB) tables contain individual months. The current booklets
  # report three-month moving averages for these same groups.
  read_groups <- function(filename, dimension, labels) {
    x <- as.matrix(readxl::read_excel(file.path(stage, filename), col_names = FALSE,
                                      col_types = "text", .name_repair = "minimal"))
    stopifnot(ncol(x) == 11L, identical(unname(x[3, 3:11]), rep(labels, 3)),
              identical(unname(stats::na.omit(x[2, ])) |> as.vector(),
                        c("SENTIMENT INDEX", "CURRENT INDEX", "EXPECTED INDEX")))
    x <- x[x[, 1] %in% month.name, , drop = FALSE]
    date <- as.Date(sprintf("%04d-%02d-01", as.integer(x[, 2]), match(x[, 1], month.name)))
    stopifnot(length(date) > 0L, !anyNA(date), !anyDuplicated(date), !is.unsorted(date))
    dplyr::bind_rows(lapply(seq_along(labels), function(i) {
      data.frame(date, dimension, group = labels[i], ICS_ALL = as.numeric(x[, 2+i]),
                 ICC = as.numeric(x[, 5+i]), ICE = as.numeric(x[, 8+i]))
    }))
  }
  groups <- dplyr::bind_rows(read_groups("age.xls", "age", c("18-34", "35-54", "55+")),
                             read_groups("party.xls", "party", c("DEM", "IND", "REP")))
  latest <- subset(groups, date == max(date))
  stopifnot(nrow(latest) == 6L, all(is.finite(as.matrix(latest[c("ICS_ALL", "ICC", "ICE")]))))
  write.csv(groups, file.path(stage, "subgroup_indices.csv"), row.names = FALSE, na = "")
  print(latest, row.names = FALSE)
  write.csv(data.frame(file = names(urls), url = unname(urls), retrieved_utc = stamp,
                       sha256 = vapply(paths, digest::digest, character(1),
                                       file = TRUE, algo = "sha256")),
            file.path(stage, "sources.csv"), row.names = FALSE)
  if (dir.exists(dest) || !file.rename(stage, dest)) stop("Cannot save vintage ", dest)
  print(tail(indices, 2), row.names = FALSE)
  print(tail(reasons, 2), row.names = FALSE)
  message("Saved ", normalizePath(dest))
}
main()
