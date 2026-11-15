# Force a UTF-8 character locale so labels such as "25\u201354" are written as UTF-8 JSON
# instead of "<U+2013>" when Rscript starts in the C locale (as in some shells/CI).
invisible(suppressWarnings(Sys.setlocale("LC_CTYPE", "en_US.UTF-8")))

# Small shared utilities: project root, hashing, immutable directories.
# Deliberately minimal. Economic logic lives in each release folder.

find_project_root <- function(start = NULL) {
  # Resolve from the script's own location, never from the interactive working
  # directory. Marker: the nearest ancestor containing both collections/ and editor/.
  if (is.null(start)) {
    args <- commandArgs(trailingOnly = FALSE)
    f <- sub("^--file=", "", args[grepl("^--file=", args)])
    start <- if (length(f) == 1) dirname(normalizePath(f)) else getwd()
  }
  d <- normalizePath(start)
  repeat {
    if (dir.exists(file.path(d, "collections")) && dir.exists(file.path(d, "editor"))) {
      return(d)
    }
    parent <- dirname(d)
    if (parent == d) stop("Could not locate project root from: ", start)
    d <- parent
  }
}

sha256_file <- function(path) {
  digest::digest(file = path, algo = "sha256", serialize = FALSE)
}

sha256_text <- function(x) {
  digest::digest(x, algo = "sha256", serialize = FALSE)
}

new_id <- function(prefix) {
  # UTC timestamp plus short random suffix so retries never collide.
  paste0(prefix, "-", format(Sys.time(), "%Y%m%dT%H%M%SZ", tz = "UTC"), "-",
         paste(sample(c(0:9, letters[1:6]), 4, replace = TRUE), collapse = ""))
}

# Create a directory that must not already exist. Runs and builds are immutable.
create_immutable_dir <- function(path) {
  if (dir.exists(path)) stop("Refusing to overwrite existing immutable directory: ", path)
  dir.create(path, recursive = TRUE)
  invisible(path)
}

write_json_pretty <- function(x, path) {
  jsonlite::write_json(x, path, auto_unbox = TRUE, pretty = TRUE, null = "null",
                       na = "null", digits = NA)
}

# Lock a finished run/build directory against accidental edits: files first, then
# every subdirectory deepest-first, then the top directory. (Locking only the files
# and the top directory leaves subfolders such as raw/ writable.)
lock_dir <- function(path) {
  files <- list.files(path, recursive = TRUE, full.names = TRUE)
  files <- files[!dir.exists(files)]
  Sys.chmod(files, "0444")
  dirs <- list.dirs(path, recursive = TRUE, full.names = TRUE)
  dirs <- dirs[order(nchar(dirs), decreasing = TRUE)]   # deepest first, top dir last
  Sys.chmod(dirs, "0555")
  invisible(path)
}

unlock_dir <- function(path) {
  dirs <- list.dirs(path, recursive = TRUE, full.names = TRUE)
  dirs <- dirs[order(nchar(dirs))]                       # top first so children become reachable
  Sys.chmod(dirs, "0755")
  files <- list.files(path, recursive = TRUE, full.names = TRUE); files <- files[!dir.exists(files)]
  Sys.chmod(files, "0644")
  invisible(path)
}
