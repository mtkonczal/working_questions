# Rscript .../fetch_details.R NEW_VINTAGE_DIRECTORY
# Download public BEA responses. Keep request credentials out of the saved payloads.
args <- commandArgs(TRUE)
stopifnot(length(args) == 1, nzchar(Sys.getenv("BEA_KEY")))
dir.create(args[1], showWarnings = FALSE, recursive = TRUE)
fetch <- function(name, params) {
  dest <- file.path(args[1], paste0(name, ".json"))
  if (file.exists(dest)) return(invisible(dest))
  r <- httr::GET("https://apps.bea.gov/api/data/", query = c(list(UserID = Sys.getenv("BEA_KEY"),
    ResultFormat = "JSON"), params), httr::timeout(120))
  stopifnot(httr::status_code(r) == 200)
  payload <- jsonlite::fromJSON(httr::content(r, "text", encoding = "UTF-8"), simplifyVector = FALSE)
  obj <- payload[[1]]
  result <- obj[[which(tolower(names(obj)) == "results")]]
  if (!is.null(result$Error)) stop(name, ": ", result$Error$ErrorDetail$Description)
  stopifnot(length(result) > 0)
  writeLines(jsonlite::toJSON(result, auto_unbox = TRUE), dest)
}
for (tab in c("SQINC6N", "SQINC7N")) {
  fetch(tab, list(method="GetData", datasetname="Regional", TableName=tab, GeoFIPS="00000", LineCode="ALL", Year="LAST5"))
}
fetch("benefits", list(method="GetData", datasetname="NIPA", TableName="T70800", Frequency="A", Year="2025"))
fetch("industry_tables", list(method="GetParameterValues", datasetname="GDPbyIndustry", ParameterName="TableID"))
for (tab in c("T61200D", "T70900", "T61800D", "T62000D", "T62100D")) {
  fetch(tab, list(method="GetData", datasetname="NIPA", TableName=tab, Frequency="A", Year="2025"))
}
fetch("output_contributions", list(method="GetData", datasetname="GDPbyIndustry", TableID="13", Frequency="Q", Industry="ALL", Year="2025,2026"))
