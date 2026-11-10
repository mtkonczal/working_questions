> Paths in this document predate the November 2026 restructure (`collections/`, `public/`, `content/releases/`); see the root `README.md` for the current layout.

# Jobs Day implementation

Implementation handoff for coding models. Prepared November 5, 2026 for Mike Konczal.

**Status:** specification only. No production code has been written or migrated, no data refreshed, and no offline rebuild or deployment verified during preparation. Code-review findings below concern the existing working tree, not tested runtime behavior.

## 1. Essential requirement: this project is self-contained

Everything needed to operate the dashboard must live under `Dashboard_project`. Organize the project by release: `jobs/` first, then sibling `cpi/`, `pce/`, and other release folders. “PC inflation” is interpreted as PCE inflation.

This supersedes the earlier recommendation to retain a runtime dependency on the jobs repository. The old repository may be read during the one-time migration:

`/Users/mtkonczal/Documents/GitHub/BLS-CPS-Jobs-Numbers/`

After migration, fetching, calculating, rendering, reviewing, archiving, and publishing the jobs briefing must work without that folder. No symlinks, absolute source paths, packages loaded from external local research checkouts, fallback cache paths, or implicit dependencies on an existing R session. Normal installed software, pinned third-party packages, official data sources, and credentials supplied through environment variables remain permissible dependencies. A custom package such as `tidyusmacro` may be installed from a pinned remote revision or a source tarball retained inside this project, with provenance and applicable license preserved. Neither its lockfile nor setup instructions may require a tarball or development checkout in the old GitHub folders.

Selected local copies become the maintained dashboard implementation. Leave the old repository unchanged. Do not build synchronization between two maintained copies. Record provenance once, then version changes here.

## 2. Product and editorial workflow

Mike comments on releases in real time. He will request a refresh shortly after release, typically at 8:31 a.m. Eastern, inspect the graphics, change the lineup, and review new titles and commentary. The process is collaborative, not an unattended publishing system.

The public jobs page should normally contain about six graphics, a dated assessment, and a few short findings. This is an editorial target, not a requirement to fill six slots with unvalidated charts. Keep a small routinely refreshed reserve set. Maintain a discreet public chart-library link and dated editions of past briefings.

Required sequence:

1. Fetch new data into a new run and validate actual reference periods and coverage.
2. Build eligible graphics from that frozen run and produce a concise change report.
3. Preview the proposed lineup locally. Report unavailable or failed charts clearly.
4. Mike chooses what to feature, remove, add, or change. Propose titles; do not present unreviewed interpretations as his judgments.
5. Rebuild titles or graphics against the same inputs where possible. New required inputs create a new run with recorded lineage.
6. Assemble a reviewed edition and preserve its exact chart artifacts. Keep the previous reviewed public edition until replacement is ready.

The 8:31 request starts the process. It is not a guarantee that all series and outputs are available within a minute.

For the November 6 pilot, use only charts that have passed the relevant checks by release time. This handoff does not replace or disable Mike's existing workflow or instruct the dashboard to invoke it. If the new module is not ready, report that plainly and preserve the existing workflow untouched. Capture a timestamped release run as soon as practical: a later API pull can contain revisions and cannot be assumed to reproduce the original release vintage. Do not backdate a retrospective run.

## 3. Directory ownership

Use this as the target layout. Avoid creating empty infrastructure for every future release or migrating the old repository wholesale.

