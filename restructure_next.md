# Restructure runbook

Written 2026-11-10. Execute end to end, one commit per phase, then write `restructure_results.md`.
The reviewer will read `git diff main...restructure` phase by phase, so keep each commit to its phase.

## Goal

Make the repo's layout match its real model so a new release (JOLTS next) is a new folder plus config, with no editor or site changes.

- A **collection** produces frozen charts: `refresh` (network) then `build` (offline) writes
  `work/builds/<build-id>/{manifest.json, SHA256SUMS, charts/<id>/{spec.json, data.csv, metadata.json}}`.
- A **page** is a `story.md` that places charts with `{{chart <collection>/<chart-id>}}`.
- An **edition** is one published month of a release page. It is frozen in `content/` and has a permanent URL.

## Hard rules

1. **No empirical changes.** Do not edit any calculation, series list, sample, seasonal adjustment, deflator, weight,
   baseline, annualization or chart parameter. Files under `*/R/calculations/`, `cpi/R/calc.R`, `cpi/R/charts.R`,
   `cpi/R/real_wages.R`, `cpi/R/review.R` and every `charts/*.yml` value may only have paths changed, plus the two
   metadata keys Phase 3 adds (`section`, `seq`).
2. **No network.** Never run a `refresh*.R` or `release.sh`. Everything here works from saved runs and builds.
3. **Never modify or delete anything under `data/runs/` or `work/builds/`.** They are read-only on disk on purpose.
   Moving the parent folder is fine.
4. **Do not push, and do not publish through the editor** except where Phase 4 says to regenerate pages.
5. **Golden gate after every phase** (see Phase 0). If a gate fails and the cause is not a path, stop, leave the
   branch as is, and record it in `restructure_results.md`. Do not weaken a test or a validation to pass.
6. Preserve user edits. The working tree is dirty at the start; Phase 0 commits it as is.
7. Small judgment calls: decide, and list them in the results file. Anything that would change what a reader sees
   or what a number means: stop and record it.

## Target layout

```
collections/
  _shared/R/         utils.R, theme_esp.R, registry.R, story.R, chartbook.R
  _shared/scripts/   resolve.R
  _template/         README.md, config.yml, charts/example.yml
  cpi/  jobs/        config.yml, charts/, R/, scripts/, tests/, support/, README.md, DECISIONS.md,
                     data/runs/ (ignored), work/ (ignored)
calendar/            pipeline only: R/, scripts/, config/, tests/, work/
content/
  releases/<coll>/   story.md, png-titles.json, edition.json (rollover marker), archive/
  releases/<coll>/<YYYY-MM>/   frozen edition (Phase 4)
editor/
public/              the website, and nothing else
  index.html         hand-written homepage
  site/              hand-written: theme.css, style.css, home.*, calendar.*, renderer.js, chartbook.js, vendor/, svg
  calendar/          index.html (hand-written), assets/calendar.js (generated)
  assets/<hash>/     generated, shared by all pages: theme.css, style.css, renderer.js, chartbook.js, svg
  releases/index.json
  releases/<coll>/index.html            redirect to the latest edition
  releases/<coll>/<YYYY-MM>/            index.html, library.html, status.json
docs/                all plan and design documents
```

## Phase 0: snapshot, branch, baseline

1. `git add -A && git commit -m "Pre-restructure snapshot"` on `main`. Then `git switch -c restructure`.
2. Run the four suites and record counts. Baseline measured on 2026-11-10 before this runbook:
   - `editor/.venv/bin/python -m unittest discover -s editor/tests -t .` : 30 tests, OK
   - `Rscript cpi/tests/run_tests.R` : passes (1 + 38 + 4 successes, one known onion-residual warning)
   - `Rscript jobs/tests/run_tests.R` : 103 tests, 0 failed, 0 errors
   - `Rscript calendar/tests/run_tests.R` : 53 passed, 0 failed
3. Write goldens to a scratch folder outside the repo (not `/tmp` inside the repo, not committed):
   `python3 -m editor preview --page cpi --out <scratch>/golden/cpi` and the same for `jobs`.
   Also copy the current `updates/cpi/` and `updates/jobs/` there as `published-cpi/` and `published-jobs/`.
   Record which build each page resolved to.
4. Write a small comparison script in the scratch folder. Two pages match when:
   - the JSON inside `<script id="specs">` is identical after parsing, and
   - the HTML is identical after blanking the values of `href` and `src` attributes that point at assets, the
     homepage or the library (those paths legitimately change).
   Apply it to `index.html` and `library.html`.

