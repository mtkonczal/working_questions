# Questions and Data Visualization Lab: plan

Draft, 2026-11-11. Nothing here is built yet. Decisions marked **(decided)** come from Mike's answers on 2026-11-11; items under
"Still open" need an answer before the phase that depends on them.

## What exists today

- Six release collections (cpi, jobs, pce, jolts, gdp, eci). Each refreshes, builds frozen charts, and publishes dated editions
  under `releases/<collection>/<YYYY-MM>/`. Editor tests pass (56/56, run 2026-11-11).
- `editor/registry.py` already accepts a `questions/<slug>` route. Nothing else does:
  - `service.publish` and `editions.release_slug` reject anything but `releases/<slug>`.
  - `service.publish` requires exactly one collection's build per edition, and `seed_story`/`rollover_story` use `page.collections[0]`.
  - Editions are keyed by one reference month.
- The homepage's five questions are plain text in `public/index.html`. The Lab box says "On hold" and has no route.
- The renderer (`public/site/renderer.js`) draws `line`, `column`, `grouped_column`, `stacked_column`, `category_bar`, `month_lines`
  and `table`. It has **no scatter type**, and the immigration question needs one.

## Decisions so far

| Topic | Decision |
|---|---|
| How a question page changes | **Dated snapshots (decided).** Each publish is a new snapshot with a permanent URL; the bare URL shows the newest. |
| Charts when new data lands | **Graphics refresh on command, independent of text (decided 2026-11-11, revises "frozen until republished").** A question's text is a slow-moving guide ("what we're watching, what we last saw"); its graphics update with each data release without touching the text. The editor flags "newer data available"; `python3 -m editor questions refresh <slug>` (or `--all-stale`, or the editor's "Update graphics" button) re-pins each collection to its newest validated, non-rehearsal build, carries the last published story forward byte-identical, and publishes a new dated snapshot (same-day replaces). Nothing runs automatically. |
| Chart type on question pages | **Site renderer charts (decided).** No ggplot PNGs. |
| Current vs. older questions | **`questions.yml` plus a CLI command (decided)** sets which questions are current (the homepage five) and their order. Every question, current or not, appears on an archive page in date order, with search. |
| Lab form | **Interactive pieces, each its own page (decided).** Things to press, toggles, animation. The Lab link opens a picker page listing every piece. |
| Lab authoring | **Hand-written code in the repo (decided),** written with Claude. Question pages use the editor. |
| Lab data | **Chosen per piece (decided):** existing collections, a new API source, or a static dataset. Some pieces update automatically or nearly so. |
| Question pages embedding Lab pieces | **Link only for now (decided).** |
| First question | **Immigration and jobs (decided).** Combines the April and May 2026 posts into one page that tracks whether high-immigration industries drive the swings in recent job gains. |
| Immigration shares | **Import the finished 2024 shares (decided).** No ACS/Census pipeline here. |

## The immigration question: confirmed data flow

I read both repos to check what you remembered (2026-11-11):

- **The shares are from the Census ACS, not IPUMS.** Both posts read the same file, `data/ces_with_immigration.csv` (byte-identical in
  `blogs_2026_04_noncitizens_by_industry` and `blogs_2026_05_tracking_noncitizen_jobs`). It holds the 2024 ACS 1-year PUMS
  non-citizen share (`CIT == 5`) and foreign-born share for the 249 CES diffusion-index industries, matched by a NAICS prefix
  crosswalk (136 industries at 4-digit, 98 at 3-digit, 15 at 2-digit). One static table, computed once.
- **Everything that moves comes from the CES flat files:** seasonally adjusted employment for the 249 industries, plus average hourly
  earnings and weekly hours (all-employee and production/nonsupervisory), and total nonfarm and total private. Both posts pull these with
  `tidyusmacro::getBLSFiles("ces", ...)`. `tidyusmacro` 0.3.0 is already in `renv.lock`.
- **IPUMS CPS appears only in side scripts** (`06_native.R` in May; `cps_age_labor_supply.qmd` in April). No chart in either post uses it.
  `immigration_shares_by_industry.csv` (keyed by `ind1990`) is a separate CPS-based table that neither post reads.

Choices in the posts that the port must keep. Changing any of them changes what the charts mean, so each would be flagged first:

