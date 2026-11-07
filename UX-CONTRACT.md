# Dashboard prototype behavior

Scope: local, buildless JavaScript exploration, not production publication. Visual intent: DESIGN.md.

## Evidence

Current user request: five questions, releases, calendar, shareable answers, restrained daily use with experimental alternatives. `dashboard_graphics_research/designer_followup_brief.md`: four locked question titles and reporter-ready evidence. `designer_codex_questions.md`: separate claims, data vintages, and reviewed interpretation. Audits describe candidate calculations and outstanding repairs, not currently validated outputs.

## Canonical UI Map

| Capability | Canonical owner | Source of truth | Allowed variants | Verification |
| --- | --- | --- | --- | --- |
| Navigation | app.js render, route, hashchange | This document | gallery/home/question/release/graphic/lab | Browser route checks |
| Date | app.js calendar | This document | read-only schedule with day-filter buttons | Month/day/empty checks |
| Scrollbar | styles.css global baseline | DESIGN.md | theme tokens | Narrow viewport and computed style |
| Toast | app.js announce / index.html status | This document | copy success/failure, download | Live status checks |
| Evidence | app.js evidenceCard / charts | Research briefs | six synthetic graphics | Shared ID and route checks |

## Routes and state

Each concept uses #concept/question/slug, #concept/release/slug, and #concept/graphic/slug. Hash URLs are a portable prototype mechanism; production should use canonical /dashboard/questions/slug/ pages rendered by Quarto with dated snapshots. No production workflow migration is performed here. Browser Back/Forward changes routes, title and focus. Opening a route focuses main and resets scroll. Month/day selection is transient, not citation state. Concept changes preserve the shared content model but return to that concept's home.

Copy link copies the current local prototype address. It does not deploy a public URL. Failure gives a manual address-copy instruction. Sample SVG downloads are explicitly labeled synthetic.

All six release walkthroughs and five answers reuse chart definitions. Home release affiliations are prototype navigation examples and not a finalized registry. Production must resolve chart ownership/dependencies against the original scripts.

## Data and recovery

All charts are deterministic synthetic examples, not live economic findings. Calendar dates are invented layout fixtures, labeled on every calendar and release page. Do not use them to schedule real activity. Empty dates/months show an explicit empty state. Invalid routes show a return link. There is no backend, asynchronous data fetch, loading state, authentication, or persistent mutation in this prototype. Clipboard failure is handled. No sensitive information or keys are used.

Production recommendation, not implemented: retain last validated chart after refresh failure; show source period, retrieval vintage, and pending status. Commentary review date never updates automatically with the data.

## Accessibility and locale

US English; schedule copy uses Eastern time. Native links/buttons, visible focus, document scroll, keyboard access, semantic headings, SVG names, chart legends, reduced motion, pause control. Decorative graphics are hidden from assistive technology. Calendar is a schedule/filter, not an ARIA date picker. No full WCAG certification is claimed. Full screen-reader testing remains a production task.

The four glass homepages reuse calendar(), release routes, and question routes. The Lab link opens a placeholder workspace; visualizations are explicitly deferred. Calendar agenda details appear after selecting a day in the compact glass variant.

## Root homepage (`index.html`)

| Capability | Canonical owner | Source of truth | Verification |
| --- | --- | --- | --- |
| Live destination | index.html Monthly data link | Selected edition `jobs/work/editions/jobs-2026-10.yml`, build `build-20261106T133612Z-967a`, generated to `updates/jobs/` (committed reader output; URL `/updates/jobs/`) | Link opens the briefing; briefing "Working Questions" link returns |
| Published label | `updates/jobs/status.json`, written only by an explicit editor Publish | site/home.js, site/calendar.js fetch it; baked labels in index.html and calendar/config/coverage.csv are the fallback | Draft autosave leaves labels unchanged; Publish updates both |
| Holds | index.html, site/home.css | DESIGN.md | Plain "On hold" text, no links, no pointer cursor |
| Lab motion | site/home.js | DESIGN.md | Pause/resume toggles `aria-pressed`; hidden and static under reduced motion |

The homepage label "October 2026 data · Draft briefing" is edited by hand when an edition is selected; there is no automatic "latest" discovery. The homepage makes no data API requests.

## Release calendar (`calendar/index.html`, homepage Calendar box)

| Capability | Canonical owner | Source of truth | Verification |
| --- | --- | --- | --- |
| Events | site/calendar.js, site/home.js | `calendar/assets/calendar.json` (built by `calendar/scripts/build.R`) | Counts match the build output; no agency requests |
| Covered label | calendar.json `covered`, `analysis_label` | `calendar/config/coverage.csv` | Link opens an existing page; label names period and status |
| Filters | calendar.js | Agency radios, "Covered here only" checkbox; all releases by default | Status line reports counts and empty results |
| Month/day | calendar.js | Previous/Next/This month buttons; day buttons filter the agenda | Transient, not citation state |

States: an unimported year says it was not imported (not "no releases"); an empty month, no filter matches and TBA
(a "Date to be announced" group) each have their own message; a load failure explains that the file needs HTTP. Times are
Eastern, from the agency, with no inferred times. Agency retrieval dates and the annual/manual update policy appear on the page.
The old invented calendar in `dashboard_mockups/` is unrelated.
