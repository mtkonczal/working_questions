# JOLTS release runbook

Run everything from the `working_questions` root. **Start every refresh by hand. There is no scheduled job.**
`BLS_KEY` must be available for refresh only (environment or `~/.Renviron`; it is read with `Sys.getenv`, never printed and never written to
a run). Build, preview and editing work offline from a saved run.

## The split

| Step | Script | Network | Output |
|---|---|---|---|
| Refresh | `collections/jolts/scripts/refresh.R --reference-month YYYY-MM` | yes (BLS API v2) | new immutable run in `collections/jolts/data/runs/<run-id>/` |
| Build | `collections/jolts/scripts/build.R --run-id <run-id>` | no | new immutable build in `collections/jolts/work/builds/<build-id>/`, including `report.md` |
| Preview | `collections/jolts/scripts/preview.sh` | no | `collections/jolts/work/preview/index.html` (briefing) and `library.html` (All JOLTS graphics) |
| Edit | `python3 -m editor --open jolts` | no | `content/releases/jolts/story.md` |
| Rollover | `python3 -m editor rollover --page jolts` | no | new edition: the standing writeup is archived and carried forward whole, to be updated |
| Publish | the editor's Publish button | no | `public/releases/jolts/<YYYY-MM>/` and the frozen edition `content/releases/jolts/<YYYY-MM>/` |

## Release day, one command

**Use `scripts/release.sh jolts <period>` and the `release` skill.** It publishes, updates the text and pushes. The per-collection script below only refreshes, builds and previews.

```sh
collections/jolts/scripts/release.sh 2026-10                # October data (published in early December)
collections/jolts/scripts/release.sh 2026-09 --rehearsal    # practice pull: can be previewed, never published
```

It runs refresh, build, rollover, preview in order, times each step, writes a log under `collections/jolts/work/release_logs/` and records
the IDs in `collections/jolts/work/latest.txt`. Reference month = the DATA month JOLTS covers, not the release month.

**First run (November 11, 2026):** `run-20261111T053402Z-b5e4`, reference 2026-09, status complete: 17 series in 2 API queries, 4 s.

## What refresh pulls and saves

- 17 series, pinned by ID in `config.yml`: the total private hires, quits and job openings rates; the total nonfarm job openings level;
  the job openings rate for eleven industries; and from the CPS the unemployment rate (`LNS14000000`) and unemployment level
  (`LNS13000000`). History from 2000 (JOLTS begins December 2000). The API allows 50 series and 20 years per request, so two requests.
- `raw/q01_2000-2019.json`, `raw/q02_2020-<year>.json`: the API responses exactly as received.
- `series_long.csv`: one row per series and month, with BLS's raw value text, the numeric value and footnote codes (`P` = preliminary).
  Refresh rebuilds it from the raw responses and compares before the run is moved into place; the build repeats that check.
- `manifest.json`: the latest JOLTS month, the CPS vintage (its latest month), how many series have a value for October 2025, the
  preliminary months, coverage per series, the checks, and the catalog titles BLS returned. `status` is `complete` only when no series
  has an error; otherwise `stale`, which the editor will not publish.
- `SHA256SUMS`. The run directory is read-only once written. Runs are never overwritten; a failed refresh leaves nothing behind.

## Timing against the jobs report

CPS runs about a month ahead of JOLTS. A run taken on JOLTS day already holds the next month's unemployment figures. The build uses
JOLTS through the reference month and CPS through at most one month later (`cps_months_ahead` in `config.yml`): the unemployed line on
`jolts-openings-vs-unemployed` can run one month past openings, as in the source chart; every other chart joins unemployment onto JOLTS months.

## Known gap

There was no October 2025 household survey, so the unemployment rate and level have no value for 2025-10 (`known_gaps.cps`). The data
stay missing: `data.csv` has no value for that month, nothing is interpolated and the month is not dropped. For display, the two charts
that use unemployment draw the line straight across that one month (`display.bridge_dates`, the same rule as the jobs page) and the
caption names the missing month. Any other missing month, in any series, stops the build. JOLTS itself has October 2025 for all 15
pinned series.

## Charts

| seq | Chart | Status |
|---|---|---|
| 1 | `jolts-three-measures` | migrated |
| 2 | `jolts-openings-vs-unemployed` | migrated |
| 3 | `jolts-three-measures-2017` | migrated |
| 4 | `jolts-three-measures-2017-18` | migrated |
| 5 | `jolts-openings-by-industry` | migrated |
| 6 | `jolts-beveridge-curve` | held (no scatter or path chart type) |
| 7 | `jolts-quits-beveridge` | held (same) |
| 8 | `jolts-matching-efficiency` | migrated |
| 9 | `jolts-pc-quits` | held (scatter; needs core CPI) |
| 10 | `jolts-pc-vu` | held (scatter; needs core CPI) |
| 11 | `jolts-pc-core-pce-quits` | held (scatter; needs core PCE and payrolls) |

Definitions, series and the source line for each are in `INVENTORY.md`; choices and open questions are in `DECISIONS.md`.

## Tests

```sh
Rscript collections/jolts/tests/run_tests.R
```

Offline. Covers the rules (API limits, the October 2025 gap, structural failures, baselines, the 4.1% guard, pending for a month the data
do not reach) and parity with the verbatim source functions in `support/legacy_snapshot/` evaluated on the saved run. The saved-run and
parity blocks skip when no run is present.

## If something fails

- **"BLS_KEY is not set"**: add it to `~/.Renviron` or the environment. Do not put it in this repository.
- **Refresh stops with "Query ... failed"**: the API was unreachable or over its daily limit. Nothing was saved; run it again.
- **Status `stale` with a `stale` finding**: BLS has not published the reference month for that series yet.
- **"Months with no value that are not known gaps"**: a series is missing a month. Confirm on bls.gov that BLS did not publish it before
  adding it to `known_gaps`; note it in `DECISIONS.md`.
- **`jolts-three-measures-2017-18` is PENDING with "Unemployment check failed"**: a CPS revision moved the July 2017 to June 2018 average
  unemployment rate more than 0.1 point from 4.1%. The window is editorial; ask Mike before changing it.