- The share used is **non-citizen**, not foreign-born. The page title says "immigration", so the chart text should say "non-citizen share".
- Quintiles are **unweighted cuts across the 249 industries** (`quantile(acs_pct_noncitizen, c(.2,.4,.6,.8))`), not employment-weighted.
- "Latest full month" is the newest month with **at least 240 of the 249 industries reporting**. Detailed industries lag the headline,
  so the newest jobs-report month can be excluded. (I haven't yet checked how often that happens in practice; Phase 2 will.)
- The wage charts use the production and nonsupervisory series, capped at the latest month with near-full reporting.

The current jobs collection pulls named series from the BLS API, not the CES flat files. So this question needs a new collection
(Phase 2).

## Architecture

### A. Question pages

- **Registry:** a question is a page in `editor/pages.yml` with `kind: question`, `route: questions/<slug>`,
  `story: content/questions/<slug>/story.md`, and **any number of collections**.
- **Snapshots:** publishing freezes `content/questions/<slug>/<YYYY-MM-DD>/` (story, `snapshot.json`, and one frozen build folder **per
  collection used**) and writes `public/questions/<slug>/<YYYY-MM-DD>/index.html`. `public/questions/<slug>/index.html` is the
  newest snapshot itself (no redirect, stable URL). The header dropdown that lists older months on briefings lists older snapshot dates here. A second publish on the same
  day replaces that day's snapshot, the way republishing a month does for a release.
- **Data vintage on the page:** each snapshot records each collection's reference month and build ID. The page footer says which
  data each chart uses (for example "CES through September 2026"), because one question can mix collections with different vintages.
- **Staleness flag and graphics refresh:** when a collection has a newer validated build than the one a question's latest snapshot uses, the editor shows
  "newer data available" and `questions list` says so. Nothing republishes on its own. Updating is a deliberate command:
  `python3 -m editor questions refresh <slug>` / `--all-stale` (no confirm prompt; prints each collection's old -> new vintage and build), or the editor's
  **Update graphics** button on a question page. A refresh publishes the LAST PUBLISHED story (not the editor's working draft), so it never publishes unfinished
  text. It refuses, publishing nothing, if a collection has no eligible build, its newest build is a rehearsal or draft-only build, or a newer build failed
  validation. Each collection's release script ends with "N question(s) now have newer data: run python3 -m editor questions refresh --all-stale"
  (`python3 -m editor questions notify`).
- **Two dates, kept apart.** Each snapshot's record (`content/questions/<slug>/<date>/edition.json`, which is this plan's "snapshot.json") carries `graphics_updated_at`
  (publish time) with each collection's data vintage in `sources`, and `text_updated_at`, the time the story content last CHANGED, found by comparing the story's
  SHA-256 with the snapshot it replaces or follows (a refresh leaves it alone; the first snapshot sets it). It tracks `story.md` ONLY: a change to `png-titles.json` (the
  PNG download titles) does not move it, because those titles are not on the page's text. The page prints, under the title (placeholder wording,
  edit in `assemble.question_dateline`): "Graphics last updated: <date> (<label>; <label>) · Text last updated: <date> (Both may diverge.)". Each collection supplies its public label and
  own period in `collections/<name>/config.yml` (`editor.header_source`, with `{period}`; `editor.period: quarterly` prints "2026 Q3"), with no parentheses inside a label, e.g.
  "BLS jobs report through October 2026" or, for immigration, "BLS CES through September 2026; Census ACS 2024 shares" (the ACS shares never move with the CES month).
  A refresh goes through the same publish gate as the editor's Publish (`service.publish_problems`, strict: pending and held charts also block).
- **Code changes:** generalize `editions.py` to route by kind (release: month key; question: date key). Drop the one-collection rule for
  questions only. Replace the `collections[0]` assumptions. Teach `rebuild-site` to rebuild question snapshots. The release path stays
  byte-for-byte the same: a test rebuilds every existing release edition and compares it with the current files.

### B. Question registry, homepage and archive

- **`content/questions/questions.yml`** is the source of truth. One entry per question: `slug`, `title` (the question as it reads on the
  homepage), `first_published`, `status` (`current`, `archived`, `draft`), `order` (position among current questions), and an optional
  one-line `summary` shown on the archive.
- **CLI:**
  ```
  python3 -m editor questions list
  python3 -m editor questions current <slug> [--position N]   # add to the homepage set
  python3 -m editor questions archive <slug>                   # move off the homepage, keep it in the archive
  python3 -m editor questions add <slug> --title "..."         # register a new question as a draft (deviation from this plan, see below)
  ```
  **Deviation (2026-11-11): `questions add`.** The plan had no way to create a registry entry except editing `questions.yml` by hand. `add` registers a
  question as `draft` (not on the homepage until `current`). Its `first_published` default (today, New York) is read in `editor/__main__.py`; `editor/questions.py`
  reads no clock and takes the date from its caller, so tests and rebuilds stay deterministic. Also not in the plan: once `questions.yml` has any `current`
  question the homepage list comes from it, so the five baked questions are registered as current and a test (and a CLI warning) fails if a baked question is not current.
  Each command edits `questions.yml`, then regenerates `public/questions/index.json`. It refuses to leave more than five current
  questions unless you pass `--allow-more`.
- **Homepage:** `home.js` reads `questions/index.json` and draws the current questions as links, the same way it already reads
  `releases/index.json`. The text baked into `public/index.html` stays as the fallback when the file can't load (for example when the
  page is opened from disk). A question with no published snapshot yet appears as plain text, not a link. Add a "Past questions" link
  under the list.