```text
Dashboard_project/
  Jobs Day implementation.md
  README.md                         # Root entry commands and prerequisites
  renv.lock                         # One pinned R environment initially
  jobs/
    README.md                       # Release-day runbook and failure recovery
    charts.yml                      # Stable IDs, methods, sources, refresh policies
    config.yml                      # Release defaults, display settings; no credentials
    PROVENANCE.md                   # Source files/hashes and migration departures
    DECISIONS.md                    # Empirical choices and unresolved questions
    R/
      sources/                      # Explicit source retrieval
      calculations/                 # Transformations against supplied inputs
      charts/                       # Local plot/table rendering
      checks.R                      # Input and economic validation
    scripts/
      refresh.R                     # Network-enabled new run
      build.R                       # Offline calculations and chart build
      preview.R                     # Offline local page assembly
      publish.R                     # Assemble local reviewed publication bundle
    support/                        # Local lookup tables and static source inputs
    data/runs/<run-id>/              # Immutable input snapshots and manifest
    work/builds/<build-id>/          # Images, aggregate CSVs, provenance, change report
    work/editions/<release-id>.yml   # Editable lineup and interpretation
    work/preview/                   # Rendered draft
    published/
      charts/<chart-id>/<build-id>/  # Immutable approved image/CSV/metadata
      editions/<release-id>/v1.yml  # Exact artifact references and reviewed text
    tests/                          # Meaningful fixtures and acceptance checks
  cpi/                              # Future independent release module
  pce/                              # Future independent release module
  shared/                           # Only genuinely shared theme/page helpers
  site/                             # Quarto templates and generated page sources
  _site/                            # Generated deployable site only
```

An executing script resolves the project root explicitly and uses project-relative paths. It must not rely on whatever working directory an interactive R session happens to have. `jobs/` may depend on root `shared/` and the root dependency lockfile, but must not depend on a future CPI or PCE module to run jobs-day nominal calculations.

Keep economic transformations and source-specific coverage rules in their release folder. Share small manifest/hash/path utilities when genuinely reused, alongside theme and page helpers; do not prebuild a generalized economic-data framework for hypothetical releases. Future cross-release charts must declare versioned local dataset dependencies and a home release. They must not source another module's interactive script or mutate its data. Preserve the current design research and mockups where they are. Their synthetic figures and invented calendar fixtures must never enter production output.

Use an explicit Quarto render list and resource allowlist. Rendering from the root must not discover arbitrary research documents or copy runs, scratch files, and unpublished builds into the website. Pin fonts or document portable substitutes for reproducible chart rendering.

Credentials come from `Sys.getenv()` and must never be logged, hardcoded, or committed. Do not import `.Renviron`, `.Rhistory`, `.DS_Store`, agent configuration, unrelated writing drafts, or the source repository's `.git` directory.

## 4. Scope: migrate outputs, not numbered scripts wholesale

One legacy script can produce several distinct charts. Give each adopted output a stable descriptive ID with a `jobs-` prefix. Preserve the source filename and output mapping in provenance; do not use ambiguous C#/X# audit numbering as production IDs.

### Initial candidate lineup

| Candidate ID | Existing source | What to preserve / resolve |
|---|---|---|
| `jobs-headline-revisions` | `01_initial_tweet.R`, loaders in `00_run_monthly.R`, revisions scraper | CES changes in thousands; first/second/third estimates distinct from currently revised levels; verify current coverage of both panels |
| `jobs-prime-age` | `03_lfp_epop.R`, paired output | Ages 25–54, SA, 2019 benchmark and 2022 display start; two series `LNS11300060`, `LNS12300060` |
| `jobs-industry-composition` | Proposed default: monthly `graphics/04_health_care.png` from `04_health_care_gender.R` | Preserve health/social-assistance, specified blue-collar basket, and residual jobs; record 2025 display/annotation settings. Confirm the selected output and dates in DECISIONS before adapting; gender/share alternatives use different baselines |
| `jobs-unemployment-reasons` | `09_unrate_by_type_ahe.R` and `unemployment_rate_by_type()` | Category contributions relative to the labor force; helper computes 2024 means, caller sets display start to 2023. Preserve both separately and verify source series definitions during migration |
| `jobs-wage-momentum` | `09_unrate_by_type_ahe.R`, `three_six_wages()` | Nominal AHE `CES0500000003`; 1-, 3-, and 6-month compounded annualized changes; do not label real wage growth |
| `jobs-flow-contributions` | `10b_flows_deep_dive.R`, `scripts/flows_data.R` | Exact unemployment-rate change decomposition, including denominator effects and population/sample residual |

