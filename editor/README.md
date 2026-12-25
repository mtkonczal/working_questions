# Working Questions editor

Local authoring tool. Stories are plain Markdown with block-level chart directives; the editor never rewrites them.

## One-time setup

    python3 -m venv editor/.venv && editor/.venv/bin/pip install -r editor/requirements.txt

Requires Google Chrome (or set `CHROME_BIN`) for chart thumbnails. After install nothing needs the network.
The browser bundle `editor/web/app.js` is committed. Rebuild it only if `editor/src/` changes:
`cd editor && npm install && npm run build`.

## Run (from the repository root)

    python3 -m editor --open          # main page (all releases and questions) in your browser (reuses a running editor); no --open just prints the URL
    python3 -m editor --open jobs     # opens the Jobs page directly; the port is 8767, next free port if busy
    python3 -m editor --open cpi      # the CPI briefing (see collections/cpi/README.md for the release runbook)
    python3 -m editor preview --page jobs [--out DIR]   # static preview without the browser editor
    python3 -m editor seed --page jobs                  # one-time story seed from the curated edition (never overwrites)
    python3 -m editor rebuild-site                      # regenerate every published page in public/ from the frozen editions (offline)
    python3 -m editor questions list|add|current|archive|refresh|notify   # question registry; `refresh <slug>` or `--all-stale` updates graphics to the newest data, text unchanged

Tests: `editor/.venv/bin/python -m unittest discover -s editor/tests -t .` and `Rscript collections/jobs/tests/run_tests.R`.

## Story format

    {{chart <collection>/<chart-id> window=<id>}}      (own line; window optional, inherits the chart default)

Supported Markdown: paragraphs, headings, emphasis, links, lists, blockquotes, code. Raw HTML and images are disabled.
Malformed directives stay in the text and are reported.

## Layout

- `pages.yml`: registered collections (an entry with no `adapter:` key gets the plain `CollectionAdapter`; a new release needs no Python) and pages (id, title, route `releases/<slug>`, story path, allowed collections)
- `adapters/base.py` (`CollectionAdapter`, shared) with `adapters/jobs.py` and `adapters/cpi.py` as small subclasses: eligible-build selection, edition lookup, calls `collections/_shared/scripts/resolve.R --collection <name>` (R owns headline and window resolution)
- `assemble.py`: reader page shell (Python owns prose, mounts keyed by occurrence, draft vs published wording)
- `editions.py`: frozen editions (`content/releases/<slug>/<YYYY-MM>/`), `public/releases/index.json`, the latest edition re-homed at each release's slug folder and asset pruning
- `thumbs.py`, `web/worker.html`: headless Chrome renders each effective spec with `public/site/renderer.js` and caches a PNG
- `history.py` and `src/changes.js`: the **Changes** panel (header toggle, off by default, remembered per browser). It compares the saved draft on disk with a published edition (default: the newest) or any commit that touched the file (`git log --follow`), using real `git diff --no-index --word-diff=porcelain`; views are Word diff and Earlier text. It polls every 4 s while open, so an agent's save shows up, and offers to load that save into the editor when nothing is unsaved. Read only.
- `frontmatter.py`: a question's **title and answer** live as YAML front matter at the top of its `story.md` (`title:`, `answer:`), not in `questions.yml` or `pages.yml`. The editor shows them as Question and Answer fields above the story; saving writes them with the story and refreshes the question index and homepage list. The story parser ignores the block, published snapshots freeze it, and the Changes panel diffs it with the body. Release pages have no front matter.
- Header: **Save** (save now; autosave still runs), **Changes**, **Commit** (commits only this page's own `content/...` and `public/...` folders with an editable message; shared files such as `questions.yml` and the homepage are left out; never pushes), Preview, Publish. Publication and build details sit under **Details**. With Changes open the chart list folds away; **Charts** in the panel brings it back as a third column.
- `server.py`: loopback service with Host/Origin checks. Previews live in `.editor-work/` (ignored).

## Data, refresh and publish

- **Which data.** `python3 -m editor pointer` (run by `scripts/release.sh jobs`) writes `collections/jobs/work/released.json` only after a complete, non-rehearsal run whose build hashes verify.
  The editor re-validates it on every open and falls back to scanning builds (newest reference month, then build time). Opening a draft
  adopts the newest eligible build; a build that arrives while it is open shows a banner and the draft stays pinned until "Refresh data".
- **Headlines.** Same-month rebuild: the curated edition is copied to `.editor-work/editions/` for the new build; accepted headlines whose chart
  spec changed become PROPOSED. New month: neutral titles; last month's headlines are not carried forward. The curated edition is never edited.
- **Publish** is one click: it saves, builds the exact draft and publishes it immediately (blocked if the data changed or a chart is unresolved; it asks first only when headlines are still PROPOSED or charts are unavailable). Preview remains for a look without publishing. It stages a full
  candidate, validates it, adds the immutable site-level `public/assets/<hash>/`, then atomically replaces
  `public/releases/<slug>/<YYYY-MM>/index.html` (the commit point) and writes that month's `status.json` (reference month, run/build IDs,
  content hash, times). It then freezes the edition in `content/releases/<slug>/<YYYY-MM>/` (`story.md`, `png-titles.json`, `edition.json`,
  `headlines.yml` when an edition file was used, and `build/` with the build's `manifest.json`, `charts/` and a fresh `SHA256SUMS`) and rewrites
  the latest edition at `public/releases/<slug>/index.html` and `library.html` (a copy of the newest month's pages with site paths one level shallower, no redirect) and `public/releases/index.json` (title, latest month, last published time and months, newest
  first), which the homepage and calendar read. Republishing a month overwrites that month only; a new month never touches an older one.
  A release with two or more published months gets an **Edition** dropdown at the right of the site header on its published edition and library pages (newest first, "(latest)" on the newest, own month selected; hidden with one month; never in drafts). The page bakes the months known when it was rendered and `public/site/editions.js` refreshes the list from `releases/index.json` on load, so older editions, which are never rewritten by a new publish, still offer newer months; if the fetch fails (file://) the baked list stays. There are no footer edition links.
- **`rebuild-site`** re-renders every frozen edition into `public/` using `content/releases/` for story, headlines and chart data (hashes verified), plus the current working tree for the chart YAMLs (`seq`, `section`, titles, jobs caption credit fields), `config.yml` library labels, `collections/jobs/R/hooks.R` and `public/site/`, so later edits to those change older editions on rebuild. Published times come from `edition.json`, never the clock, so rebuilding the same inputs preserves the publication time. The command also
  rewrites the indexes, and deletes `public/assets/<hash>/` folders no page
  references. Only this command prunes assets. Preview the site with `python3 -m http.server --directory public`.

For Jobs and CPI, start each section of the story with a Markdown level-two heading (`##`). Write its paragraphs, then insert its charts in reading order. Each figure keeps the measure, units and source. **Show title above this chart** adds `show-title` to that placement, after any window setting.

**Download PNG** opens a title field. It starts from the chart's own title; nothing is inherited from the section subhead. Use **Rewrite chart title** on a story card, in the chart picker or in the local preview’s graphics library to save an override across editions. The saved title replaces the chart's title on the page and in the PNG; clear it to restore the built-in title. Saved overrides live beside the story in `png-titles.json`. A title entered at download time applies to that image only. An empty download field exports without a title.
