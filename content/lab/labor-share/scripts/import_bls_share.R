# Run from the repo root with a local copy of the BLS Major Sector workbook.
args <- commandArgs(trailingOnly = TRUE)
if (length(args) != 1L || !file.exists(args[1])) {
  stop("Usage: Rscript content/lab/labor-share/scripts/import_bls_share.R <BLS workbook.xlsx>", call. = FALSE)
}
workbook <- args[1]
read_share <- function(sheet) {
  tab <- readxl::read_excel(workbook, sheet = sheet, col_names = FALSE,
                            col_types = "text", .name_repair = "minimal")
  key <- c("Nonfarm business sector", "All workers", "Labor share", "Percentage")
  i <- which(Reduce("&", Map("==", tab[1:4], as.list(key))))
  if (length(i) != 1L) stop("Expected one labor share percentage row in ", sheet, call. = FALSE)
  period <- unlist(tab[3, -(1:4)], use.names = FALSE)
  value <- as.numeric(unlist(tab[i, -(1:4)], use.names = FALSE))
  if (anyNA(value) || any(value <= 0 | value >= 100)) {
    stop("Invalid labor share percentages in ", sheet, call. = FALSE)
  }
  list(period = period, value = value)
}

quarterly <- read_share("Quarterly")
annual <- read_share("Annual")
quarter_pattern <- "^([0-9]{4}) Q([1-4])$"
stopifnot(all(grepl(quarter_pattern, quarterly$period)), all(grepl("^[0-9]{4}$", annual$period)))
q <- data.frame(
  year = as.integer(sub(quarter_pattern, "\\1", quarterly$period)),
  quarter = as.integer(sub(quarter_pattern, "\\2", quarterly$period)),
  percent = quarterly$value
)
a <- data.frame(year = as.integer(annual$period), percent = annual$value)
stopifnot(all(diff(q$year * 4L + q$quarter) == 1L), all(diff(a$year) == 1L))
release <- readxl::read_excel(workbook, sheet = "ReadMe", range = "A2:A2",
                              col_names = FALSE, .name_repair = "minimal")[[1]][1]
stopifnot(grepl("^Data released .*;", release))

jsonlite::write_json(
  list(release = sub("^Data released (.*);.*$", "\\1", release),
       sha256 = digest::digest(file = workbook, algo = "sha256"),
       quarterly = q, annual = a),
  "content/lab/labor-share/data/bls-share.json",
  auto_unbox = TRUE, dataframe = "values", digits = NA
)
message(nrow(q), " quarterly and ", nrow(a), " annual BLS nonfarm business labor share levels")