These are provisional defaults for an inspectable preview. Mike can substitute duration for unemployment reasons and transition rates for the flow decomposition. Record that editorial choice without silently changing either chart's definition. No candidate is already certified runnable.

Keep `16_jobs_chart.R` as a supplementary table/reference. It already uses a targeted series pull; importing the whole CES flat file is not required for that table. Preserve legitimate missing wage entries separately from unexpectedly missing employment inputs.

### Reserve and deferred material

- Reserve candidates: unemployment durations (`11`), youth (`07`), native-born NSA comparisons (`08`), demographic comparisons (`12`), other composition/gender charts (`04`), blue-collar trend comparisons (`05`), and a second flow diagnostic. Register/migrate these as needed rather than making them all launch requirements.
- Hold cyclical industries (`13`) and wage dispersion (`14_wage_dispersion.R`) for explicit sample and coverage review.
- Openings versus unemployed (`15`) belongs to JOLTS or clearly dated cross-release context. It must not appear as wholly new jobs-release evidence.
- Benchmark revisions, tech-sector studies, stationary-flow calculations, Minard illustrations, and transition-matrix presentations are research extensions. Preserve their existence in the migration inventory; do not automatically run them each month.
- `old scripts/`, older `flows/`, and `BLS-CES-Wages/` are historical references, not dependency bundles to import. Social-media variants may come later.

## 5. Migration procedure and empirical safeguards

First inventory the selected outputs, their source files, function dependencies, series, static files, and current assumptions. The source working tree contains modified and untracked code; a Git commit alone does not identify what Mike currently uses. Record hashes of the actual imported files, source commit where available, dirty state, copy date, and needed untracked files. Preserve a verbatim local reference snapshot of selected files before adapting them, without importing unrelated files or secrets. Keep migration changes distinguishable from later fixes in provenance and version control. Check whether this project is already a Git repository; establish local version control and ignore rules if absent, without pushing remotely or changing the original repository.

Restore packages from pinned dependencies rather than loading development code from a sibling research checkout. Record the actual owning package and version for each imported helper. Save a dated local copy of any package-supplied industry lookup used in the analysis. If the Python revisions scraper is retained, provide a pinned Python dependency specification and reproducible environment setup inside this project as well as `renv.lock`; do not assume the user's global Python installation supplies it.

Migrate only needed calculations and helpers into this project. Make inputs, configuration, and outputs explicit. Avoid generic interception of download functions or `ggsave()`, and do not assume `plot$data` contains all data used in a layered plot. Export declared aggregate tables directly from the calculation layer.

Moving code and separating I/O is authorized by this handoff. Changing samples, weights, benchmarks, smoothing, sector definitions, model specifications, or identification assumptions is not. Record any proposed empirical change in `jobs/DECISIONS.md` and obtain Mike's decision before implementing it. Routine caption corrections and input validation should be documented but do not require a new permission cycle.

Replacing the fixed retrieval end year with the explicit requested reference period is authorized routine maintenance. Retrieval start years and estimation windows are distinct: do not extend the cyclical-industry estimation sample as a side effect of centralizing downloads.

Reproduce the selected calculation against fixed inputs first. Where no historical raw vintage exists, do not claim to reproduce an old published image exactly. Instead compare the imported original calculation and the adapted calculation against the same fixed inputs, disclose that limitation, and retain any old image separately as a historical reference. Run reference calculations in disposable scratch under this project with redirected output and explicitly supplied inputs. If separating retrieval from reference calculations requires a harness, record exactly what was changed and preserve the calculation statements. Do not run the original monthly driver against its existing output folder to establish a baseline.

### Findings the implementer must account for

