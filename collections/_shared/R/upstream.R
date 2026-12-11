# Resolve the upstream run a downstream builder reads, and read files from it only after a SHA-256 check.
# Contract (scripts/release.sh writes collections/<name>/work/latest.txt as "run=<id> build=<id> ref=<period>" after a real build):
#   explicit id (a --<name>-run-id argument)  >  work/latest.txt  >  the newest complete non-rehearsal run in data/runs/.
# A latest.txt that names a missing, incomplete or rehearsal run is skipped with a message; an explicit id must be complete (it may be a
# rehearsal: the caller then marks its own build as a rehearsal). Paths are relative to the repository root (run builders from there).
`%||%` <- function(a, b) if (is.null(a)) b else a
# Upstream runs: explicit id, else work/latest.txt, else the newest complete non-rehearsal run. A latest.txt that names a rehearsal or
# incomplete run is skipped (with a message) unless the id was passed explicitly. Every file read from a run is checked against SHA256SUMS.
upstream_run <- function(collection, explicit=NULL) {
  runs <- file.path("collections",collection,"data/runs")
  load <- function(id) { if (!grepl("^run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$", id %||% "")) stop("Invalid ",collection," run id: ",id)
    f <- file.path(runs,id,"manifest.json"); if (!file.exists(f)) stop(collection," run not found: ",id)
    jsonlite::fromJSON(f, simplifyVector=FALSE) }
  usable <- function(man) identical(man$status,"complete")
  if (!is.null(explicit)) { man <- load(explicit)
    if (!usable(man)) stop(collection," run ",explicit," has status ",man$status %||% "missing",", not complete")
    return(list(id=explicit, dir=file.path(runs,explicit), manifest=man, source="argument")) }
  lt <- file.path("collections",collection,"work/latest.txt")
  if (file.exists(lt)) {
    id <- sub(".*\\brun=(run-[^ ]+).*","\\1", readLines(lt, warn=FALSE)[1])
    man <- tryCatch(load(id), error=function(e) NULL)
    if (!is.null(man) && usable(man) && !isTRUE(man$rehearsal)) {
      newer <- rev(sort(list.files(runs, pattern="^run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$"))); newer <- newer[newer > id]
      newer <- Filter(\(n) { mm <- tryCatch(load(n), error=function(e) NULL); !is.null(mm) && usable(mm) && !isTRUE(mm$rehearsal) }, newer)
      if (length(newer)) message("WARNING: ", collection, " latest.txt names ", id, " but newer complete run(s) exist (", paste(newer, collapse=", "),
                                 "); using latest.txt. Pass --", collection, "-run-id to choose explicitly.")
      return(list(id=id, dir=file.path(runs,id), manifest=man, source="latest.txt"))
    }
    message(collection,": latest.txt names ",id," which is missing, incomplete or a rehearsal; using the newest complete run")
  }
  ids <- rev(sort(list.files(runs, pattern="^run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$")))
  for (id in ids) { man <- tryCatch(load(id), error=function(e) NULL)   # a directory without a manifest (a failed write) is skipped, not fatal
    if (!is.null(man) && usable(man) && !isTRUE(man$rehearsal)) return(list(id=id, dir=file.path(runs,id), manifest=man, source="newest complete run")) }
  stop("No complete non-rehearsal ",collection," run in ",runs)
}
verified_file <- function(run, name) {
  sums <- readLines(file.path(run$dir,"SHA256SUMS")); want <- sub(" .*","",sums[sub("^[0-9a-f]+ ","",sums)==name])
  path <- file.path(run$dir,name)
  if (length(want)!=1L || !identical(sha256_file(path), want)) stop("SHA-256 check failed for ",path)
  path
}


# A collection's canonical BUILD: an explicit id, else the build= named in work/latest.txt (written only after a real release).
# Returns list(id, dir, manifest, source). Downstream builders read chart data from it with verified_build_file().
upstream_build <- function(collection, explicit = NULL) {
  builds <- file.path("collections", collection, "work/builds")
  id <- explicit
  source <- "argument"
  if (is.null(id)) {
    lt <- file.path("collections", collection, "work/latest.txt")
    if (!file.exists(lt)) stop(collection, ": no work/latest.txt; pass --", collection, "-build-id")
    txt <- paste(readLines(lt, warn = FALSE), collapse = " ")
    m <- regmatches(txt, regexpr("\\bbuild=build-[^ ]+", txt))
    if (!length(m)) stop(collection, ": work/latest.txt names no build; pass --", collection, "-build-id")
    id <- sub("^build=", "", m); source <- "latest.txt"
  }
  if (!grepl("^build-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}$", id)) stop("Invalid ", collection, " build id: ", id)
  f <- file.path(builds, id, "manifest.json"); if (!file.exists(f)) stop(collection, " build not found: ", id)
  list(id = id, dir = file.path(builds, id), manifest = jsonlite::fromJSON(f, simplifyVector = FALSE), source = source)
}
verified_build_file <- function(build, name) {
  sums <- readLines(file.path(build$dir, "SHA256SUMS")); hit <- sums[sub("^[^ ]+ +", "", sums) == name]
  if (length(hit) != 1) stop(name, " is not listed in ", build$id, "/SHA256SUMS")
  p <- file.path(build$dir, name)
  if (!identical(sha256_file(p), sub(" .*", "", hit))) stop("Hash mismatch for ", p)
  p
}
