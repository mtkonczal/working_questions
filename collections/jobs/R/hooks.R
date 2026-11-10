# Jobs-only spec hooks, loaded by collections/_shared/R/story.R::load_hooks().
# These are the two edits the jobs resolver has always made to a COPY of a saved spec; nothing is recalculated.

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

# Reader-facing credit on the caption (resolver and "All graphics" page).
library_hook <- function(sp, chart) {
  sp$caption <- jobs_credit(chart, sp$caption)
  sp
}

# Resolver: the same credit, plus the "Since December 2024" window in front of the spec's own windows.
resolve_hook <- function(sp, chart) {
  sp <- library_hook(sp, chart)
  if (length(sp$windows)) {
    sp$windows <- c(list(list(id = "dec2024", label = "Since December 2024", start = "2024-12-01")), sp$windows)
  }
  sp
}