| Finding from code review | Required treatment |
|---|---|
| Runner supplies unemployment history from 2011; `13` describes a 1991–2019 regression window | Hold chart pending decision on intended sample. Extending history changes estimation; do not silently “fix” it |
| `13` unconditionally drops the newest CES month and joins by industry name | Review industry identity, coverage, and intended last-month rule before adoption |
| Revisions scraper failure permits cached CSV use | Validate reference month, estimate maturity, columns and values; mark stale input pending rather than fresh |
| `16` overwrites global `ces_data` with its smaller API panel | Isolate objects and require explicit data arguments; never reuse this panel as detailed-industry coverage |
| Many scripts download when sourced, and some rely on objects set by earlier scripts | Separate retrieval from calculations locally; a title rebuild must not access the network |
| `draw_u_duration()` uses a 2019 benchmark/display from 2017, while `11` uses 2024/display from 2022 | Match the selected current chart; helper substitution is not empirically neutral |
| Four-flow chart divides by current LF; newer flow code uses origin-stock hazards and an exact decomposition | Keep distinct IDs and definitions. Retain reconstructed LF = E + U where used for the identity |
| Flow reconciliation prints but does not enforce source quality; decomposition identity uses a residual | Check source completeness and reconcile stocks independently; report residual size. Passing an algebraic identity alone is not data validation |
| Employment-to-unemployment transitions are labeled “layoffs” in some flow charts | Use accurate transition labels; these are not a direct layoff measure |
| Diffusion index above 50 is titled as a majority of industries gaining, despite half weight for unchanged industries | Correct the interpretation; do not infer the share strictly gaining from the index alone |
| National Sahm helper takes fractional rates but unused trigger/gap fields use 0.5; plotted reference is 0.005 | Distinguish helper-unit bug from plotted line. Document unrounded input and calendar gaps before adoption. Earlier X18/state-chart attribution was incorrect |
| Wage-dispersion saved export has only three industries despite roughly 250 in the label | Hold for coverage review; inspect coverage over time, not just the newest date |
| Wage chart suppresses equal adjacent values after reshaping | It avoids duplicated bars but can also hide a genuine equal change in the next month. Use explicit one-row-per-month bar data and test that case |
| Titles assert old interpretations or refer to 2025; some pull end years are fixed at 2026 | Separate editorial text and configurable release period from code. Do not automatically renew an old claim |

Keep SA/NSA, nominal/real, population universes, units, weighting, annualization, pandemic exclusions, baseline dates, and missing-month treatment explicit. A comparison against a trend or political date is descriptive unless a separate identification strategy supports more.

## 6. Data runs, chart builds, and reviewed editions

**Run:** one frozen retrieval attempt or coordinated retrieval batch. Store source response or lossless normalized input, series identifiers, source URLs, retrieval timestamps, per-series observation coverage, expected reference period, validation results, and hashes. Never record credentials in request metadata. Use a new run for a later refresh; do not overwrite an earlier run. Save incomplete attempts with their status.

**Build:** calculations and graphics from exact runs plus code and render settings. Use a unique build ID and a manifest identifying the run(s), source files and hashes, method versions, R/package versions, static inputs, and render parameters including baked-in titles. Store an explicit aggregate CSV and metadata for each chart. Code provenance must cover actual working files, not merely HEAD.

**Edition:** ordered chart references, exact build artifacts, titles, assessment, review status, reviewed timestamp, and publication version for a specific release. Start each new release as a draft. An edition can reference different observation dates only deliberately, with each clearly disclosed. Published editions pin exact artifacts; neither archives nor question-page evidence float automatically to an unreviewed build.

Default to one run per edition. Corrections and delayed inputs may require explicit additional run references. Do not hide that complexity by relabeling old inputs with the latest retrieval timestamp.

The registry stores chart definition and maintenance policy. An edition determines whether a chart is featured. Derive “ever featured” from publication history rather than maintaining a duplicate flag.

Every chart that has appeared on the public page remains discoverable in the library or archive. Removal from the main page does not delete it. Dormant charts show their last observation date. Withdrawn charts keep a correction notice and link to any replacement. Public artifacts and published-edition manifests are immutable; generated latest/library indexes can change. Previously published historical images whose underlying runs cannot be reconstructed must be marked as such, not given invented provenance.

Keep unpublished research and drafts out of deployment. Maintain backups of the inputs and code needed for published builds; gitignored data are not disposable. Initial retained inputs live inside this project. Do not introduce external archive storage as a requirement without revisiting the self-contained requirement with Mike.

