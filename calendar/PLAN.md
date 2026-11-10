# Release calendar implementation plan

Status: implemented November 6, 2026 (see README.md and the handoff in the session). This document authorizes no automatic jobs or publication.

## Objective and agreed decisions

Replace the homepage Calendar hold with a real, clickable release calendar covering the full published BLS and BEA schedules. Visually distinguish releases with analysis available on Working Questions.

- Import each year's published schedule once, normally around the start of the year. Bootstrap with the current year during implementation.
- Keep a manual refresh command for changed dates, additions, or a schedule that was incomplete at import. No recurring refresh job, browser-side agency fetch, or background polling.
- Save the schedule locally and display its retrieval date, separately for each agency if necessary.
- Show all releases by default. Offer a “Covered here only” filter.
- Use an accent color plus a visible “Covered here” label for covered releases. Other releases remain neutral and clickable.
- Keep calendar imports separate from downloading economic observations, running analysis, selecting briefing editions, and publishing the site.

Annual import captures the schedule published at that point; it does not guarantee that every release is finalized or that dates cannot change. Preserve TBA entries and provide official source links.

## Existing integration points

The working homepage is root `index.html`, with `site/home.css`, `site/home.js`, and shared `site/theme.css`. Its Calendar section is currently on hold. The existing jobs destination is `jobs/work/site-preview/index.html` and is labeled as a draft briefing.

Use these working files, not the invented dates or router in `dashboard_mockups/`. Preserve the jobs pipeline and other homepage sections. This plan supersedes the calendar hold only when implementation is complete; it does not activate other held areas.

Read `README.md`, `docs/DESIGN.md`, and `docs/UX-CONTRACT.md` before implementation. Apply the repository's frontend design skills when implementing the interface, and visually verify the rendered result.

## 1. Confirm and capture the official sources

Official entry points:

- BLS annual schedule: https://www.bls.gov/schedule/2026/ (substitute the requested year).
- BLS calendar feed: https://www.bls.gov/schedule/news_release/bls.ics
- BLS feed documentation: https://www.bls.gov/help/hlpiCAL.htm
- BEA release schedule: https://www.bea.gov/news/schedule/
- BEA next-year schedule: https://www.bea.gov/news/schedule/next-year

Build one adapter per agency. First inspect the live source structure and its year coverage. Do not assume the BLS ICS feed contains the complete requested year: compare it with the annual schedule. Prefer the structured feed only if it supplies the needed coverage; otherwise parse the annual schedule or its linked monthly listings. For BEA, resolve the requested year explicitly and reject a response showing the wrong year.

Import all published release types, not just the previously proposed macro shortlist. Exclude calendar decorations such as holidays. Preserve distinct releases sharing a timestamp, and preserve combined official release titles as one event unless the source supplies separate events. Unknown release types must remain visible.

For each attempt, retain UTC-stamped raw responses, source URLs, retrieval timestamps, checksums, and a parser/version identifier. Never overwrite an earlier snapshot. No API keys should be needed for these public schedules.

## 2. Normalize a small event table

Use R for acquisition and normalization, with a static JSON export for the site. Prefer existing project dependencies; add only what parsing requires.

| Field | Purpose |
| --- | --- |
| `event_id` | Stable identity across refreshes; use source UID when reliable |
| `agency` | BLS or BEA |
| `release_type` | Stable internal mapping key; preserve unmatched types |
| `official_title` | Original agency release title |
| `reference_period` | Source-stated month, quarter, year, or other period; nullable |
| `estimate_stage` | Advance, second, third, or other stage when explicitly identified |
| `release_date`, `release_time` | Published local date/time; nullable for TBA |
| `timezone` | `America/New_York`, with daylight saving handled correctly |
| `schedule_status` | Scheduled, TBA, or explicitly source-confirmed postponed/canceled |
| `source_url` | Official event/release link when supplied, otherwise official schedule |
| `retrieved_at`, `snapshot_id` | Provenance for the displayed schedule |

Keep publication date separate from reference period. Do not infer missing times as 8:30 a.m. or assign dates to TBA releases. Do not label an event “released” merely because its scheduled time has passed.

Where no source UID exists, base identity on agency, release type, reference period, and estimate stage rather than the scheduled date. Flag ambiguous matches for review instead of silently merging them.

## 3. Maintain coverage independently

Create a small, hand-maintained coverage configuration keyed by agency and release type. Each entry includes a display name, an available local analysis destination, and its reference period/status where relevant.

“Covered here” means a usable analysis destination on this site. A downloader in `tidyusmacro`, a sibling repository, or a planned page is not sufficient. Start with Employment Situation only if its existing destination is present and usable; add the other workflows when connected.

