write_sums <- function(dir) {
  files <- setdiff(list.files(dir, recursive = TRUE), "SHA256SUMS")
  hashes <- vapply(file.path(dir, files), sha256_file, character(1))
  writeLines(paste(hashes, files), file.path(dir, "SHA256SUMS"))
}

verify_sums <- function(dir) {
  files <- setdiff(list.files(dir, recursive = TRUE), "SHA256SUMS")
  hashes <- vapply(file.path(dir, files), sha256_file, character(1))
  expected <- paste(hashes, files)
  if (!length(files) || !identical(expected, readLines(file.path(dir, "SHA256SUMS"))))
    stop("Input file inventory or checksums do not match: ", dir)
}
