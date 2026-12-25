# ECI release runbook

Run everything from the `working_questions` root. **Start every refresh by hand. There is no scheduled job.**
`BLS_KEY` must be available for refresh only (environment or `~/.Renviron`; read with `Sys.getenv`, never printed, never written to a run).
Build, preview and editing work offline from a saved run.

The ECI is **quarterly**, released once per quarter with no later estimates. A quarter is keyed by its last month: 2026 Q3 is `2026-09`, the
edition key (`releases/eci/2026-09/`). Chart text names quarters in words ("Quarterly through 2026 Q3").

## The split

| Step | Script | Network | Output |
|---|---|---|---|
| Refresh | `collections/eci/scripts/refresh.R --reference-month YYYY-MM` | yes (BLS API v2) | new immutable run in `collections/eci/data/runs/<run-id>/` |
| Build | `collections/eci/scripts/build.R --run-id <run-id>` | no | new immutable build in `collections/eci/work/builds/<build-id>/`, including `report.md` |
| Preview | `collections/eci/scripts/preview.sh` | no | `collections/eci/work/preview/index.html` (briefing) and `library.html` (All ECI graphics) |
| Edit | `python3 -m editor --open eci` | no | `content/releases/eci/story.md` |
| Rollover | `python3 -m editor rollover --page eci` | no | new edition: the standing writeup is archived and carried forward whole, to be updated |
| Publish | the editor's Publish button | no | `public/releases/eci/<YYYY-MM>/` and the frozen edition `content/releases/eci/<YYYY-MM>/` |

## Release day, one command

**Use `scripts/release.sh eci <period>` and the `release` skill.** It publishes, updates the text and pushes. The per-collection script below only refreshes, builds and previews.

```sh
collections/eci/scripts/release.sh 2026-09                  # 2026 Q3 (published 2026-10-30)
collections/eci/scripts/release.sh 2026-09 --rehearsal      # practice pull: can be previewed, never published
```

It runs refresh, build, rollover, preview in order, times each step, writes a log under `collections/eci/work/release_logs/` and records the IDs in
`collections/eci/work/latest.txt`. The reference month is the LAST month of the quarter (03, 06, 09, 12); refresh stops on any other.
The next release, 2026 Q4, is expected in late January or early February 2027 (check the BLS calendar).

## What refresh pulls and saves

- 11 series pinned by ID in `config.yml`: ten ECI series (the four seasonally adjusted 3-month measures, the SA private wage index, the NSA
  incentive-excluded 3-month series, the NSA union and nonunion 12-month series, and the NSA health insurance and wage 12-month series) and CPI-U
  (`CUSR0000SA0`, monthly). History from 1999. Two API requests (the API allows 50 series and 20 years per request).
- `raw/q01_*.json`, `raw/q02_*.json`: the API responses exactly as received. `series_long.csv`: one row per series and period, BLS's raw value text,
  the numeric value and footnote codes; quarterly rows are dated by the last month of the quarter. Annual rows (Q05, M13) are dropped and counted in
  the manifest. Refresh rebuilds the table from the raw responses and compares before the run is moved into place; the build repeats that check.
- `manifest.json`: the latest ECI quarter, the latest CPI-U month, the first observation of each series (the X-13 dating condition), coverage, the
  checks, and the catalog titles BLS returned (it returned none for these series). `status` is `complete` only when no series has an error; otherwise
  `stale`, which the editor will not publish.
- `SHA256SUMS`. The run directory is read-only once written. Runs are never overwritten; a failed refresh leaves nothing behind.

The ci flat files and the CPI flat-file run were used once, on the first refresh, to check the API values (`scripts/verify_against_flatfiles.R`; results in
`DECISIONS.md`). That script downloads into a scratch folder outside the repository and reads `BLS_CONTACT_EMAIL`; no build or refresh needs it.

## What the build does

- Stops on any structural problem: an ECI series that skips a quarter (every lag is positional and the X-13 time series needs consecutive quarters),
  a duplicate period, an unparseable value, a CPI-U month missing outside `known_gaps` (October 2025 is the one known gap; it is not a quarter-end month).
- **Seasonal adjustment.** `eci-incentive-sa` runs R's `seasonal::seas()` (X-13ARIMA-SEATS, default specification) on the NSA incentive-excluded series,
  exactly as the source does, including the source's positional dating, which is right only if the first observation is a first-quarter value. The build
  **stops** (the chart is PENDING with the reason) unless the series starts in Q1, has no gaps or annual rows, and the shifted dates equal the rows' own
  dates. If the `seasonal` package or the X-13 binary is not installed it stops; no other adjustment is substituted. The package versions are recorded
  in the chart's `metadata.json`. X-13 re-estimates the factors on the whole series every run, so past adjusted values change between runs.
- Uses data through the reference quarter only, so a run pulled after a later release still builds the quarter it was asked for.
- Writes `charts/<id>/{spec.json, data.csv, metadata.json}` for the seven migrated figures.

## Quarter labels

The shared renderer formats every date as a month and its spec has no quarter option, so the axis reads "Sep 2026" for 2026 Q3. The renderer is not
changed. Every caption says "Quarterly through 2026 Q3", generated from the data; window buttons count quarters.

## Frozen history

`support/eci_long.csv` (SIC 3-month wage growth, 1980 to 2005, from https://www.bls.gov/eci/data.htm) is read by `eci-long-history`; it stores the
month after quarter end and is shifted back one month in code. `support/sic_eci_yoy_long.csv` is kept for the held scatter chart and already stores
quarter-end months. Both are byte copies of the source repo's files (hashes in `support/SHA256SUMS`); BLS no longer updates them.

## Charts

| seq | Chart | Status |
|---|---|---|
| 1 | `eci-four-measures` | migrated |
| 2 | `eci-incentive-sa` | migrated |
| 3 | `eci-long-history` | migrated |
| 4 | `eci-wages-vs-cpi-quarterly` | migrated |
| 5 | `eci-wages-vs-cpi-yoy` | migrated |
| 6 | `eci-union-yoy` | migrated |
| 7 | `eci-health-vs-wages` | migrated |
| 8 | `eci-health-share` | held (needs the ECEC survey) |
| 9 | `eci-unrate-cross` | held (scatter; unverified SIC/NAICS stitch) |

Definitions, series and the source line for each are in `INVENTORY.md`; choices and open questions are in `DECISIONS.md`.

## Tests

```sh
Rscript collections/eci/tests/run_tests.R
```

Offline. Covers the rules (quarterly dating, API limits, structural failures, annualization, the CPI calendar lag across October 2025, the frozen SIC
history, the X-13 dating guard, generated quarter wording, pending for a quarter the data do not reach), the fixtures (CPI-U values from the inventory,
the source's saved health-insurance and wage series, the 2026 Q3 union and nonunion values), and parity with the verbatim functions of
`support/legacy_snapshot/02_ECI_analysis.R` evaluated on the saved run. The saved-run and parity blocks skip when no run or no required package is present.

## If something fails

- **"BLS_KEY is not set"**: add it to `~/.Renviron` or the environment. Do not put it in this repository.
- **`eci-incentive-sa` PENDING with "X-13 dating condition failed"**: the series no longer starts in a first quarter, or a quarter is missing. Do not
  work around it; the source's date shift would label every adjusted value wrongly.
- **"Package 'seasonal' ... is not installed"**: install `seasonal` and `x13binary`; no substitute adjustment is allowed.
- **"... is not contiguous quarter by quarter"**: BLS skipped a quarter in a series. Confirm on bls.gov before adding it to `known_gaps`.
- **Status `stale` with a `stale` finding**: BLS has not published the reference quarter yet.
