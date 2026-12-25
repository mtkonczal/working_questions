# GDP release runbook

Run everything from the `working_questions` root. **Start every refresh by hand. There is no scheduled job.**
No credentials are needed: refresh reads three public BEA flat files. Build, preview and editing work offline from a saved run.

GDP is **quarterly**. A quarter is keyed by its last month: 2026 Q3 is `2026-09`, the same key the site uses for an edition
(`releases/gdp/2026-09/`). Chart text names quarters in words ("Quarterly through 2026 Q3").

## The split

| Step | Script | Network | Output |
|---|---|---|---|
| Refresh | `collections/gdp/scripts/refresh.R --reference-month YYYY-MM --estimate advance\|second\|third` | yes (BEA flat files) | new immutable run in `collections/gdp/data/runs/<run-id>/` |
| Build | `collections/gdp/scripts/build.R --run-id <run-id>` | no | new immutable build in `collections/gdp/work/builds/<build-id>/`, including `report.md` |
| Preview | `collections/gdp/scripts/preview.sh` | no | `collections/gdp/work/preview/index.html` (briefing) and `library.html` (All GDP graphics) |
| Edit | `python3 -m editor --open gdp` | no | `content/releases/gdp/story.md` |
| Rollover | `python3 -m editor rollover --page gdp` | no | new edition: the standing writeup is archived and carried forward whole, to be updated |
| Publish text | `python3 -m editor publish-text --page gdp` | no | the updated `story.md` over the published quarter; refuses text left unchanged from an earlier release |
| Publish | the editor's Publish button | no | `public/releases/gdp/<YYYY-MM>/` and the frozen edition `content/releases/gdp/<YYYY-MM>/` |

## Release day, one command

**Use `scripts/release.sh gdp <period>` and the `release` skill.** It publishes, updates the text and pushes. The per-collection script below only refreshes, builds and previews.

```sh
collections/gdp/scripts/release.sh 2026-09 advance                  # 2026 Q3, advance estimate (late October)
collections/gdp/scripts/release.sh 2026-09 advance --rehearsal      # practice pull: can be previewed, never published
```

It runs refresh, build, rollover, preview in order, times each step, writes a log under `collections/gdp/work/release_logs/` and records
the IDs in `collections/gdp/work/latest.txt`. The reference month is the LAST month of the quarter (03, 06, 09, 12); refresh stops on any other.

## The estimate, and one edition per quarter

BEA publishes each quarter's GDP three times (advance, second, third) and revises it again in the annual update. **The flat file does not say
which estimate it holds**, so `--estimate` is required: the run records it in `manifest.json` and the build names it in every chart caption
("latest is the advance estimate"). The first run, `run-20261111T143700Z-a0bc`, is the **advance** estimate of 2026 Q3 (BEA, 2026-10-29).

**The second and third estimates republish the SAME edition, `2026-09`.** Run `collections/gdp/scripts/release.sh 2026-09 second`; the editor
adopts the newest build for that quarter, and Publish overwrites `releases/gdp/2026-09/` (a republished month overwrites that month only; an
older quarter is never touched). The caption then says "second estimate". There is no separate edition per estimate. The edition's frozen
copy under `content/releases/gdp/2026-09/` is overwritten the same way, so git history is the record of the advance version.
Scheduled dates for 2026 Q3, from the saved release calendar (`public/calendar/assets/calendar.json`): second estimate 2026-11-25, third estimate 2026-12-23.

## What refresh saves

- `raw/SeriesRegister.txt`, `raw/TablesRegister.txt`, `raw/nipadataQ.txt`, exactly as downloaded from
  `https://apps.bea.gov/national/Release/TXT/`. BEA overwrites these files in place with no vintage in the name, so the run's copy is the vintage.
- `gdp_tables.csv.gz`: one row per table line and quarter for Tables 1.1.2, 1.1.6, 1.4.1 and 1.4.3. Refresh rebuilds it from the raw bytes
  and compares before the run is moved into place.
- `manifest.json`: URLs, sizes, sha256 and md5 of each download, the latest period in the file, the estimate, and for each of the 11
  configured inputs whether it carries the reference quarter. `status` is `complete` only if all do; otherwise `stale`, which the editor will not publish.
- `SHA256SUMS`. The run directory is read-only once written. Runs are never overwritten; a failed refresh leaves nothing behind.

## What the build does

- Resolves every series in `config.yml` by table, `SeriesCode` and `LineNo`, and stops if the code is not on that line, if BEA changed its
  label or metric, if a value is missing, or if a quarter is skipped (every lag in the source is positional; the check steps by three months).
- Uses data through the reference quarter only, so a run pulled after a later release still builds the quarter it was asked for.
- A calendar-year baseline whose year is not complete in the run stops that chart (PENDING) instead of compounding a partial year.
- Writes `charts/<id>/{spec.json, data.csv, metadata.json}` for the four migrated figures.

## Quarter labels

The shared renderer formats every date as a month, and its spec has no quarter option, so the axis reads "Sep 2026" for 2026 Q3. The renderer
is not changed here. Every caption says "Quarterly through 2026 Q3; latest is the advance estimate", generated from the data; window buttons
count quarters ("4 Quarters", "8 Quarters").

## Charts

| seq | Chart | Status |
|---|---|---|
| 1 | `gdp-growth-overview` | migrated |
| 2 | `gdp-yoy-growth` | migrated |
| 3 | `gdp-contributions` | migrated |
| 4 | `gdp-investment-components` | migrated |
| 5 | `gdp-growth-by-component` | held (four bars mislabelled in the source; labels not fixed) |
| 6 | `gdp-durable-goods-price-quantity` | held (scatter/path chart type) |

Definitions, series and the source line for each are in `INVENTORY.md`; choices and open questions are in `DECISIONS.md`.

## Tests

```sh
Rscript collections/gdp/tests/run_tests.R
```

Offline. Covers the rules (quarter dating, contiguity at three-month spacing, selection by table, code and line, baselines, four-quarter
growth, generated quarter wording, pending for a quarter the data do not reach), the INVENTORY.md fixtures, and parity with the verbatim
source assignments in `support/legacy_snapshot/`. The fixture block uses a saved run holding the 2026-10-29 file, else the read-only
reference vintage in `BEA-PCE-Inflation-Analysis/data/`, else skips. The saved-run and parity blocks skip when no run or no `tidyusmacro` is present.

## If something fails

- **Refresh stops with "--estimate ... is required"**: say which release the file holds. If unsure, check BEA's release for the quarter.
- **Refresh stops with "is labelled ... expected ..." or "is not on line ..."**: BEA renamed or moved a line. Check the series in
  `raw/SeriesRegister.txt`, update `config.yml`, and note it in `DECISIONS.md`. Nothing was saved.
- **"quarterly dates are not contiguous"**: a series skipped a quarter. Do not work around it; the positional lags would be wrong.
- **Status `stale`**: BEA has not published the reference quarter yet.
- **`gdp-growth-overview` PENDING with "Baseline ... is incomplete"**: the run does not hold a full calendar year of a hard-coded baseline.
