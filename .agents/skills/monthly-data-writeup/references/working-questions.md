# Working Questions operations

Repository-specific notes, observed November 10, 2026. Re-read the current files before execution. Paths below are relative to the repository root; no machine-specific paths or contact addresses belong in this skill.

## Discover and read

- `docs/CPI_RELEASE_PLAN.md`, `collections/cpi/README.md`, `collections/cpi/DECISIONS.md`, `collections/cpi/INVENTORY.md`: current CPI runbook, source parity, and known limitations.
- `editor/README.md`, `editor/pages.yml`: actual registered collections/pages and publication behavior.
- `content/releases/<collection>/story.md`: editable source of the briefing; do not reconstruct it from an earlier chat once Mike has edited it.
- `collections/<collection>/charts/` and `collections/<collection>/R/`: chart registry, parameters, calculations, and metadata.
- `collections/<collection>/work/builds/<build-id>/review.html`, `review.json`, and `manifest.json`: private results and provenance.
- `public/releases/<collection>/<YYYY-MM>/status.json` and the frozen edition `content/releases/<collection>/<YYYY-MM>/edition.json`: published reference month, build/run IDs, story revision, and publication times. Each published month is frozen under `content/releases/<collection>/<YYYY-MM>/` (story, headlines, a copy of the build); `python3 -m editor rebuild-site` regenerates the reader pages from those folders.

PCE and JOLTS have not been established by this skill as implemented collections. Inspect the working tree and sibling source repositories before claiming support. Existing PNGs are not proof of a reproducible pipeline. If a new collection requires a structural workflow change, bring the concrete scope to Mike before implementing that redesign.

## CPI: separate refresh and build

Run from the repository root. Substitute the requested data month and the exact successful run ID, rather than copying a previous run ID.

```sh
Rscript collections/cpi/scripts/refresh.R --reference-month YYYY-MM
Rscript collections/cpi/scripts/build.R --run-id RUN_ID
```

Refresh reads `BLS_CONTACT_EMAIL`; scripts may read API keys from R's environment as required. No credentials are needed for the offline build. The combined `collections/cpi/scripts/release.sh` exists, but when Mike requests the two-step sequence, use the separate commands and inspect refresh results before building. Rehearsals are explicitly labeled and never backdated or published as release vintages.

Use `python3 -m editor rollover --page cpi` only for the applicable month transition, after checking which build resolves. Then `collections/cpi/scripts/preview.sh` produces the curated briefing and full library from saved data. Standard preview selection must be checked against the intended build; it can otherwise select an older eligible build.

`./Working\ Questions\ Editor.command cpi` or `python3 -m editor --open cpi` opens WQ. Use the URL printed by the launcher; ports can change. The editor's **Refresh data** adopts a newer build while preserving the draft. Confirm its data line and picker. Editing a story does not itself publish it. The Publish action saves and renders the exact current draft, checks revisions/build pinning, and writes the reader bundle and status record.

Relevant checks include `Rscript collections/cpi/tests/run_tests.R`, source parity with explicit `--run-id` / `--build-id`, `Rscript collections/cpi/tests/real_wages.R` for the original saved wage fixture, and the editor's Python tests. Choose checks appropriate to the change; read tests for fixture assumptions and do not claim every existing test passed if it did not.

## Choices from the first CPI session

- Downloaded October data into a new immutable snapshot, then built the full inventory offline. Kept September vintages.
- Converted Mike's tweet thread into subheaded prose with graphics placed against its claims; removed platform chrome, checked numbers, and preserved his voice through back-and-forth edits.
- The opening ultimately uses only the five-part headline onion. The three-part core onion remains available. Do not reinsert separate energy or goods/services breakdowns into that opening without a request.
- The two onion variants retain different source calculations: the core version compounds weighted monthly index changes; the headline version multiplies published effects by 12. They must not be silently standardized or treated as identical.
- The claim about a majority of **items** uses unweighted breadth. Weighted breadth is a separate option with a basket-relative-importance denominator.
- Ported two real-hourly-earnings options from the sibling CPI repository. The cumulative version uses **December 2024 = 0%**, changed from the source's January 2025 at Mike's explicit request. The second is year-over-year. Both show all employees and production/nonsupervisory workers, and both use CPI-U as the source does.
- The wage source is a dated frozen export in `collections/cpi/support/`, with an adjacent provenance JSON. It is imported data, not a new API retrieval. Future release support must update the supplement; the builder rejects a stale month or mismatched CPI vintage.
- October 2025 CPI was not collected. The source's geometric interpolation supports explicitly labeled estimated wage YoY results, while published annual CPI comparisons/effects remain unavailable. Missing weights were not interpolated. Do not generalize this exception to another month or source without checking its current evidence.
- The first full price-parity suite had an outstanding difference in the separate **core-breadth** chart; both onion checks and the dedicated wage tests passed. See the current collection notes/tests for resolution. Do not silently reinterpret that earlier run as a clean pass of the entire suite.

These are current edition/method decisions, not instructions to reuse November's economic conclusions next month. User corrections supersede the examples. Frontend/editor repairs from that session are outside this skill; use the existing publication and editing features without reproducing their implementation work.