**Golden gate (used after every later phase):** all four suites at baseline, and fresh previews of both pages match
the goldens under that script, resolving to the same builds.

## Phase 1: clear the root (moves only, no code)

1. `mkdir docs` and `git mv` into it: `CPI_RELEASE_PLAN.md`, `Jobs Day implementation.md`, `NOVEMBER_OPERATING_PLAN.md`,
   `WORKING_QUESTIONS_EDITOR_PLAN.md`, `WORKING_QUESTIONS_IMPLEMENTATION.md`, `DESIGN.md`, `UX-CONTRACT.md`.
   Keep `README.md`, `renv.lock`, `Working Questions Editor.command` and this runbook at the root.
2. Move these out of the repo to a sibling folder `../working_questions_attic/` (plain `mv`, then `git add -A`):
   `design_exploration/`, `dashboard_mockups/`, `dashboard_graphics_research/`, `graphics/`, `generated_images/`,
   `output/`, `premium-audit.json`, `premium-ui.json`. First `grep` the live code (`editor/`, `site/`, `index.html`,
   `calendar/`, `cpi/`, `jobs/`, `shared/`) for references to each; if live code reads one, leave it and record why.
   References inside `docs/` are fine and stay as historical text.
3. `git rm` the 25 `jobs/work/editions/jobs-draft-*.yml` files. Keep `jobs-2026-10.yml`.
   Remove the empty `jobs/published/` and the stale `updates/jobs/assets/12e71a8cb2/` after confirming
   `updates/jobs/index.html` does not reference that hash.
4. Update only the links that broke (skills under `.claude/skills` and `.agents/skills` mention `CPI_RELEASE_PLAN.md`).

Gate: golden gate. Commit: "Restructure 1: clear the root".

## Phase 2: move pipelines under `collections/` (paths only)

1. `mkdir collections`, then plain `mv cpi collections/cpi`, `mv jobs collections/jobs`, `mv shared collections/_shared`,
   then `git add -A`. A plain `mv` carries the ignored `data/runs/` and `work/` with it; verify they arrived.
2. `git mv content/updates content/releases`.
3. Project-root detection: every R script currently walks up looking for `README.md` plus a `cpi` or `jobs` folder, or
   for `shared/R/utils.R`. Replace all of them with one rule: the root is the nearest ancestor containing both
   `collections/` and `editor/`. Put that function in `collections/_shared/R/utils.R` and have each script find
   `utils.R` by walking up to `collections/_shared/R/utils.R`.
4. Update every hard-coded path. Known holders (from a grep on 2026-11-10; re-run your own):
   `collections/*/scripts/*`, `collections/*/R/registry.R`, `collections/*/R/chartbook.R`, `collections/cpi/R/charts.R`,
   `collections/jobs/R/sources/ces_revisions.R`, `collections/jobs/R/calculations/{jobs_table,blue_collar_trend}.R`
   (paths only), `collections/jobs/charts/jobs-jobs-table.yml` (path only), all `collections/*/tests/*`,
   `editor/adapters/{jobs,cpi}.py`, `editor/pages.yml`, `editor/registry.py`, `editor/server.py`, `editor/thumbs.py`,
   `editor/tests/*`, `.gitignore`.
5. `.gitignore`: replace the per-collection blocks with patterns: `/collections/*/data/runs/`,
   `/collections/*/work/builds/`, `/collections/*/work/preview/`, `/collections/*/work/release_logs/`,
   `/collections/*/work/latest.txt`, `/collections/*/work/released.json`, `/collections/*/scratch/`.
6. `collections/jobs/python/.venv` contains absolute paths and will not survive the move. Do not rebuild it (that
   needs the network). Record in the results file that it must be recreated before the next `refresh_revisions.R`.
7. Existing build manifests record old paths under `code_sha256`. Leave them; nothing reads those keys back.

Do not rename routes or change the site yet. `updates/cpi/` and `updates/jobs/` stay where they are in this phase.

Gate: golden gate. Commit: "Restructure 2: collections/ layout".

## Phase 3: one collection contract

The two pipelines already share an output format. This phase removes the duplicated plumbing around it.
`build.R`, `refresh.R` and `release.sh` stay per collection: they hold the collection-specific data logic.

### R side

1. `collections/_shared/R/registry.R`: `load_registry(root, collection)` reading
   `collections/<collection>/charts/*.yml`, sorted by filename, duplicate ids are an error. Keep `active_charts` and
   `required_series` in `collections/jobs/R/registry.R` (they are jobs-specific) and delete both old `load_registry`.