Ignore `jobs/data/runs/`, `jobs/work/`, migration scratch, restored environments, and generated `_site/` in Git. Track maintained code/configuration, dependency specifications, support inputs suitable for distribution, and approved publication artifacts. Any run or code snapshot referenced by a published build is protected from pruning. Publication must verify that referenced inputs and provenance are retained. Do not automatically prune other runs during the pilot. Backup instructions must include the retained gitignored inputs, not just a Git push.

## 7. Source refresh and failure behavior

- Use BLS API access through `Sys.getenv("BLS_KEY")` as the primary route. Do not assume a blanket one-day delay. Validate the actual returned reference month for every required input.
- Separate jobs-series retrieval, revisions retrieval, and any detailed CES file retrieval. One slow or unavailable optional source must not prevent an inspectable partial preview.
- Retrieve the registered series and full required history for the selected maintained charts. Each retrieval start is explicit: retain history used by baselines, ranks, lag calculations, and estimation even when it is outside the displayed window. For example, prime-age needs 2019 and flow ranks use history since 1994. Do not trim history simply to speed a pull. Reuse a response within a run. Respect provider limits with explicit chunking, bounded retries, and logged failures.
- A chart requiring missing or stale inputs is pending, not current. Preserve its last published version with the old date; do not silently substitute it into a new edition.
- A preview can be incomplete. Publishing requires every selected chart to pass checks, or an explicit reviewed lineup change excluding it. Optional reserve failures do not invalidate unrelated charts.
- Warn on unusually large valid economic changes for human inspection rather than rejecting them solely for magnitude.
- Known historical gaps must be explicit. Do not interpolate them or let row-based lags treat two months as one. Different series can legitimately have different availability schedules; do not impose one global latest-date check.
- Revisions checks must consider which estimates should now exist, not only the newest row date. A revisions feed can include the newest first estimate while still lacking newly revised earlier observations.
- Render and preview operations never fetch data. On failure, retain the last valid published output and return a clear status with the affected input/chart.

## 8. User-facing entry commands to implement

These are proposed interfaces, **not commands available today**. The implementing model may simplify arguments while preserving the separation and documenting exact runnable commands in both READMEs.

```sh
# Run from Dashboard_project. Reference month is distinct from release date.
Rscript jobs/scripts/refresh.R --reference-month 2026-10 --release-date 2026-11-06
Rscript jobs/scripts/build.R --run-id <run-id>
Rscript jobs/scripts/preview.R --edition <draft-edition-path>
Rscript jobs/scripts/publish.R --edition <reviewed-edition-path>
```

The refresh command prints the new run ID and status. Build prints artifact locations and a short report: current versus prior published values, historical revisions, unavailable charts, and review items. Preview opens or provides a local page path/URL using only local assets. Publish assembles a local reviewed bundle and dated edition; it does not push to GitHub or enable scheduled publication. Remote hosting is a later step.

On the first run, label comparisons to a prior dashboard edition as unavailable. Ordinary changes within the current source history remain calculable but are not vintage revisions. Preserve the existing revisions CSV during migration as a dated, hashed input with its actual source/retrieval metadata; it is historical evidence, not proof of current freshness. Compare vintages only where compatible retained snapshots exist.

Document how to edit the draft lineup and titles without changing plot code, regenerate from the same run, and recover a prior edition. A title already baked into a PNG must be rerendered from frozen data so downloaded images agree with the page.

## 9. Implementation phases

