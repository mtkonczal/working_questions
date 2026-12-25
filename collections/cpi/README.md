# CPI release runbook

Run everything from the `working_questions` root. **Start every refresh by hand. There is no scheduled job.**
`BLS_CONTACT_EMAIL` must be set in the environment for refresh only (BLS rejects flat-file downloads without a contact address; it is read from
the environment and never written to this repository). Build, review, preview and editing work offline from a saved run.

## The split

| Step | Script | Network | Output |
|---|---|---|---|
| Refresh | `collections/cpi/scripts/refresh.R` | yes (BLS flat files + release Tables 6 and 7) | new immutable run in `collections/cpi/data/runs/<run-id>/` |
| Build | `collections/cpi/scripts/build.R --run-id <run-id>` | no | new immutable build in `collections/cpi/work/builds/<build-id>/`, including `review.html` |
| Preview | `collections/cpi/scripts/preview.sh` | no | `collections/cpi/work/preview/index.html` (briefing) and `library.html` (All CPI graphics) |
| Edit | `Working Questions Editor.command cpi` | no | `content/releases/cpi/story.md` |
| Rollover | `python3 -m editor rollover --page cpi` | no | new edition: the standing writeup is archived and carried forward whole, to be updated |
| Publish | the editor's Publish button | no | `public/releases/cpi/<YYYY-MM>/` (reader pages) and the frozen edition `content/releases/cpi/<YYYY-MM>/`; a new month never touches an older one |

## Release day, one command

**Use `scripts/release.sh cpi <period>` and the `release` skill.** It publishes, updates the text and pushes. The per-collection script below only refreshes, builds and previews.

```sh
BLS_CONTACT_EMAIL=<address> collections/cpi/scripts/release.sh 2026-10          # October data, published Nov 10
BLS_CONTACT_EMAIL=<address> collections/cpi/scripts/release.sh 2026-09 --rehearsal
```

It runs refresh, build, rollover, preview in order, times each step, writes a log under `collections/cpi/work/release_logs/`, records the IDs in
`collections/cpi/work/latest.txt`, and opens the private review. Reference month = the DATA month.

**Tested timings (September rehearsal, Nov 9 2026):** refresh 19 s (6 s download + 4 s offline replay proof + table pulls), build 14 s, rollover and preview 1 s each. About 35 s total.

**September run (published):** `run-20261110T000531Z-b23d`, build `build-20261110T092104Z-b4c5`, interpolation stored with the run (pulled Nov 9, 2026 evening ET), published at `public/releases/cpi/2026-09/` (frozen in `content/releases/cpi/2026-09/`). Earlier September pulls marked REHEARSAL (`run-20261109T224738Z-4895`, `run-20261109T225507Z-98ae`) are kept; runs are never deleted.

## What the review shows (`review.html`, private, never published)

Headline and core 1-month (SA), 12-month (NSA, "unavailable" with the reason when a denominator month is absent), 3- and 6-month annualized,
published effects in percentage points, previous month alongside; reconciliation against BLS Tables 6 and 7 (relative importance, percent change,
effects, standard errors, item by item); all-items relative importance = 100; comparison with the previous saved vintage; every input and whether it
contains the reference month; every figure with its status and basket denominator. A stale weighted input makes the figures that need it PENDING.

## October 10 checklist

1. `BLS_CONTACT_EMAIL=<address> collections/cpi/scripts/release.sh 2026-10` (a fresh run; September is preserved).
2. Read the review. `Status` must be `complete`; every required input must contain 2026-10. The 12-month NSA comparisons for October 2026 are expected to read
   **unavailable** (October 2025 was not collected); that is correct, not an error. The 12-month relative-importance base for October is also a known gap.
3. Reconciliation must read `pass`. Any discrepancy: explain it before using the affected figures.
4. Open the editor (`Working Questions Editor.command cpi`): the story has rolled over with last month's text. Update it to the new data.
5. Publish through the editor. It refuses a REHEARSAL build. Both pages (the briefing and **All CPI graphics**) are published from the same build ID.