2. Move `collections/jobs/R/story.R` to `collections/_shared/R/story.R`, except `jobs_credit`, which stays in jobs.
3. Optional per-collection hook file `collections/<name>/R/hooks.R`. If present it may define
   `resolve_hook(sp, chart)`, applied to a spec copy before edition and window resolution. Jobs uses it for the two
   things its resolver does today: `jobs_credit` on the caption, and prepending the "Since December 2024" window.
   CPI has no hooks file.
4. `collections/_shared/scripts/resolve.R --collection <name> --request ... --out ...` replaces both `resolve.R`
   files. The two differ by about 12 lines today; all differences go through the hook or the manifest. Delete the
   per-collection copies.
5. `collections/_shared/R/chartbook.R`: one `chartbook_body()`. Section labels move to each collection's
   `config.yml` under `library: {title, dateline_label, sections: {<key>: <label>}}`. Each chart YAML gets `section`
   (the key) and `seq` (order inside the library). For CPI, `section` is today's `order` value and `seq` already
   exists. For jobs, derive `section` from exactly the rule `jobs/R/chartbook.R` uses today and write it into each
   YAML. Ordering and grouping in the output must not change.

### Python side

6. `editor/adapters/base.py`: a `CollectionAdapter` class holding everything now duplicated in `jobs.py` and
   `cpi.py`: `BuildRef`, `BuildError`, `verify_hashes`, `validate_build`, `_scan`, `find_edition`,
   `stage_effective_edition`, `resolve_build`, `chart_csv`, `run_resolver`. It takes the collection name and reads
   `collections/<name>/config.yml` for an `editor:` block: `library_title`, `allow_rehearsal_preview`.
   `BuildRef` gains a `dir` field (absolute build directory); `chart_csv` and the resolver use it instead of
   rebuilding the path. Phase 4 depends on this.
7. Read `reference_month`, `rehearsal` and the retrieval time from the build manifest when present, falling back to
   the run manifest (older jobs builds lack them). Do not rebuild old builds to add fields.
8. Keep collection-specific rules as small subclasses, behavior unchanged:
   - `cpi.py`: the known-gap `preview_only` logic and the rehearsal note.
   - `jobs.py`: the `released.json` pointer, `write_pointer`, and rejecting rehearsal builds.
9. `editor/service.py`: build `ADAPTERS` from `editor/pages.yml` `collections:`. An entry with no `adapter:` key gets
   the base class. That is the path a new release takes.
10. `collections/_template/`: a README listing exactly what a new collection supplies (config.yml keys, chart YAML
    required keys, the build output contract, optional `hooks.R`, optional adapter subclass, the `pages.yml` entry),
    plus a minimal `config.yml` and one example chart YAML. No code.

### Leave alone, list in the results file as open items

- `collections/jobs/work/editions/jobs-2026-10.yml` (per-chart headline overrides) and `jobs/scripts/preview.R`
  (the older edition-only page builder that `release.sh` still calls). Both overlap with the story and editor.
  Retiring them changes jobs titles, so it needs Mike's decision.

Gate: golden gate, with `library.html` matching for both pages. Commit: "Restructure 3: shared contract".

## Phase 4: `public/`, shared assets, frozen editions

### 4a. `public/`

1. `mkdir public`; `git mv index.html public/index.html`, `git mv site public/site`,
   `git mv calendar/index.html public/calendar/index.html`, `git mv calendar/assets public/calendar/assets`.
   Fix relative paths inside those files and make `calendar/scripts/build.R` write `calendar.js` to the new place.
2. `editor/assemble.py`: `SITE = ROOT / "public" / "site"`, home link relative to `public/index.html`.
   Check `editor/server.py` and `editor/thumbs.py` for anything serving or reading `site/`.

### 4b. Shared assets

3. Published pages reference one site-level `public/assets/<hash>/` with `theme.css`, `style.css`, `renderer.js`,
   `chartbook.js` and the SVG. d3 and Plot are no longer copied: pages reference `public/site/vendor/` directly.
   Asset and vendor URLs are relative to the page.
4. Draft previews written outside `public/` keep copying what they need next to themselves, as today.
5. Remove the "keep current and previous, delete the rest" pruning in `service.publish`. Asset directories are
   removed only by `rebuild-site` (below).
6. Update `validate_candidate` for the new asset location.

### 4c. Routes and frozen editions

7. Routes: `releases/<coll>` in `pages.yml`; update `ROUTE_RE` to `^(releases|questions)/...`. Stories live at
   `content/releases/<coll>/story.md` (already moved).
