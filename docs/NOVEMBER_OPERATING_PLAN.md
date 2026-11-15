> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.

# November dashboard operating plan

**Superseded implementation architecture:** Mike subsequently required a self-contained project with sibling `jobs/`, `cpi/`, and `pce/` folders. See [Jobs Day implementation.md](Jobs%20Day%20implementation.md) for the current coding handoff, selected chart scope, and acceptance tests. The external-repository adapter architecture and earlier lineup below are historical proposals, not instructions to implement. The editorial workflow remains relevant.

Proposed November 5, 2026. This is a planning document, not an implemented pipeline or an approved empirical specification.

## Product decision

Build Mike's release briefing and supporting chart library incrementally through November. Start with the Employment Situation. Preserve the four locked question titles in `dashboard_graphics_research/designer_followup_brief.md`; release pages can feed those question pages later through shared chart IDs.

The main jobs page should contain a dated assessment, three short findings, and approximately six charts in a deliberate order. Six is an editorial target, not a rule that forces weak evidence onto a page. Maintain a stable core for month-to-month comparison and reserve one or two positions for the current story. Surface contrary evidence when it changes the interpretation.

Use three distinct destinations:

- **Latest briefing:** the small, curated release page with Mike's reviewed interpretation.
- **Chart library:** a public, secondary page linked discreetly from the footer and release-page bottom. Search/filter by release, topic, and status; show titles and dates before loading chart images. It is discoverable, not confidential.
- **Release archive:** dated copies of published briefings, preserving the charts, titles, data vintages, and methods actually used then. Git history alone is not a reader-facing archive.

Keep unfinished experiments in the local review workspace. Public library charts must pass the same methodological and visual checks as featured charts. A chart removed from the main page remains in the library. A chart withdrawn for error retains its permalink with a correction notice, rather than remaining available without qualification.

## Tomorrow's rehearsal and release

The BLS calendar lists November 6, 2026 at 8:30 a.m. Eastern for the October Employment Situation: https://www.bls.gov/schedule/2026/11_sched_list.htm. Recheck before release.

**Before release:** select a provisional jobs lineup, identify exact inputs and existing scripts, freeze definitions, and run against the last available vintage. Render a local preview and test stale-data rejection. Record which charts depend on files that may arrive after the headline release. Do not treat existing mockups or an audit's “ready” label as a successful pipeline rehearsal.

**At Mike's 8:31 request:** fetch available release inputs into a new timestamped run, validate the reference period and coverage, rebuild eligible charts, and present a short change report with the preview. The report should state what changed, revisions to prior months, what failed, and what is waiting for another source. 8:31 is the start trigger, not a promise that every source or chart is ready within one minute.

**Editorial pass:** Mike chooses what stays, moves to the library, or needs a new calculation. The assistant proposes revised titles and a short assessment based on the validated results. Update chart selection and prose together. Title edits do not require another data pull. Adding a chart should reuse the frozen run wherever possible. Changes to samples, weights, models, smoothing, or identification assumptions require an explicit decision.

**Publication:** publish the reviewed bundle, then preserve its dated snapshot. Keep the previously reviewed public page intact while the next one is being prepared. A corrected publication receives a new version and a visible correction note when substantive.

**Afterward:** record failures, manual interventions, and one improvement to make before the next release. Avoid redesigning the system during the release window.

## Proposed first jobs lineup

The slots below are proposals, not six verified current graphics. Select only those whose inputs and calculations pass rehearsal.

1. Payroll momentum and revisions: distinguish this month's result from changes to the recent path. The existing revisions scraper needs repair and maturity flags.
2. Industry breadth or cyclical-industry employment: test whether weakness is spreading. Preserve the audited pre-pandemic classification and expose coverage; detailed series may lag.
3. Job-finding and separation hazards: distinguish difficulty getting a job from increased job loss. Existing candidate X1.
4. Unemployment-change decomposition: show contributions and the population/sample-margin residual. Existing candidate X2; retain the accounting check.
5. Labor-force participation or employment-to-population context: choose a defined population and a comparison that adds to the flow charts. Exact selection remains open.
6. Wages and hours: choose one validated view of earnings momentum or labor demand. Do not describe nominal earnings as purchasing power before matching inflation data exist.