## Rules that never bend

- Runs (`collections/cpi/data/runs/`) and builds (`collections/cpi/work/builds/`) are immutable and hash-verified. A retry is a new ID. Only a complete, verified download becomes a run; a failed
  or unverifiable download leaves the previous snapshot untouched.
- `collections/cpi/data/runs/` is gitignored and **not disposable**: back it up with the code. Each run holds the raw BLS files (`cu.data.0.Current`, `cu.series`, `cu.item`, `cu.area`,
  `cu.aspect`, lookups, directory listing, Tables 6 and 7), the joined weighted table, a manifest (reference month, retrieval time, URLs, SHA-256, package version) and `SHA256SUMS`.
- Interpolation is stored with the run: `value` is as published, `value_interp` / `interpolated` hold the geometric-mean fill (manifest `interpolation` lists months and counts). Figures use the interpolated series; the review uses published values.
- Refresh proves the saved raw files rebuild the identical weighted table offline (`verification` in the manifest) before the run is accepted.
- A rehearsal is never a release vintage; do not backdate a run.
- Published pages trace to their snapshot through `status.json` (run ID, build ID, reference month) next to the page.

## Tests

### Real wages

The two real-hourly-earnings charts are computed from the CPI run itself. On release day `refresh.R` pulls average hourly earnings for all private employees (CES0500000003) and for production and nonsupervisory employees (CES0500000008, FRED's AHETPI) from the BLS API, from 2019 on, and saves them as `wages.csv` beside the CPI table, with the verbatim API response in `raw/`. The jobs report for the same month is out before CPI day, so the earnings reach the CPI month. Both worker groups use CPI-U, matching the source; production-worker results therefore differ from BLS's CPI-W-deflated convention. October 2025 CPI is interpolated, so October 2026 year-over-year growth is an estimate.

The cumulative chart uses December 2024 as its baseline and starts there, per Mike's request (the source uses January 2025); the year-over-year chart starts in 2024. Every year-over-year value is a calendar-matched 12-month ratio. If the earnings do not reach the CPI month, both charts are held rather than carried forward. Affordability's `wages-real-yoy` chart reads this collection's `cpi-real-wages-yoy` data from the canonical build. Runs saved before December 11, 2026 have no `wages.csv`; their real-wage charts cannot rebuild.

```sh
Rscript collections/cpi/tests/run_tests.R                  # rules: calendar lags, gap handling, stale inputs, offline replay, October 2026 year-over-year
Rscript collections/cpi/tests/parity.R                     # the original source functions vs these figures, on the same saved run
editor/.venv/bin/python -m unittest discover -s editor/tests -t .
```

See `INVENTORY.md` (every figure: source, series, basket, denominator, horizon, weight column) and `DECISIONS.md` (choices and open questions).


## Inflation distribution Lab artifact

After a successful collection build, `release.sh` automatically runs the inflation Lab's offline exporter using this refresh's exact run ID and the other measure's last-good recorded run. It never downloads again or publishes the website. A separate **LAB UPDATE FAILED** message and nonzero final exit report an export failure while preserving the previous good Lab artifact; the briefing workflow continues. The initial two-run export must exist first.

To retry only the offline Lab step, use the actual run ID from the release log:

    Rscript content/lab/inflation-distribution/scripts/update.R --collection cpi --run-id <run-id>

The exporter verifies saved-run hashes, freezes the approved baskets (140 CPI SA series and 126 PCE unique price series), uses exact calendar denominators and no interpolation, and flags whole unavailable slices instead of dropping expected categories. Artifact update is separate from publication:

    python3 -m editor lab publish inflation-distribution

See `content/lab/inflation-distribution/README.md` and its data provenance for reproduction and the documented corrections to the legacy app.