1. **Inventory and provenance.** Verify current source files, dependency ownership, imported static inputs, and exact definitions. Identify decisions and demonstrate the proposed local paths. Do not move the original files.
2. **One complete example.** Start with the prime-age paired chart: two API series, fixed input snapshot, calculation, chart, aggregate export, draft page, title change, and offline replay. This is an engineering starting point, not a claim that it is the most distinctive public chart.
3. **Remaining core candidates.** Add headline/revisions, composition, reasons, nominal wages, and one flow diagnostic incrementally. Add the supplementary table separately. Each chart passes parity and freshness checks before inclusion.
4. **Library and edition history.** Demonstrate featuring, removing, retaining, correcting, and restoring a chart. Render a compact briefing and secondary library. Preserve stable chart IDs across views.
5. **Portability and handoff.** Test from a fresh project copy with the old jobs folder unavailable; pin dependencies; write the release runbook and actual validation report. Only then claim the module is self-contained.

If preparation time is short, reduce the adopted chart set. Do not skip tests and claim six ready charts. Progress on independent charts while waiting for empirical decisions about held material.

## 10. Acceptance tests

Write focused tests of economic correctness, failure handling, and the workflow. Do not create tests that simply mirror implementation. The final report must name tests actually executed and distinguish static checks from runtime tests.

| Test | Evidence required |
|---|---|
| Original unchanged | Before/after source-file hashes and Git status show no implementer changes to the original jobs repository; do not stage, revert, or clean the user's existing changes |
| Self-contained execution | Copy project to a temporary clean directory; run selected jobs workflow without access to original jobs repo or its caches. Use a sandbox/container or equivalent restriction; do not rename/delete the user's original folder. Static path scanning alone is insufficient |
| Clean R session | Run entry points with no workspace restore or preexisting global objects. Explicitly configure credential loading for refresh; offline build must need no credentials |
| Baseline parity | Imported original and adapted calculations agree on identical frozen inputs within justified numerical tolerance; list any intended display-only differences |
| Offline rebuild | Block network and rebuild from a saved run. Compare aggregate outputs and rendered content. Account for image metadata separately; investigate substantive differences rather than ignoring them |
| Freshness rejection | Old latest month, missing required series, duplicate periods, numeric parse failures, and incomplete coverage cannot acquire current status |
| Historical gap handling | Missing calendar months do not become artificial one-month changes or accidental three-month averages across a gap |
| Revisions | Stale cache and missing expected second/third estimates are flagged; first/second/third and benchmark revisions are not conflated |
| Economic invariants | Check units and population definitions, flow identity and residual diagnostics, relevant component sums, wage annualization, and preserved benchmark calculations |
| Independence | Changing execution order or building the supplementary table cannot change another chart's input universe or results |
| Editorial-only change | Change title/order using the same run, with no retrieval; create a new build only where needed; downloaded chart and page agree |
| Library retention | Feature chart A, publish, remove A from the next main page; A remains available with its historical edition and dates |
| Failure isolation | Optional chart failure yields a useful preview and cannot replace valid published output; selected invalid chart blocks publication until explicitly resolved/excluded |
| Immutability and method gates | Attempted overwrite of an existing run/build is rejected; retry gets a new ID; held charts cannot publish without a recorded method decision and completed checks |
| Publication boundary | Drafts, raw private inputs, credentials, original-repo references used as dependencies, and synthetic prototype fixtures are absent from deployable output |
| Visual review | Inspect actual rendered charts and Quarto page at desktop/mobile widths: clipping, units, dates, old titles, source notes, readable labels and downloads |

The final implementation handoff should include the exact commands, paths, source/method inventory, retained-input policy, unresolved decisions, test results, known limitations, and an example saved run and reviewed edition. Do not claim reproduction of a historical vintage that was not retained.

## 11. Instructions for the implementing model

Read this document and the user's project instructions first. This document overrides the older operating plan where it specifies self-contained release folders, local ownership, and the initial lineup. Use the existing design research as context, not as economic data.

Implement the jobs module incrementally in this project. Other release folders are future work. Prefer plain R, tidyverse, ggplot2, explicit calculations, and Quarto; avoid a server application or elaborate orchestration framework. Start with the inventory and prime-age example, then report the first reproducible result. Do not change empirical definitions to make a test pass. Do not alter the original jobs repository. Do not deploy remotely unless separately instructed.

The immediate deliverable that prompted this specification is documentation only; the next coding model should follow the implementation phases when Mike asks it to begin.
