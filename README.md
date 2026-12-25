# Working Questions

Economics release briefings, ongoing questions, and interactive data visualizations built from saved BLS, BEA, Census, and Fed data. Each release or question snapshot is written in a local editor, frozen in the repository under `content/`, and published as static HTML under `public/` so the site can be regenerated offline at any time.

## The model

- **Collections (`collections/<name>/`)** produce frozen chart specs and CSV data. `refresh` (the only networked step) saves a raw vintage under `data/runs/` (gitignored; back up separately). `build` (offline) writes `work/builds/<build-id>/{manifest.json, SHA256SUMS, charts/<id>/{spec.json, data.csv, metadata.json}}`.
  - **Recurring release collections:** `cpi`, `jobs`, `pce`, `jolts`, `gdp`, `eci`, `productivity`, `ipums`
  - **Question-supporting collections:** `affordability`, `cex`, `immigration`, `inflation`, `rates`, `wageprices`
- **Briefings (`content/releases/<collection>/`)** are monthly/quarterly release pages with a `story.md` placing charts via `{{chart <collection>/<chart-id>}}`. Published editions are frozen under `content/releases/<collection>/<YYYY-MM>/` and served at `public/releases/<collection>/<YYYY-MM>/` (with `public/releases/<collection>/index.html` always mirroring the newest edition).
- **Questions (`content/questions/<slug>/`)** are dated snapshots (`<YYYY-MM-DD>/`) that can draw charts from multiple collections. Homepage placement and metadata live in `content/questions/questions.yml` and each `story.md` front matter.
- **Lab interactives (`content/lab/<slug>/`)** are self-contained data explorations (`completed-fertility`, `gdp-gdi`, `inflation-distribution`, `labor-market`, `labor-share`) with their own `lab.yml` and build/publish steps.
- **Release calendar (`calendar/`)** tracks BLS and BEA release dates and builds `public/calendar/assets/calendar.js(on)`.

## Layout

```text
.agents/skills/          project skills (mirrored in .claude/skills/)
.github/workflows/       GitHub Pages static deploy of public/
calendar/                release-calendar pipeline (R/, scripts/, config/, tests/, work/)
collections/
  _shared/               shared R helpers (registry, story, chartbook, theme, utils) and scripts/resolve.R
  _template/             scaffold for adding a new collection
  <collection>/          config.yml, charts/, R/, scripts/, tests/, support/, README.md, DECISIONS.md
content/
  about/                 about.md (source for public/about/index.html)
  lab/<slug>/            source HTML/CSS/JS, lab.yml, and frozen data for Lab interactives
  questions/             questions.yml + <slug>/{story.md, <YYYY-MM-DD>/} frozen snapshots
  releases/<coll>/       story.md, png-titles.json, edition.json, archive/, and <YYYY-MM>/ frozen editions
editor/                  local authoring UI and static site publisher (Python; see editor/README.md)
public/                  the deployed static website (served by GitHub Pages)
  index.html             homepage
  site/                  shared CSS, JS, fonts, and vendor libs (d3, Observable Plot)
  assets/<hash>/         generated fingerprinted asset bundle loaded by published pages
  about/, calendar/, lab/, questions/, releases/
index.html               root redirect to public/index.html for local file/root serving
```

## Run a release

Every release runs through one command, in three stages. The runbook is the `release` skill (`.claude/skills/release/SKILL.md`).

```sh
scripts/release.sh jobs 2026-12 --wait-timeout 600   # 1. wait for the agency, build, show the charts on this Mac
scripts/release.sh fallback                          #    in the background: charts go out alone after 20 minutes if the text is stuck
scripts/release.sh check jobs                        # 2. test the updated story.md against the new data
scripts/release.sh finish jobs                       #    publish the text, commit and push, or stop and say why
scripts/release.sh museum jobs                       # 3. update museum.workingmacro.org
```

Quarterly releases take `2026-Q4`, plus `--estimate advance|second|third` for GDP and `--estimate preliminary|revised` for productivity. Refresh needs network access and the keys in `~/.Renviron`; everything after it works offline from saved runs.

Each collection's runbook is `collections/<name>/README.md`. To write or edit a briefing locally:

```sh
python3 -m editor --open cpi    # or jobs, pce, jolts, gdp, eci, productivity; see editor/README.md for setup
```

Publish is one click in the editor. It writes `public/releases/<collection>/<YYYY-MM>/`, freezes the edition under `content/releases/<collection>/<YYYY-MM>/`, refreshes `public/releases/<collection>/index.html` and `library.html`, and updates `public/releases/index.json`.

## Rebuild the site from frozen editions

```sh
python3 -m editor rebuild-site
```

Regenerates every published release, question, lab, and about page in `public/` from `content/` offline, updates `public/assets/<hash>/` from `public/site/`, and removes unreferenced asset hash folders. Run this after editing `public/site/theme.css`, `style.css`, `renderer.js`, or chart YAMLs.

## Deployment (GitHub Pages)

Pushing to `main` runs `.github/workflows/deploy-pages.yml`, which publishes `public/` directly to GitHub Pages. All links inside `public/` are relative so the site works both at a project URL (`https://mtkonczal.github.io/working_questions/`) and from a custom domain or local disk. During beta, `public/robots.txt` disallows search-engine indexing; remove or relax it when launching publicly.

## Styling

`public/site/theme.css` is the single source for site colors, typography (`@font-face` files in `public/site/fonts/`), radii, and chart palette variables. `home.css`, `style.css`, and `calendar.css` consume those variables for layout. After editing files under `public/site/`, run `python3 -m editor rebuild-site` so published pages pick up the new asset bundle.

## Add a collection

See `collections/_template/README.md` for what a new collection supplies, and register it in `editor/pages.yml`.

## Tests

```sh
editor/.venv/bin/python -m unittest discover -s editor/tests -t .
Rscript collections/cpi/tests/run_tests.R
Rscript collections/jobs/tests/run_tests.R
Rscript collections/pce/tests/run_tests.R
Rscript collections/jolts/tests/run_tests.R
Rscript collections/gdp/tests/run_tests.R
Rscript collections/eci/tests/run_tests.R
Rscript collections/productivity/tests/run_tests.R
Rscript collections/immigration/tests/run_tests.R
Rscript calendar/tests/run_tests.R
```