Include a small factual headline strip if useful to orient readers. Original analysis remains the reason to visit. Do not fill this page with lagged IPUMS, JOLTS, or NY Fed material presented as new jobs-report evidence. Such material can appear in a clearly dated context section or library.

## Avoid the 100-chart maintenance trap

Separate placement from refresh policy. A chart can be off the main page and still be routinely refreshed.

| State | Display | Refresh policy |
|---|---|---|
| Featured | Current briefing and library | Every eligible release |
| Reserve | Library; available in release review | Every eligible release, initially about 6–10 jobs charts |
| Dormant | Library with last observation and last refresh dates | On request |
| Retired or superseded | Historical entry with explanation and replacement link | Frozen |
| Draft | Local working preview | As needed; not publicly served |

Derive featured status and whether a chart has ever been featured from published editions rather than storing duplicate flags in the registry. Preserve every chart's definition and published versions without promising perpetual updates. The routine review opens with featured charts, notable reserve changes, and failures. Show the full library only when requested. Describe reserve flags as prompts for inspection, not validated economic signals unless their rules have been established.

## Minimal implementation proposal

Use R for pulls, transformations, and ggplot output; Quarto for static pages; GitHub Pages for hosting. GitHub documents custom Actions workflows for static site generators: https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages.

Revised repository layout after discussion with Claude Opus 5.5 (`co-developer`):

```text
charts.yml                    # Definitions, source dependencies, methods, refresh policy
releases.yml                  # Tracked releases and expected input periods
questions.yml                 # Questions, reviewed notes, pinned published evidence
R/run_release.R               # Retrieve and validate a new input snapshot
R/build.R                     # Render from a frozen run; no network access
R/adapters/                   # Explicit adapters for selected existing chart scripts
R/checks.R                    # Data and economic validation
R/publish.R                   # Assemble reviewed edition and permitted public artifacts
work/runs/<run-id>/            # Frozen inputs and manifest; excluded from git
work/builds/<build-id>/        # Rendered charts, aggregate exports, exact code provenance
work/editions/                 # Editable draft lineup, titles, and assessment
work/preview/                  # Local review output
public/charts/<id>/<build-id>/ # Published image, aggregate CSV, and metadata
public/editions/<release>/     # Versioned editions pinning exact chart artifacts
site/                         # Quarto templates for briefing, questions, library, archive
renv.lock                     # Reproducible R environment
```

Keep restricted microdata and credentials outside the public repository. Commit small publishable aggregates and manifests; establish durable storage and backups for locally retained published-run inputs before promising historical rebuilds. Gitignored does not mean disposable. Temporary CI artifacts are not the archive. Deployment must explicitly include only reviewed public artifacts and rendered pages, never the entire working directory.

A run freezes retrieved inputs. A build freezes the outputs of calculations and rendering against those inputs. An edition chooses exact chart artifacts and adds reviewed interpretation. A title or code correction can create another build without another data pull. Each build has a unique ID and a manifest hashing its inputs, exact code (including needed uncommitted and untracked files), method versions, render parameters including image titles, and dependency versions. Published editions pin artifacts rather than floating to the latest build. Question pages retain reviewed evidence until explicitly updated.

Keep the existing research repositories in place. Start with explicit adapters for a small selected chart set, declaring input paths, output paths, and aggregate export tables. Do not intercept plotting/download functions generically or assume `plot$data` contains all layer data. Some legacy scripts fetch internally or rely on globals; they cannot be advertised as offline-rebuildable until a small explicit adaptation and an offline rebuild have passed. Proposed changes to external research scripts remain separate implementation decisions. Preserve empirical definitions and do not copy entire pipelines into a competing maintained version.

Each chart needs a stable ID, source series/table IDs, dependency list, units, SA/NSA status, population and weights, transformation definition, script, method version, and refresh policy. Each published instance additionally records observation dates for every dependency, retrieval time, source vintage where supplied, input hashes, code commit, reviewed title, and editorial review time. A changed method gets a recorded version; a materially different estimand gets a separate chart identity.

