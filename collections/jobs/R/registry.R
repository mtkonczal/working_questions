# Chart registry = one YAML fragment per chart in collections/jobs/charts/. Adding a chart
# is adding a file; nothing else is edited, so ports can proceed independently.
#
# Fragment fields:
#   id, title_neutral, topics[], tier (core|reserve|archive), refresh
#   (every_release|on_request|frozen), method_version, status (migrated|held),
#   hold_reason, source (api), series: [{id, start_year, label}], calc: file name
#   under collections/jobs/R/calculations/, legacy: {script, outputs, note}

load_registry <- function(root) {
  files <- list.files(file.path(root, "collections", "jobs", "charts"), pattern = "\\.yml$", full.names = TRUE)
  reg <- lapply(files, yaml::read_yaml)
  names(reg) <- vapply(reg, \(x) x$id, character(1))
  stopifnot(!anyDuplicated(names(reg)))
  reg
}

# Charts eligible for the routine pull: migrated and refreshed every release.
active_charts <- function(reg) {
  Filter(\(x) identical(x$status, "migrated") && identical(x$refresh, "every_release"), reg)
}

# Union of required series with the EARLIEST start year any chart needs, so each
# series is fetched with the full history every dependent chart requires.
required_series <- function(reg) {
  rows <- lapply(reg, \(ch) data.frame(
    id = vapply(ch$series, \(s) s$id, character(1)),
    start_year = vapply(ch$series, \(s) as.integer(s$start_year), integer(1))))
  all <- dplyr::bind_rows(rows)
  if (!nrow(all)) return(setNames(integer(), character()))
  agg <- stats::aggregate(start_year ~ id, all, min)
  setNames(agg$start_year, agg$id)
}