Coverage is a property of a release family, not evidence that a particular scheduled release has been analyzed. For a future jobs event, label the link “Latest available analysis: October 2026 · Draft” as appropriate, rather than implying a future briefing exists. Event-specific analysis links can be added later.

Changes to this mapping require only an offline rebuild, not a fresh agency download.

## 4. Validate and build without damaging the last good calendar

Proposed layout:

```text
calendar/
  PLAN.md
  README.md
  config/coverage.csv
  R/sources/bls.R
  R/sources/bea.R
  R/normalize.R
  R/checks.R
  scripts/import.R
  scripts/build.R
  tests/fixtures/
  tests/run_tests.R
  work/snapshots/<snapshot-id>/
  work/builds/<build-id>/
  index.html
  assets/calendar.json
site/
  calendar.css
  calendar.js
```

Finalize raw/build version-control exclusions during implementation. Preserve the selected static calendar assets needed to serve the site; do not depend on untracked local raw files at runtime.

The importer writes a candidate snapshot and validation report. Check agency/year coverage, parseable dates and times, unique identities, duplicate source rows, nonempty titles, and retained TBA entries. Compare event counts and month coverage against the source; unexplained empty results or large losses should fail loudly.

On a manual refresh, produce an explicit diff of additions, changed dates/times/titles, and missing events. Missing from a new response does not mean canceled. Require review of ambiguous matches and unexplained removals before selecting the candidate. Keep both agencies' prior good data if the combined build fails; never replace a valid calendar with a partial or empty result.

Build from an explicitly selected validated snapshot. Generate into a temporary destination, validate it, then replace the selected static output. Rebuilding the same snapshot and coverage configuration should produce the same calendar content.

## 5. Connect the interface

1. Replace the homepage Calendar hold with a short upcoming-events agenda and a link to `calendar/index.html`.
2. Build a full calendar page with month navigation, an agenda for the selected day/month, agency filtering, and “Covered here only.” Default to all imported releases.
3. Make every event accessible by click and keyboard. Details show the full title, agency, date/time in Eastern time, reference period when available, official source, and applicable local analysis link.
4. Reuse the existing theme. Use accent color and text to indicate coverage; check contrast and visible focus. Use ordinary links/buttons rather than treating the calendar as a date-entry widget.
5. Provide clear empty-month, no-filter-results, TBA, and year-not-imported states. An unimported year must not look like a year with no releases.
6. Display agency retrieval dates and the annual/manual update policy. Include a return link to Working Questions.

The browser reads only local static assets. Loading the homepage must not trigger imports or touch economic-data APIs.

## 6. Execution sequence and checks

Deliver in three reviewable steps:

1. **Data import:** implement both adapters, capture the current year's schedules, normalize and validate them, and inspect a sample against each official source. Verify full-year scope rather than assuming feed completeness.
2. **Offline build and coverage mapping:** generate the static event file; verify stable identity, change reports, coverage labels, valid local links, and retention of the last good output on failure.
3. **Site integration:** connect the homepage and full calendar; inspect desktop/mobile layouts, keyboard navigation, filters, simultaneous releases, TBA entries, and year boundaries. Update `README.md`, `docs/DESIGN.md`, and `docs/UX-CONTRACT.md` to describe the actual delivered behavior.

Meaningful parser fixtures should include rescheduling, missing time, TBA, multiple events at the same time, GDP estimate stages, unmatched release types, truncated responses, and a changed source layout. Test Eastern-time handling across daylight saving. Fixture tests and offline builds must not access the network.

Suggested command interface, to be implemented (these scripts do not yet exist):

```sh
# Annual import, or the same command for an intentional manual refresh.
Rscript calendar/scripts/import.R --year 2026 --agencies bls,bea

# After checking the import report, build from that exact snapshot.
Rscript calendar/scripts/build.R --snapshot-id <snapshot-id>

# Offline regression checks.
Rscript calendar/tests/run_tests.R

# Preview the integrated site from the repository root.
python3 -m http.server 8766 --bind 127.0.0.1 --directory .
```

At the next annual rollover, import the next year and retain the prior year's schedule for navigation. If the agency has not published the requested year, report that fact rather than fabricating dates or substituting another year.

## Completion criteria

- Both agencies' full published schedules for the selected year are represented, with documented source coverage and no invented dates.
- All events are clickable; covered releases have both an accent and a text label, with working analysis links that disclose the actual briefing period/status.
- Homepage and full calendar work from saved assets without agency requests.
- Annual import and manual refresh are documented; no recurring automation is created.
- Failed imports/builds preserve the last good calendar, and source snapshots remain traceable.
- Tests, source spot checks, and rendered UI checks are recorded honestly in the implementation handoff.

Public hosting, calendar subscriptions/exports, reminders, automatic analysis runs, and publication remain separate future work.