- **Archive page:** `public/questions/index.html` lists every question, newest first: title, first published, last updated,
  current/archived tag. A search box filters by title and summary in the browser, with no server.

### C. New collection for the immigration question

A collection named `immigration` (the name only has to be a slug), built from `collections/_template/`:

- **`support/acs_noncitizen_shares_2024.csv`:** the 249-row table from the blog repo, frozen. Next to it, a `PROVENANCE.md` with the source
  repo, commit hash, script (`02_crosswalk_acs_ces.R`), the file's SHA-256, and the meaning of each column. The build checks the
  hash on every run, so a changed shares file stops the build.
- **`scripts/refresh.R`:** downloads the CES flat files (employment, AHE, hours, SA; supervisory split) into a dated `data/runs/` vintage
  with manifest and `SHA256SUMS`. Uses `BLS_CONTACT_EMAIL` for the BLS User-Agent, the same way CPI does.
- **`scripts/build.R`:** applies the rules above (latest full month, unweighted quintiles, non-citizen share) and writes renderer specs.
- **`tests/`:** parity tests checking that, on the blog repos' cached data, the build reproduces the posts' published numbers
  (for example the 2024 vs. 2025 quintile averages and the Q5 breadth series) before anything new is added.
- **Release:** run on jobs day after the jobs collection, for example `collections/immigration/scripts/release.sh 2026-11`. It is not
  a briefing page, so there's no rollover or edition. It only produces builds that question pages and Lab pieces can use.

**Charts to draw from** (pick the final set in Phase 3): from April, the slowdown-vs-share scatter, annual job growth by quintile,
quintile 3-month averages, growth by quintile since October, Q5 breadth, and nonsupervisory wage growth and acceleration by quintile.
From May, government vs. private, the private ed/health split, the supersector breakdown, the rebound scatter, and the quintile time
series and bars. Both scatters need the new renderer type (Phase 1).

### D. Data Visualization Lab

- **Layout:**
  ```
  content/lab/<slug>/            source, edited by hand
    lab.yml                      title, one-line description, thumbnail, status, data binding (below)
    index.html, piece.js, piece.css
    data/                        static inputs (static pieces only)
  public/lab/index.html          the picker: title, thumbnail and description for every published piece
  public/lab/<slug>/             the published piece (redirects to newest version if versioned)
  ```
- **Shared runtime, no build step:** pieces load `site/theme.css` (colors and fonts) and the vendored d3 7.9 and Plot 0.6.16 that
  are already in `public/site/vendor/`. A piece can add its own library only by vendoring a pinned copy into the repo. No npm
  bundling, so a piece published today still opens years from now.
- **Data binding**, one of three modes in `lab.yml`:
  - `static`: data files under `data/`, with a `PROVENANCE.md`. Published as-is.
  - `frozen`: names a collection and the chart IDs or series it needs. `python3 -m editor lab publish <slug>` copies those files from
    the newest validated build into the published piece and records the build ID.
  - `tracking`: like `frozen`, but meant to stay current. When a collection publishes or builds, the release script lists every
    tracking piece bound to it as stale. `python3 -m editor lab refresh <slug>` (or `--all-stale`) recopies data and republishes. This is
    the "quasi-automatic" mode: one command, no scheduler. It could become fully automatic later by having the release script call it.
- **Versions:** each Lab publish writes `public/lab/<slug>/<YYYY-MM-DD>/`, with the bare URL pointing at the newest. That gives
  the same permanent links as questions. For one-offs this is just a single dated folder.
- **Homepage:** the Lab box loses "On hold" and links to `lab/index.html`. The circular-flow animation can stay as the box art.

### Phase 4 status (2026-11-11): built for the first piece only

Built, scoped to what `completed-fertility` needs (code in `editor/lab.py`, tests in `editor/tests/test_lab.py`):

