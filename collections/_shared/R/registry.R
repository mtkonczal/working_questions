# Chart registry: one YAML fragment per chart in collections/<collection>/charts/, sorted by filename.
# Duplicate chart ids are an error. Fragment fields are documented in collections/_template/README.md.
# Collection-specific helpers (jobs: active_charts, required_series) stay in that collection's R/registry.R.
load_registry <- function(root, collection) {
  files <- sort(list.files(file.path(root, "collections", collection, "charts"), pattern = "\\.yml$", full.names = TRUE))
  reg <- lapply(files, yaml::read_yaml)
  names(reg) <- vapply(reg, \(x) x$id, character(1))
  dup <- unique(names(reg)[duplicated(names(reg))])
  if (length(dup)) stop("Duplicate chart id(s) in collections/", collection, "/charts: ", paste(dup, collapse = ", "))
  reg
}
