# Adding a collection

A **collection** turns saved source data into frozen charts. A **page** (a `story.md`) places those charts with
`{{chart <collection>/<chart-id>}}`. A new release such as JOLTS is a new folder here plus one line in `editor/pages.yml`.
Nothing in `editor/`, `public/` or `collections/_shared/` needs editing. Copy this folder to `collections/<name>/` and fill in the pieces below.

## What a collection supplies

1. **`config.yml`** (copy `_template/config.yml`):
   - `release`: the collection name, equal to the folder name.
   - `timezone`, and whatever source settings the collection's own scripts read (series lists, known gaps, display defaults).
   - `library:` `{title, dateline_label, sections: {<key>: <label>}}` for the "All graphics" page. Quote section keys that look like numbers (`'01'`).
   - `editor:` `{library_title, allow_rehearsal_preview}` read by `editor/adapters/base.py`. `allow_rehearsal_preview: false` (the default) rejects rehearsal builds.
     `data_source` (optional, default `BLS`) is the agency named in the page footer, read by `editor/assemble.py`; set it for a non-BLS collection (`pce` uses `BEA`).
2. **`charts/<id>.yml`**, one file per chart (copy `_template/charts/example.yml`). Required keys:
   - `id` (unique across the collection; duplicates are an error), `title_neutral`, `status` (`migrated` builds, `held` does not), `refresh`, `tier`, `topics`.
   - `calc` (what the build script uses to compute it) plus its parameters, and `seasonal`, `units`, `horizon` where the collection documents them.
   - `section` (a key of `library.sections`; anything else lands in "Other graphics") and `seq` (order inside the library).
   - `hold_reason` when `status: held`.
3. **`scripts/refresh.R`** (the only step that uses the network) saves a vintage under `data/runs/<run-id>/` with a `manifest.json` and `SHA256SUMS`.
4. **`scripts/build.R`** (offline) reads one saved run and writes `work/builds/<build-id>/`:
   - `manifest.json`: `build_id`, `run_id`, `built_at`, `run_status` (`complete` to be publishable), `run_note`, and `results: {<chart-id>: {status: built|held|pending, reason, summary: {latest_observation}}}`. Also `reference_month`, `rehearsal` and `retrieved_utc` when known; the editor falls back to the run manifest when they are absent.
   - `SHA256SUMS`: `<sha256> <relative path>` for every file in the build. The editor refuses a build whose hashes do not verify.
   - `charts/<chart-id>/{spec.json, data.csv, metadata.json}`. `spec.json` uses the shared renderer schema (`public/site/renderer.js`); values are in display units.
5. **`R/hooks.R`** (optional). May define `resolve_hook(sp, chart)` (applied to a copy of each spec before edition and window resolution) and `library_hook(sp, chart)` (applied on the "All graphics" page). Jobs uses it for its reader-facing credit line and an extra date window.
6. **`editor/adapters/<name>.py`** (optional). A subclass of `CollectionAdapter` for collection-specific rules (a release pointer, a known-gap exception). Skip it unless a rule needs code.
7. **`editor/pages.yml`**: add the collection and a page:
   ```yaml
   collections:
     <name>: {}                      # no `adapter:` key means the plain CollectionAdapter
   pages:
     - id: <name>
       title: <Page title>
       kind: update
       route: releases/<name>
       story: content/releases/<name>/story.md
       collections: [<name>]
       library_title: All <NAME> graphics
   ```
   A page may add `frequency: quarterly` (default `monthly`). A quarterly release is keyed by the last month of the quarter (2026 Q3 is `2026-09`); the key
   is written into `public/releases/index.json` for every collection, and the homepage and calendar then print the quarter (`2026 Q3 data`, `Latest available
   analysis: 2026 Q3`) instead of the month. It does not change the chart renderer or its axis labels (chart text says quarters in words; see `collections/gdp/README.md`).
   Then create `content/releases/<name>/story.md`. The release's redirect `public/releases/<name>/index.html` (to the newest edition) and the edition dropdown on its published pages are generated on publish and by `rebuild-site`; nothing to add by hand.

Tests live in `collections/<name>/tests/` and must run offline against saved runs and builds. `data/runs/`, `work/builds/` and `work/preview/` are git-ignored by the repo-wide `collections/*/` patterns.
