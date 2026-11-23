#!/usr/bin/env Rscript
# Freeze saved aggregate exports. This command does not contact IPUMS.
main <- function() {
  args <- commandArgs(trailingOnly = TRUE)
  if (length(args) != 2L || args[1] != "--source-root")
    stop("Usage: Rscript collections/ipums/scripts/import.R --source-root /path/to/Documents")

  root <- find_project_root()
  source_root <- normalizePath(path.expand(args[2]), mustWork = TRUE)
  coll <- file.path(root, "collections/ipums")
  cfg <- yaml::read_yaml(file.path(coll, "inputs.yml"))
  id <- new_id("run")
  dest <- file.path(coll, "data/runs", id)
  stage <- file.path(dirname(dest), paste0(".", id))
  create_immutable_dir(stage)
  on.exit(unlink(stage, recursive = TRUE), add = TRUE)

  sources <- lapply(names(cfg$inputs), function(key) {
    entry <- cfg$inputs[[key]]
    path <- file.path(source_root, entry$path)
    script <- file.path(source_root, entry$script)
    if (!file.exists(path) || !file.exists(script)) stop("Missing source export or script: ", key, " (", path, ")")
    checksum <- sha256_file(path)
    copy <- file.path(stage, paste0(key, ".csv"))
    if (is.null(entry$table)) {
      if (!file.copy(path, copy) || sha256_file(copy) != checksum) stop("Copy failed or source changed: ", path)
    } else {
      # The RDS may include other objects. Freeze only the named aggregate table.
      aggregate <- readRDS(path)[[entry$table]]
      if (!is.data.frame(aggregate) || !nrow(aggregate)) stop("Missing aggregate table in ", path)
      write.csv(aggregate, copy, row.names = FALSE)
      if (sha256_file(path) != checksum) stop("Source changed during import: ", path)
    }
    cat(sprintf("Imported %-19s %s\n", key, entry$vintage))
    c(entry, list(source_sha256 = checksum, script_sha256 = sha256_file(script), file = basename(copy),
                  sha256 = sha256_file(copy)))
  })
  names(sources) <- names(cfg$inputs)
  write_json_pretty(list(run_id = id, status = "complete", reference_month = cfg$reference_month,
                        imported_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
                        note = "Pilot assembled from saved aggregate exports. No fresh IPUMS retrieval.",
                        expected_core_ends = cfg$expected_core_ends, sources = sources),
                    file.path(stage, "manifest.json"))
  write_sums(stage)
  if (!file.rename(stage, dest)) stop("Failed to install run: ", dest)
  lock_dir(dest)
  cat("Run:", id, "\n")
}

script <- sub("^--file=", "", grep("^--file=", commandArgs(FALSE), value = TRUE))
source(file.path(dirname(normalizePath(script)), "../../_shared/R/utils.R"))
source(file.path(find_project_root(), "collections/ipums/R/artifacts.R"))
main()