Keep neutral chart names separate from release-specific interpretive headlines. Never update the date on an old interpretation and imply it was reviewed against new data.

**Separate fetch, calculate, render, review, and publish.** Rendering must not silently retrieve newer data. A shared chart ID supplies question pages, release pages, and library entries. A failed refresh cannot overwrite validated outputs. Missing featured inputs must be resolved or explicitly excluded with disclosure before publication; an optional failed library chart need not block an otherwise coherent briefing.

## Data readiness is the first engineering task

Use the BLS API as the primary release-day source, consistent with Mike's experience retrieving data immediately. The earlier draft inferred a blanket one-day delay from https://www.bls.gov/bls/api_features.htm; that inference is withdrawn. Check the expected reference period and coverage for each required series in the actual response. If an input is not yet current, retry with bounded backoff and report it as pending. Retain input snapshots. Any alternative release-table or downloadable-file route must be tested for matching definitions before use; it is a fallback, not a prerequisite for API-first operation.

Check target reference month, duplicate and missing periods, panel coverage, numeric parsing, revisions, and source identities before chart generation. Economic checks must cover units, nominal versus real measures and deflators, populations, weights, seasonal adjustment, averaging versus annualization, and additive identities. Large changes trigger investigation, not automatic rejection. Mixed-period inputs must be joined according to an explicit rule and visibly dated.

Cross-check the headline figures and revisions against the actual release. Inspect output images for clipping, misleading scales, stale annotations, and inconsistent dates. If retrieval fails, report what is missing; never stamp cached data as newly refreshed.

## November rollout

| Stage | Deliverable | Acceptance condition |
|---|---|---|
| November 5–6 | Jobs pilot and operating log | One frozen run produces an inspectable briefing; missing inputs are explicit |
| Following days | Stabilize jobs; replay November 3 JOLTS if useful | Rebuild the same run without new downloads; label retrospective work honestly |
| Each subsequent release | Apply the same intake, preview, review, archive loop | Every tracked release has a status entry, even if no chart is yet supported |
| Midmonth | CPI pilot plus library lifecycle | Promote/demote charts without deleting history or editing plotting code |
| Remaining November releases | Expand to PCE, GDP, and other existing coverage as their actual calendars permit | Reuse the workflow while preserving source-specific methods |
| Month end | GitHub publication rehearsal and December runbook | Publish a reviewed bundle, restore a previous version, and reproduce an archived chart |

“Every data release” should mean every release Mike tracks passes through intake, not that every federal series needs a new page in November. Start the tracking list with existing release coverage and log unsupported releases rather than inventing analytical content. Verify official schedules before assigning dates. The chart backlog is separate from the engineering to-do list.

Measure time to first usable preview, time Mike spends reviewing, failures/manual interventions, and whether archived results rebuild. A reasonable initial editorial target is roughly ten minutes to review the existing lineup, excluding new research. Revise that target based on observed November releases.

## Consultation status

Reviewed the local designer proposals, locked-question brief, mockup README, design record, and relevant research-audit entries. No empirical pipelines were run, data refreshed, website implemented, or publication performed in preparing this plan.

The requested discussion has now occurred using the Herdr skill returned by `herdr --skill`. After Mike confirmed this was a Herdr session, live discovery identified the current Dashboard_project Codex pane despite missing shell context variables. Claude Opus 5.5 was launched as `co-developer` in adjacent pane `wB:p2`; its startup display and response confirmed the model.

Claude reviewed the plan and reported inspecting existing jobs scripts, finding internal downloads, global dependencies, fixed output paths, image-embedded titles, and a revisions-cache fallback. These are code-review findings, not execution tests. We discussed and agreed on separate runs/builds/editions, explicit chart adapters instead of generic function interception, stable chart IDs, and publication-derived featured status. Codex additionally requires offline-rebuild verification before declaring a chart ready and complete render/code provenance in build manifests. No production scaffold, research-script changes, data refresh, or deployment was performed in this consultation.
