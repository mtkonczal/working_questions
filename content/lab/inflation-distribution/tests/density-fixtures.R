# Numerical reference for the page's density: R owns the estimator. Usage: Rscript density-fixtures.R OUT.json
# Equal weights: stats::density with bw.nrd0. Spending weights: stats::density(weights=) with the page's weighted
# bandwidth rule written out independently here (Silverman: 0.9 * min(sd_w, IQR_w/1.34) * n_eff^(-1/5)).
suppressPackageStartupMessages(library(jsonlite))
bw_weighted <- function(x, w) {
  o <- order(x); x <- x[o]; w <- w[o]; sw2 <- sum(w^2); neff <- 1 / sw2
  m <- sum(w * x); sd_w <- sqrt(sum(w * (x - m)^2) / (1 - sw2))
  cum <- cumsum(w) - w / 2                                   # weighted quartiles: linear between cumulative-weight midpoints, clamped
  q <- function(p) approx(cum, x, xout = p, rule = 2)$y
  lo <- min(sd_w, (q(.75) - q(.25)) / 1.34); if (lo == 0) lo <- sd_w
  0.9 * lo * neff^(-0.2)
}
sets <- list(
  regular = list(x = c(-.12,-.03,-.015,0,.01,.02,.03,.041,.08,.14), w = c(.02,.05,.1,.1,.2,.15,.1,.1,.1,.08)),
  heavy   = list(x = c(-.4,0,.001,.02,.05,.1,.9), w = c(.01,.3,.2,.2,.15,.1,.04)),
  ties    = list(x = c(0,0,0,.02,.02,.04,.08,.08), w = c(.1,.1,.2,.1,.2,.1,.1,.1)),
  many    = list(x = round(sin(1:120) * .06 + (1:120) * .0004, 6), w = { v <- 1 + (1:120 %% 7); v / sum(v) }))
cases <- list()
for (nm in names(sets)) for (mode in c('count', 'spend')) {
  x <- sets[[nm]]$x; n <- length(x); w <- if (mode == 'count') rep(1 / n, n) else sets[[nm]]$w / sum(sets[[nm]]$w)
  bw <- if (mode == 'count') bw.nrd0(x) else bw_weighted(x, w)
  d <- density(x, weights = w, bw = bw, from = -.10, to = .20, n = 512, old.coords = FALSE)
  cases[[length(cases) + 1]] <- list(name = nm, mode = mode, values = x, weights = w, bw = bw, x = d$x, y = d$y)
}
write_json(list(r_version = as.character(getRversion()), stats_version = as.character(packageVersion('stats')), cases = cases), commandArgs(TRUE)[1], digits = NA, auto_unbox = TRUE, pretty = FALSE)
