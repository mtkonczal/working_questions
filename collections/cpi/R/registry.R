# Chart registry: one YAML fragment per chart in collections/cpi/charts/ (same pattern as collections/jobs/R/registry.R).
# Fields: id, title_neutral, topics, tier, status (migrated|held), hold_reason, calc, params, needs (index|weight|effect),
# seasonal, units, horizon, weight_column, denominator, basket, source {script, outputs, note}, order.
load_registry <- function(root) {
  files <- sort(list.files(file.path(root, "collections", "cpi", "charts"), pattern = "\\.yml$", full.names = TRUE))
  reg <- lapply(files, yaml::read_yaml); names(reg) <- vapply(reg, \(x) x$id, character(1))
  stopifnot(!anyDuplicated(names(reg))); reg
}
