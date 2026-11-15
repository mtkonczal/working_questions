# Inflation across price categories: provenance and decisions

Approved 2026-11-14. The old application is an approximate baseline containing demonstrated bugs. This implementation uses published source index ratios, not parity with its erroneous outputs. No interpolation is permitted.

## Frozen membership and mappings

Original membership files copied byte-for-byte from `mtkonczal/BLS-CPI-Inflation-Analysis`, commit `d274376e4885ae81d4df994d9ebeac0e505fe24a`, `weights/most_prices.csv` and `weights/pce_items_lowest.csv`. Their working-tree copies were unmodified at capture. SHA256SUMS freezes these and the audited mapping tables. Changing membership or identifiers requires a documented review; the exporter stops if the current run's exact original selection differs.

The original CPI selection `lowest == 1` has 179 names, of which 140 map to unique seasonally adjusted monthly series. The approved analytical basket is those **140 unique matched series**, with equal weight. The 39 structurally unmatched names are recorded separately in each artifact's metadata. They are not counted as missing observations or trimmed observations. Exact original predicates (`seasonal == S`, non-M13, name membership) were applied to saved data. Every selected series is area 0000 (US city average), regular periodicity R. The exporter also verifies those identities against the run's frozen `cu.series`; geography is an observed property of the selection, not inferred from relative-importance coverage.

The original PCE Level 4 list has 131 names, 126 matched labels and 129 table appearances in U20404 (BEA table 2.4.4U, price indexes). The approved analytical basket is **126 unique series codes**, with equal weight. Three labels appear twice with the same code: Child care DCHCRG (lines 316/397), Religious organizations' services to households DRELRG (325/364), Foundations and grantmaking and giving services to households DGIVRG (326/365). The exporter requires identical published values by code/month across table appearances before collapsing them. Five original labels are structurally unmatched: Women's and girls' clothing (10); Men's and boys' clothing (11); Children's and infants' clothing (12); Nonprofit hospitals services to households; Nonprofit nursing homes services to households. They are recorded as structural exclusions, not replaced with similarly named series.

The source mapping audit is reproducible from `support/` and the two saved runs: CPI `run-20261110T000531Z-b23d`, PCE `run-20261111T052234Z-b2e7`, both reference September 2026. Later updates revalidate the complete frozen mapping and all source file hashes.

## Calculations and demonstrated bug fixes

For horizons 1, 3, 6 and 12 months, use exact calendar endpoints and `(index_t / index_(t-k))^(12/k) - 1`. Shorter horizons are annualized, 12 months is actual change. Values are full-precision decimal fractions; percentage display does not round calculation inputs. No household or expenditure weighting is applied. No inflation adjustment/deflator is applied to these index growth rates.

The old PCE producer used lag 3 for its nominal 6- and 12-month columns. Those denominators are corrected to 6 and 12. Repeated table appearances previously also corrupted positional lags and double-weighted selected series. Both defects are corrected. CPI and PCE are matched to exact calendar months, never row positions across a hole. This can differ from legacy results even for other horizons.

CPI reads `value`, never `value_interp`; no omitted row or NA is filled. A missing, nonpositive or nonfinite endpoint for any expected category makes the entire date/window unavailable for a density. Other categories' rates remain in the audit data but are never estimated as a partial basket. Historical category inception is handled by the same explicit unavailable-slice rule, not a changing basket. Histories begin January 2011 (CPI) and January 1970 (PCE), preserving earlier source values solely for denominators. Each measure is capped at its own source run reference month. Retrieval date and observation month are independently recorded for CPI and PCE.

Tail exclusion uses unweighted R type-7 quantiles within each valid slice, inclusive lower/upper cutoffs, before smoothing. Ties can make actual exclusion differ from the requested percentage. Settings 0 through 50 percent per tail remain supported; fewer than two retained values or no spread yields a labeled unavailable density. Missing observations are never counted as tail exclusions.

Density uses R 4.4+ `stats::density`, bandwidth `nrd0`, adjust 1, n 512, ext 4, `old.coords=FALSE`, all seven original kernels. Browser linear binning/direct circular correlation is numerically checked against R density fixtures. Estimation uses the common range of retained observations across active valid, nonduplicate comparisons, matching ggplot's common x scale; the displayed axis adds padding and zero. Density remains per unit of decimal inflation rate while x tick labels format those rates as percentages. No density-height interpretation as a percentage or count is warranted.

The old app's crossed third-comparison duplicate checks are corrected. Identical enabled month/window selections are drawn once, with an explicit message. Unsupported dates are preserved on measure/window changes and marked unavailable, with an explicit supported-date action. No silent date substitution occurs.

## Reproduction and monthly updates

Run from the repository root. Initial export:

    Rscript content/lab/inflation-distribution/scripts/update.R --cpi-run run-20261110T000531Z-b23d --pce-run run-20261111T052234Z-b2e7

After either collection build, its release script automatically exports offline using that run and the other measure's last-good recorded run. Failed exports return nonzero, report a separate Lab failure, and preserve the last-good content-addressed artifact pointer. They do not publish the website. Build/refresh runs stay under the existing collections architecture. No new downloader or generic tracking framework is used.

    python3 -m editor lab publish inflation-distribution
    python3 -m http.server 8766 --bind 127.0.0.1 --directory public

The existing publisher creates a local dated snapshot. Same-day publication replaces that day's Lab snapshot; each artifact independently records both exact source run IDs. Published Lab content/data are frozen, while shared theme and vendored library styling/runtime follow the existing website contract. No external deployment is performed.
