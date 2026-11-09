# Shared, offline chart-placement resolution. ONE implementation of headline and window resolution,
# used by preview.R (legacy edition-only page) and resolve.R (editor thumbnails, preview and publish).
# Nothing here fetches data, recalculates a series, or modifies a build: it only edits a COPY of a saved spec.

# Use the registry's survey inputs and adjustment status for reader-facing credits.
# Keep the methodological caption in the frozen spec for reproducibility.
jobs_credit <- function(chart, fallback) {
  families <- unique(vapply(chart$series, function(series) {
    if (!is.null(series$family)) return(toupper(series$family))
    if (grepl("^CE[SU]", series$id)) return("CES")
    if (grepl("^LN[SU]", series$id)) return("CPS")
    ""
  }, character(1)))
  adjustment <- c(SA = "seasonally adjusted", NSA = "not seasonally adjusted")[chart$seasonal]
  if (!length(families) || any(!nzchar(families)) || length(adjustment) != 1L || is.na(adjustment)) {
    return(sub(", Economic Security Project", "", fallback, fixed = TRUE))
  }
  paste0("BLS ", paste(families, collapse = " and "), ", ", adjustment, ". Mike Konczal.")
}

# Release headline replaces the title (the neutral title moves into the subtitle); explicit title/subtitle win.
apply_edition_item <- function(sp, item) {
  if (is.null(item)) return(sp)
  neutral <- sp$title
  if (!is.null(item$headline)) { sp$title <- item$headline; sp$subtitle <- paste0(neutral, ". ", sp$subtitle) }
  if (!is.null(item$title)) sp$title <- item$title
  if (!is.null(item$subtitle)) sp$subtitle <- item$subtitle
  if (!is.null(item$caption)) sp$caption <- item$caption
  sp
}

# Window ids a spec offers. Charts without a time axis (or without spec$windows) offer none.
spec_windows <- function(sp) vapply(sp$windows %||% list(), \(w) w$id, character(1))

# Display preference only: sets which window the reader's control starts on. Data are untouched.
# Returns list(spec, ok, reason). An id the spec does not offer is reported, never silently ignored.
apply_window <- function(sp, window) {
  if (is.null(window) || !nzchar(window)) return(list(spec = sp, ok = TRUE, reason = NULL))
  offered <- spec_windows(sp)
  if (!window %in% offered) return(list(spec = sp, ok = FALSE,
    reason = if (length(offered)) paste0("Window '", window, "' is not offered by this chart. Available: ", paste(offered, collapse = ", "), ".")
             else "This chart has no date windows."))
  sp$default_window <- window
  list(spec = sp, ok = TRUE, reason = NULL)
}
