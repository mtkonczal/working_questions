# PCE release runbook

Run everything from the `working_questions` root. **Start every refresh by hand. There is no scheduled job.**
No credentials are needed: refresh reads three public BEA flat files. Build, preview and editing work offline from a saved run.

## The split

| Step | Script | Network | Output |
|---|---|---|---|
| Refresh | `collections/pce/scripts/refresh.R --reference-month YYYY-MM` | yes (BEA flat files) | new immutable run in `collections/pce/data/runs/<run-id>/` |
| Build | `collections/pce/scripts/build.R --run-id <run-id>` | no | new immutable build in `collections/pce/work/builds/<build-id>/`, including `report.md` and `contribution_table.csv` |
| Preview | `collections/pce/scripts/preview.sh` | no | `collections/pce/work/preview/index.html` (briefing) and `library.html` (All PCE graphics) |
| Edit | `python3 -m editor --open pce` | no | `content/releases/pce/story.md` |
| Rollover | `python3 -m editor rollover --page pce` | no | new edition: the standing writeup is archived and carried forward whole, to be updated |
| Publish | the editor's Publish button | no | `public/releases/pce/<YYYY-MM>/` and the frozen edition `content/releases/pce/<YYYY-MM>/` |

## Release day, one command

**Use `scripts/release.sh pce <period>` and the `release` skill.** It publishes, updates the text and pushes. The per-collection script below only refreshes, builds and previews.

```sh
collections/pce/scripts/release.sh 2026-10                # October data
collections/pce/scripts/release.sh 2026-09 --rehearsal    # practice pull: can be previewed, never published
```

It runs refresh, build, rollover, preview in order, times each step, writes a log under `collections/pce/work/release_logs/` and records
the IDs in `collections/pce/work/latest.txt`. Reference month = the DATA month (the Personal Income and Outlays month, not the release date).

**First run (November 11, 2026):** `run-20261111T052234Z-b2e7`, reference 2026-09, status complete. Download 1 s, offline replay proof 3 s,
build about 3 s. Its `nipadataM.txt` is byte-identical (md5 `cb02b5ff...`) to the vintage the source repo saved on October 29, 2026.

## What refresh saves

- `raw/SeriesRegister.txt`, `raw/TablesRegister.txt`, `raw/nipadataM.txt`, exactly as downloaded from
  `https://apps.bea.gov/national/Release/TXT/`. BEA overwrites these files in place with no vintage in the name, so the run's copy is the vintage.
- `pce_tables.csv.gz`: one row per table line and month for Tables 2.4.4U (prices), 2.4.5U (nominal) and 2.8.6 (real). Refresh rebuilds it
  from the raw bytes and compares before the run is moved into place.
- `manifest.json`: URLs, sizes, sha256 and md5 of each download, the latest period in the file, table titles, and for each of the 27
  configured inputs whether it carries the reference month. `status` is `complete` only if all of them do; otherwise `stale`, which the
  editor will not publish.
- `SHA256SUMS`. The run directory is read-only once written. Runs are never overwritten; a failed refresh leaves nothing behind.

## What the build does

- Resolves every series in `config.yml` by table, `SeriesCode` and `LineNo`, and stops if the code is not on that line, if BEA changed its
  label, if a value is missing, or if a month is skipped (every lag in the source is positional).
- Uses data through the reference month only, so a run pulled after a later release still builds the month it was asked for.
- Writes `charts/<id>/{spec.json, data.csv, metadata.json}` for the eight migrated figures (including the two contribution tables, which use the shared renderer's `table` type). `metadata.json` lists the months each outlier
  filter removed.
- Writes `contribution_table.csv`: the contribution table's numbers (fractions; multiply by 100), both window variants.
- A figure whose inputs do not reach the reference month is PENDING with the reason, never built from older data.

## Charts

| seq | Chart | Status |
|---|---|---|
| 1 | `pce-contribution-table` | migrated (table; also `contribution_table.csv`) |
| 2 | `pce-contribution-table-12m` | migrated (table) |
| 3 | `pce-three-categories` | migrated |
| 4 | `pce-core-monthly` | migrated |
| 5 | `pce-core-momentum` | migrated |
| 6 | `pce-nhs-momentum` | migrated |
| 7 | `pce-market-services-momentum` | held (not in the monthly run script) |
| 8 | `pce-real-spending` | migrated |
| 9 | `pce-real-spending-categories` | migrated |
| 10 | `pce-cyclical` | held (unfinished replication) |

Definitions, series and the source line for each are in `INVENTORY.md`; choices and open questions are in `DECISIONS.md`.

## Tests

```sh
Rscript collections/pce/tests/run_tests.R
```

Offline. Covers the rules (contiguous months, selection by code and line, weights, annualization, pending for a month the data do not
reach), the INVENTORY.md fixtures on the October 29 vintage, and parity with the verbatim source scripts in `support/legacy_snapshot/`
evaluated on `tidyusmacro::getPCEInflation` output from the saved run. The parity layers skip when no saved run or no `tidyusmacro` is present.

## If something fails

- **Refresh stops with "is labelled ... expected ..." or "is not on line ..."**: BEA renamed or moved a line. Check the series in
  `raw/SeriesRegister.txt`, update `config.yml`, and note it in `DECISIONS.md`. Nothing was saved.
- **"monthly dates are not contiguous"**: a series skipped a month. Do not work around it; the positional lags would be wrong.
- **Status `stale`**: BEA has not published the reference month yet. Check the release schedule and refresh again later.
- **"Could not identify the chained-dollar base year"**: a comprehensive update changed the base year or real and nominal no longer agree
  in exactly one full year. Read the Table 2.8.6 notes before changing anything.


## Inflation distribution Lab artifact

After a successful collection build, `release.sh` automatically runs the inflation Lab's offline exporter using this refresh's exact run ID and the other measure's last-good recorded run. It never downloads again or publishes the website. A separate **LAB UPDATE FAILED** message and nonzero final exit report an export failure while preserving the previous good Lab artifact; the briefing workflow continues. The initial two-run export must exist first.

To retry only the offline Lab step, use the actual run ID from the release log:

    Rscript content/lab/inflation-distribution/scripts/update.R --collection pce --run-id <run-id>

The exporter verifies saved-run hashes, freezes the approved baskets (140 CPI SA series and 126 PCE unique price series), uses exact calendar denominators and no interpolation, and flags whole unavailable slices instead of dropping expected categories. Artifact update is separate from publication:

    python3 -m editor lab publish inflation-distribution

See `content/lab/inflation-distribution/README.md` and its data provenance for reproduction and the documented corrections to the legacy app.