8. Publishing reference month `YYYY-MM` writes:
   - the reader pages to `public/releases/<coll>/<YYYY-MM>/{index.html, library.html, status.json}`;
   - a frozen edition to `content/releases/<coll>/<YYYY-MM>/`:
     `story.md` (exact published text), `png-titles.json`, `edition.json` (the status record: reference month,
     run id, build id, first and last published times, story revision), `headlines.yml` if the adapter used an
     edition file, and `build/` holding the build's `manifest.json` and `charts/` plus a fresh `SHA256SUMS` over
     those copied files;
   - `public/releases/<coll>/index.html`, a minimal redirect to `<YYYY-MM>/` (meta refresh plus a plain link);
   - `public/releases/index.json`: for each collection its title, latest month, last published time and the list of
     published months, newest first.
   Republishing the same month overwrites that month only. A new month never touches an older one.
   Keep the staging, validation and atomic-replace order that `service.publish` has now.
9. "Prior publication" lookups in `service.py` and `server.py` read the `status.json` of the month being published.
10. Each published page footer gets previous and next edition links where they exist, and the redirect page and
    `index.json` are refreshed on every publish so older editions pick up a "next" link the next time they are rebuilt.
    Plain text links in the existing footer style. No other visual change.
11. New command `python3 -m editor rebuild-site`: for every frozen edition, build a `BuildRef` whose `dir` is the
    frozen `build/` folder and whose metadata comes from `edition.json`, re-render published-mode pages into
    `public/`, rewrite `index.json` and the redirects, then delete `public/assets/<hash>/` folders no page references.
    Published times come from `edition.json`, never from the clock, so a rebuild is reproducible.
12. `public/site/home.js` and `public/site/calendar.js`: replace the jobs-only `status.json` fetch with one read of
    `releases/index.json` that labels every listed collection. Update the two release links in `public/index.html`
    and `calendar/config/coverage.csv` to `releases/<coll>/`, then rebuild the calendar (offline).

### 4d. Migrate what is already published

13. October 2026 CPI and October 2026 jobs: create their frozen editions from the builds and story text recorded in
    the current `updates/<coll>/status.json`, using the original `published_at` values, then run `rebuild-site`.
    The regenerated `public/releases/<coll>/2026-10/index.html` and `library.html` must match the
    `published-cpi/` and `published-jobs/` goldens under the Phase 0 script.
14. September 2026 CPI: a published September page existed before the October rollover. Recover it if the pieces
    agree: the story is `content/releases/cpi/archive/story-2026-09.md`; the build id and published time are in
    `git show main~1:updates/cpi/status.json` (check earlier commits if needed); the build should still be in
    `collections/cpi/work/builds/`. If the story revision in that status record matches the archived story, freeze it
    as `2026-09` and compare the regenerated page to `git show <commit>:updates/cpi/index.html`. If anything does
    not line up, skip it and record exactly what was missing. Do not reconstruct text or pick a different build.
15. Delete `updates/`.

Gate: golden gate for drafts, step 13 comparison for published pages, plus a browser check: serve `public/` with
`python3 -m http.server --directory public`, load the homepage, the calendar, each edition and each library page,
and confirm every chart mounts with no console errors and that home, library, previous and next links resolve.
Commit: "Restructure 4: public site and frozen editions".

## Phase 5: documentation

1. Rewrite the root `README.md`: what the project is, the layout above, how to run a release, how to add a
   collection (point at `collections/_template/README.md`), how to preview (`--directory public`), how to rebuild
   the site. Remove stale build ids and the "Dashboard_project" title.
2. Fix paths in `editor/README.md`, `collections/*/README.md`, `calendar/README.md`, the launcher comments, and both
   copies of each skill (`.claude/skills/` and `.agents/skills/` must stay identical).
3. `docs/` files are historical: add one line at the top of each saying paths predate the November 2026
   restructure. Update `docs/DESIGN.md` and `docs/UX-CONTRACT.md` only where they name an owner file that moved.

Gate: golden gate. Commit: "Restructure 5: docs".

## Out of scope

Question pages, the Lab, PCE and JOLTS, any homepage or reader redesign, deployment or GitHub Pages setup,
pruning or backing up `data/runs/`, retiring the jobs edition YAML and `preview.R`.

## Results file

Write `restructure_results.md` at the root with: test counts per phase against baseline; the golden comparison
result per phase; every judgment call; anything skipped and why (including the September CPI outcome); the open
items from Phase 3; and the commit hash of each phase.