- `content/lab/<slug>/lab.yml` (title, one-line description, status, thumbnail, `data.mode`, `data.files`), plus `index.html`, `piece.js`, `piece.css`, `data/`.
- **`static` mode only.** `data/` files and `PROVENANCE.md` are published as-is, and each listed data file is also inlined into the page by a
  `<!--lab-data:FILE-->` placeholder, so the page works when opened from disk (no fetch).
- `python3 -m editor lab publish <slug>` writes `public/lab/<slug>/<YYYY-MM-DD>/` (same-day publish replaces), the bare-URL redirect, and the picker
  `public/lab/index.html` (baked list, newest first, title + thumbnail + one line). `python3 -m editor lab list` prints what is published.
- Pages link the site-level `public/assets/<hash>/theme.css` (the copy question pages use) and `public/site/vendor/` d3. `prune_assets` now scans `public/lab`, so a hash that only a Lab page uses survives `rebuild-site`.
- **Content is frozen, styling follows the site.** A published Lab version's `piece.js`, `piece.css`, data and thumbnail never change after publish, but its page's link to the shared theme does: `rebuild-site` repoints every Lab version at the current `public/assets/<hash>/` (`editor/lab.py` `rebuild()`) before it prunes old assets, so a later theme change reaches old versions too. A published piece does NOT keep the theme it was published with.
- The homepage Lab box links to `lab/index.html` ("On hold" removed). Lab styling lives in `public/site/lab.css` (picker) and each piece's own `piece.css`.

- **Single-version pieces (opt-in).** `lab.yml` may say `versions: single` (default `dated`, which is everything above). A single-version piece has exactly one current
  version: `lab publish` writes the page itself to `public/lab/<slug>/index.html` with `piece.js`, `piece.css`, `data/`, the thumbnail and `lab.json` beside it. There is no
  date folder and no redirect page; the picker links straight to the page and the page's asset and vendor paths are two levels deep instead of three. A publish stages a
  complete new folder and swaps it in, so a failed publish keeps the previous page, and it deletes any old dated folders for that slug. `lab list`, `rebuild-site` (which
  repoints the page's assets hash and never replaces its `index.html`) and the picker handle both layouts. First user: `inflation-distribution`.

**Deferred: the `frozen` and `tracking` data modes**, `lab refresh`, and the stale-piece notice in release scripts. `lab publish` refuses a piece that names either mode.
`rebuild-site` does not touch `public/lab`: pieces are hand-written and re-published with `lab publish`.

## Phases

Each phase ends with tests passing and a commit. Phases 1 to 3 deliver the first question. Phase 4 can run alongside them once Phase 1 lands.

0. **Housekeeping.** Commit or set aside the uncommitted `public/index.html` and `home.css` edits on `homepage-blue-paper`. Decide
   whether this work branches from `main` or from that branch.
1. **Question publishing (Architecture A + B).** Kind-aware editions, multi-collection snapshots, `questions.yml`, CLI, archive page,
   homepage links, `rebuild-site` support. Add the `scatter` type to the renderer. Done when: a test question using two existing
   collections (jobs + jolts) publishes, republishes, rebuilds, and shows in the archive and on the homepage. Every existing release edition
   rebuilds byte-identical.
2. **Immigration collection (Architecture C).** Frozen shares file plus provenance, CES flat-file refresh, build, parity tests against the
   two blog posts. Done when: parity tests pass and a build for the latest month validates.
3. **First question page.** You pick the charts and write the story in the editor. I draft chart text with the `chart-text` skill. Publish
   the first snapshot and make it a current question. Done when: the page is live locally, linked from the homepage, and listed in the archive.
4. **Lab infrastructure (Architecture D).** Picker page, `lab.yml`, the three data modes, publish/refresh commands, homepage link. Done
   when: a minimal test piece in each mode publishes and the picker lists it.
5. **First two Lab pieces.** Built one at a time with you, since each is its own design.

## Still open

1. **Which two Lab pieces first,** and their data sources. That decides whether Phase 4 needs a new collection, or only `static`
   and `frozen` modes, to start.
2. **Wording of the immigration question** on the homepage, and which of the current five it replaces (or whether the current set
   grows to six for a while).
3. **Non-citizen vs. foreign-born.** Keep non-citizen as in both posts, or also show foreign-born? The shares file has both columns.
4. **Do the other four homepage questions stay as plain text** until they have pages? (Proposed: yes; only published questions get links.)
5. **Deployment.** This plan keeps everything as static files under `public/`, like today. Where the site gets hosted is out of scope here.
