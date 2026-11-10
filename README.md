# Dashboard_project

Self-contained economics release dashboard. See `docs/Jobs Day implementation.md` for the
specification and `jobs/README.md` for the release-day runbook.

Entry points (run from this directory):

    Rscript jobs/scripts/refresh.R --reference-month 2026-10 --release-date 2026-11-06
    Rscript jobs/scripts/build.R   --run-id <run-id>
    Rscript jobs/scripts/preview.R --build-id <build-id> --edition jobs/work/editions/<release-id>.yml

Requires `BLS_KEY` in the environment (refresh only). Build and preview never touch the network.

## Editor

Briefings are written in the local editor (`python3 -m editor`, setup and workflow in `editor/README.md`). The story source is
`content/updates/jobs/story.md`; the reader page `updates/jobs/` is generated and committed. The R release pipeline is unchanged.

## Working Questions homepage

`index.html` (styles `site/home.css`, script `site/home.js`) is the local entry point. The Monthly data link opens the
current jobs briefing at `updates/jobs/index.html` (URL `/updates/jobs/`); the Calendar box lists upcoming releases from the saved
calendar and links to `calendar/index.html`. Everything else is marked "On hold".

- Edition: `jobs/work/editions/jobs-2026-10.yml` (status: **draft**, assessment not written)
- Build: `build-20261106T133612Z-967a`; run `run-20261106T133604Z-339d`; reference month 2026-10
- Homepage label: "October 2026 data · Draft briefing" (edited by hand when the edition changes)

Generate the briefing (offline; no data pull):

    Rscript jobs/scripts/preview.R \
      --build-id build-20261106T133612Z-967a \
      --edition jobs/work/editions/jobs-2026-10.yml \
      --out updates/jobs \
      --home-url ../../index.html

Serve the repository root and open http://127.0.0.1:8766/:

    python3 -m http.server 8766 --bind 127.0.0.1 --directory .

Port 8765 serves `dashboard_mockups/` only. This is a local preview, not a publishing pipeline.

## Changing the look of the whole site

Edit `site/theme.css` (colors, fonts, radius, chart colors). The homepage reads it directly. Jobs pages read a copy in
their `assets/`, so after editing re-run the `preview.R` command above (no data pull). See `docs/DESIGN.md`.

## Release calendar

BLS and BEA schedules live in `calendar/` (imported once a year, refreshed by hand; no automation). See
`calendar/README.md`. The pages read `calendar/assets/calendar.js` (a script copy of `calendar.json` written by the build), so they also open directly from disk;
HTTP serving is still the usual preview.
