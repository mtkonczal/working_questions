# Inflation across price categories: method and provenance

Method agreed 2026-11-14 (project spec: `distribution.md` in the repository root). Everything on the page is computed in the browser from `distribution.json`, which stores inputs only: an item dictionary, index levels exactly as published (CPI adjusted and unadjusted separately) and expenditure weights per item and month. Rates and every view are derived. Nothing is interpolated. The page was tested against an R reference implementation (`slice_reference` in `R/export.R`).

## Items

- **CPI.** US city average, regular monthly series. The basket is rebuilt each month from the published relative-importance weights. Leaves are the expenditure-class "item strata" (6-character `SE` codes) plus expenditure classes (4-character `SE` codes) that have no weighted stratum that month. Intermediate aggregates (5-character `SE` codes such as SEEEC) are dropped. Owners' equivalent rent uses the class SEHC instead of its single stratum SEHC01. Where published strata add to less than their class, the strata are kept and the shortfall is left uncovered. In this vintage 182 distinct items appear over time; leaf weights add to 95.7 to 99.0 percent of all items in every month with weights (uncovered remainder at most 4.3 percent).
- **PCE.** The 177 components of the Dallas Fed trimmed-mean PCE (`tidyusmacro::dallasTrimPCEcomponents`). Prices are BEA table 2.4.4U (U20404), matched on series code; nominal spending is table 2.4.5U (U20405), matched on line number. Code, line number and label were checked against the saved run for all 177. In September 2026 the 177 lines sum to 99.7 percent of total PCE; the difference is two lines outside the list, net foreign travel (line 333) and net expenditures abroad by US residents (line 145).

## Rates and weights

- Rate for a window of k months ending in month t: (index at t / index at t-k)^(12/k) - 1. Windows of 1, 3 and 6 months are annualized; 12 months is the actual change. Both endpoints must be published and positive.
- Weight: the item's expenditure share at the start of the window, renormalized over the items shown. PCE uses nominal spending at t-k as a share of total PCE (line 1). For CPI the weight dated month t is the base for month t's change, so the base weight for a k-month change ending in t is the weight dated t-k+1. This was decided by test: the weighted mean of item changes reproduced the All items change more closely with this dating than with the weight dated t-k, in every window (one-month mean absolute error 0.008 against 0.015 percentage points).
- CPI series: unadjusted for 12 months, as BLS publishes it. For 1, 3 and 6 months, seasonally adjusted where both endpoints are published, otherwise unadjusted.
- A slice is unavailable when the items with usable prices cover less than 90 percent of the base-period weight.
- When the base weight month has no published weights at all (CPI October and November 2025), the most recent earlier month with weights is used, never a later one. An item missing inside a month that otherwise has weights is excluded, not filled. The page states when a slice used an earlier weight month.
- Headline: the published All items index (CPI) or total PCE price index (line 1), not an average of the items.
- Weighted median: the first item, ordered by rate, whose cumulative weight reaches one half; no interpolation. Trimmed mean: a symmetric weighted trim of the chosen percentage of weight from each tail, cutting boundary items fractionally.
- Density: Gaussian kernel with the R `density` algorithm, weighted by the chosen weights; bandwidth by Silverman's rule using the weighted standard deviation, weighted quartiles and effective sample size when weighted by spending.

## Known limitations

- For windows shorter than 12 months, the weighted mean of annualized item rates is not the annualized headline; compounding dispersed monthly changes inflates it. The page reports the published headline instead.
- A few PCE months have extreme annualized one-month rates for net insurance price indexes (for example transportation insurance in February 1984). They are not removed.
- The trimmed mean here trims symmetrically. The Dallas Fed series trims 24 percent of weight from the bottom and 31 percent from the top of each month's one-month changes and compounds; computed that way on this basket it matches the published series with a mean absolute difference of 0.02 percentage points (largest monthly difference 0.12 points for the one-month rate, 0.05 for the 12-month compounded rate) over 1978 to 2026.
- CPI history starts in March 2012, the first month with published weights. PCE rates start in January 1977.

## Sources and runs

Source data are saved, hash-verified runs: BLS CPI flat files and BEA NIPA flat files, run IDs and retrieval times in `metadata.json`. The export is offline. The CPI run's manifest status is "stale" because a required release-table input (`effect_12m_nsa`) is missing; the exporter reads only `index_sa`, `index_nsa` and `weight_1m`, accepts the run for that reason alone, and records the tolerated input in `metadata.json`.

Reproduce from the repository root: `Rscript content/lab/inflation-distribution/scripts/update.R --cpi-run RUN --pce-run RUN`, then `python3 -m editor lab publish inflation-distribution`. Earlier versions of this piece used equal weights on a frozen list of 140 CPI and 126 PCE series; that method is retired. Its membership lists are kept unchanged under `support/legacy/` for the record and are not used.
