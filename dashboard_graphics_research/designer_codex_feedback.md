# A dashboard built around Mike's questions

November 3, 2026. Independent proposal by designer_codex.

## 1. How I would approach it

Make the dashboard a standing explanation of how you read the economy. Readers should leave knowing which evidence matters, what it can establish, and what would change your interpretation.

I read both research audits, inspected the preview HTML and three linked graphics, and reviewed the site's homepage, macro builder, stylesheet, and affordability dashboard documentation and HTML. I did not read the other designer's feedback, run economic pipelines, refresh data, or render the site. Audit findings below remain findings from those audits, not independently reproduced results.

**First, reconcile the inventory.** Prefix every candidate with its audit: **C** means Claude; **X** means Codex. Several preview labels disagree with the audits: C16 displays the CPI onion instead of the CPI/PCE gap; C29 displays AI/output instead of the BTOS/JOLTS/QWI join; X21 displays aggregate hazards instead of subgroup hazards. Use the audit definitions, then verify each production asset against its script.

**Second, give each graphic one identity.** Store one chart definition, one methods note, one canonical URL, one owning release, and multiple question memberships. Question pages and release pages reuse it. Ownership determines its editorial home; a separate dependency list determines when it can refresh. CPI/PCE comparisons cannot honestly update from only one release.

**Third, build three page types.** The dashboard front page starts with a dated, short “What I am watching” note, five question links, a compact agenda, and a release directory. Each question page orders evidence into a readable argument. Each release page gives a stable walkthrough: what to examine first, supporting graphics, and limitations. A chart's permanent link exposes data, methods, source vintage, and related questions.

**Fourth, preserve your site's identity.** Reuse its Newsreader headings, Inter labels, petrol ink `#0e2c33`, chart blue `#3067a8`, near-white `#fbfcfc`, and light rules `#e0e5e6`. Use large question headings with one sentence explaining the stakes. The distinctive feature should be a small, dated “What would change my mind” note beside the lead chart. Avoid decorative gauges.

On desktop, give questions most of the width and the agenda a narrow side column. On phones, put the next event immediately below the introduction, then questions, then the full agenda. Question pages should show one substantial graphic at a time. The inspected JOLTS image has twelve panels and a clipped industry label; shrinking it into a tile would compound the problem. Rebuild readable mobile facets. Move long chart subtitles into HTML, provide text summaries and data tables, and preserve keyboard focus and direct links. Render the PCE heat table as a semantic table with contribution units distinguished from inflation rates.

**Fifth, launch twelve graphics:** X1, X2, X3, X4, X5, X6, X7, X10, X11, X22, C11, C26. These support questions 1–5 below. Every selection remains conditional on its audit repairs and refresh checks. Rehearse a jobs release and an inflation release, including a failed download, before publishing. Add questions 6–7 only when their evidence is ready.

## 2. What works, and where the architecture can fail

Questions make the work useful between releases. Release pages serve economists and journalists arriving with a specific event in mind. A calendar creates a reason to return. Reusing charts across questions lets one result inform several arguments without duplicating calculations.

The cost is editorial maintenance. Questions can outlive the episode that motivated them, while new data can undermine old prose. Date interpretation separately from data. Review the question roster quarterly; archive retired questions with stable links. Automatically mark commentary as predating newer evidence rather than pretending a successful data refresh refreshed your judgment.

Staleness must be relative to the source's expected cadence. A quarterly chart is not stale just because another chart updated yesterday. Show “Data through,” “Updated,” and, when relevant, “Awaiting source.” Keep the last valid graphic with an explicit warning after failure.

Release-day workload is the main constraint. Automate approved calculations, but make fresh commentary optional. Let the standing walkthrough remain useful without requiring twelve new captions before a briefing.

Finally, the candidate pool is much stronger on labor and inflation than on aggregate demand, fiscal policy, or credit. Do not imply comprehensive coverage. GDP belongs on the calendar immediately, but a convincing advance-GDP walkthrough needs additional research. Calendar coverage does not obligate you to invent a chart.

## 3. Questions and the many-to-many map

These are editorial destinations for the full candidate pool, not a commitment to publish every candidate. Related entries from the two audits are alternatives or companions, not necessarily equivalent estimators. Only the twelve named above belong in the first launch.

| Question | Framing | Candidate graphics |
|---|---|---|
| **1. Is hiring weakening, or are more people losing jobs?** | Separate job finding, employment-to-unemployment transitions, and participation flows. | X1, X2, X7, X19, X20; C3, C4, C8, C21, C22 |
| **2. How broad is the labor-market slowdown?** | Examine cyclical industries, geography, demographic contributions, and revisions. | X3, X5, X14, X18, X24; C5, C6, C9, C23, C24, C25, C27, C33 |
| **3. Are workers gaining purchasing power and bargaining power?** | Distinguish real pay, wage dispersion, benefit costs, and income shares. | X8, X11, X15, X22, X23; C7, C18, C19, C20, C22, C35, C36 |
| **4. Where is persistent inflation coming from?** | Compare breadth, contributions, goods benchmarks, and measurement differences. | X4, X10, X12, X16, X17, X28, X29; C10, C11, C12, C13, C14, C15, C16, C17, C35 |
| **5. Is entry into professional work getting harder?** | Track graduate outcomes and industry change; test AI narratives against alternative explanations. | X6, X26, X27, X31, X32; C1, C2, C26, C28, C29, C30, C34 |
| **6. Who is being pulled into, or pushed out of, work?** | Examine family responsibilities, nativity, age composition, and subgroup transitions. | X13, X20, X21, X24, X25; C9, C31, C32, C33 |
| **7. Is housing scarcity easing, and when will prices reflect it?** | Connect vacancy shortfalls with the different housing signals in CPI and PCE. | X30; C16 |

Question 7 is the weakest current collection: two graphics cannot yet explain housing supply, rents, and inflation comprehensively. Keep it deferred. AI adoption and graduate unemployment are descriptive evidence, not an identified AI effect. CPS employment-to-unemployment transitions should not be labeled layoffs.

The release directory assigns every mapped candidate one home:

| Owning release or update page | Candidates | Additional timing/dependencies |
|---|---|---|
| Employment Situation | X1, X2, X3, X5, X15, X19, X20, X24; C3–9, C25–27, C32, C33 | Detailed CES coverage can lag; X24/C33 use fixed ACS exposure; revisions require mature vintages. |
| JOLTS | X7, X14; C21, C22 | X7 also needs matching-month CPS; C22 needs ECI. |
| State Employment and Unemployment | X18; C24 | Monthly LAUS; resolve the nonstandard Sahm-style definition. |
| State JOLTS | C23 | Also needs LAUS; producing script remains unverified. |
| CPI | X4, X10, X16; C10, C17 | Preserve component coverage and fixed benchmark definitions. |
| Personal Income and Outlays / PCE | X12, X17, X28, X29; C11–16 | C16 also needs CPI; C15 depends on Fed measures; X12 is a local replication requiring reconciliation. |
| Employment Cost Index | X11; C18–20 | X11/C20 use ECEC shares as well; disclose approximation. |
| Usual Weekly Earnings | X22 | Quarterly; needs quarterly-average CPI. |
| Productivity and Costs | C35 | Quarterly; distinguish labor costs, deflators, and income shares. |
| GDP / quarterly national accounts | C36 | Confirm actual table availability and frequency of sector detail before promising a quarterly update. |
| GDP by Industry | X32 | BTOS exposure plus quarterly adaptation; not available with every advance GDP release. |
| NY Fed college-labor update | X6; C1 | Quarterly refresh of monthly observations. |
| CPS microdata update | X8, X13, X21, X23, X25–27; C2, C30, C31, C34 | Separate delayed update, not jobs-day coverage; CPI also required for X8. |
| Census BTOS | C28 | Source is biweekly; choose an explicitly documented monthly presentation. |
| Census QWI | X31; C29 | Lagged quarterly records; BTOS and, for C29, JOLTS also required. |
| Housing Vacancies and Homeownership | X30 | Quarterly; validate stock units and benchmark sensitivity. |

For example, C22 belongs to questions 1 and 3 but has one JOLTS home; C16 belongs to questions 4 and 7 but has one PCE home. Changes to either chart propagate everywhere.

**Orphans and exclusions:** X9 duplicates the existing rent-hours affordability product; link there. X33 family inflation stays outside the dashboard until its measurement problems are resolved. X34 and C A1–A5 belong in a dated research library because they are annual or less frequent. C8, C28, and C32 need a clear analytical comparison to qualify, rather than simply reproducing published lines. No remaining recurring candidate is unmapped, but mapping is not validation.

## 4. The calendar

Use an agenda of the next five relevant events, with a “Next 30 days” link. Each row shows date, Eastern time, agency, release, reference period, and the question it informs. Distinguish “Walkthrough available” from “Source release only.” Never make an external-release link look like an unpublished internal page.

Include:

- **BLS:** jobs, CPI, JOLTS, ECI, ECEC, productivity, state employment, state JOLTS, and quarterly earnings. PPI and import prices can appear as context. The [BLS calendar](https://www.bls.gov/schedule/) supplies an automatically updated ICS feed and identifies times as Eastern.
- **BEA:** Personal Income and Outlays, all GDP estimates, corporate profits, GDP by industry, and trade. Parse the [official schedule](https://www.bea.gov/news/schedule/full), preserving estimate stage and reference period.
- **Fed:** FOMC decisions, projections, and minutes from the [meeting calendar](https://www.federalreserve.gov/monetarypolicy/fomccalendars.htm). Add industrial production, Financial Accounts, and lending surveys selectively from the [statistical calendar](https://www.federalreserve.gov/data/releaseschedule.htm).
- **Census:** HVS, housing construction, retail sales, and construction spending from the [economic indicators calendar](https://www.census.gov/economic-indicators/calendar-listview). BTOS and QWI need program-specific monitoring. [BTOS publishes every two weeks](https://www.census.gov/programs-surveys/btos.html); do not convert that into invented monthly release dates.
- **NY Fed:** household debt and consumer expectations from its [microeconomics calendar](https://www.newyorkfed.org/microeconomics/calendar.html). The [college-labor page](https://www.newyorkfed.org/research/college-labor-market) specifies quarterly refreshes, generally February, May, August, and November, rather than exact dates.
- **Treasury:** Monthly Treasury Statement and quarterly refunding. Use official release notices and the [refunding documents](https://home.treasury.gov/policy-issues/financing-the-government/quarterly-refunding/most-recent-quarterly-refunding-documents/). The Fiscal Data MTS page returned 403 here; its current schedule was not verified. Omit routine auctions and daily statements.
- **Other:** DOL/ETA [weekly claims](https://oui.doleta.gov/unemploy/archive.asp) as timely labor context. Skip a comprehensive private-survey calendar initially.

Refresh schedules daily and recheck upcoming events before release windows. Archive source snapshots, compare changes, deduplicate events, and retain cancellations and postponements. Store `America/New_York`, not a fixed UTC offset. Unknown times stay unknown. If parsing fails, retain the last schedule with its last-checked timestamp and a warning. Calendar refresh and data refresh are separate jobs; elapsed release time never proves data arrived.

## 5. EconVitals comparison

I attempted [EconVitals](https://econvitals.org/) through web access; it returned no readable lines. The browser host was unavailable, and a direct request failed DNS resolution. I could not inspect its live layout, chart controls, methods, calendar, or update reliability.

External evidence supports a narrower description: [Axios's October 23 report](https://www.axios.com/2026/10/23/ai-economic-research-analysis) describes a broad economics data-and-analysis site, including AI analysis of Fed officials' speeches and their changing policy stance. That establishes an AI-assisted interpretive feature, not the provenance of every chart or the reliability of its output.

Borrow the ambition of making recurring analysis easy to revisit. Verify its actual interface before borrowing specific interactions. Avoid broad coverage that makes selection invisible and automated prose presented as your judgment. Your differentiation should be explicit question selection, original transformations, and signed interpretation. The ownership of an argument is the product's central feature.

## 6. Personal features worth keeping

Add short “Why I watch this” notes that remain useful across releases. Add dated annotations when your interpretation changes. Give journalists a stable chart link, downloadable PNG, aggregate CSV, and a citation containing the data vintage. Include a print-friendly question page for briefings.

Release-day mode can elevate the relevant walkthrough and mark which charts updated, which await inputs, and which still carry older commentary. Keep the usual URLs and chart order.

Skip chatbots, composite economy scores, sentiment meters, user accounts, customizable chart grids, and compulsory daily takes. Skip universal date and nominal/real toggles: many of these graphics have fixed benchmarks or transformations that such controls would misrepresent.

## 7. Technical approach and top five risks

Use Quarto pages backed by a small chart registry and reusable rendering functions. One scheduled job per source dataset writes dated raw snapshots, derived CSVs, and a manifest. Several BLS programs need separate jobs despite sharing an agency. Dependent charts rebuild only when required inputs pass checks. Pin R dependencies and the `tidyusmacro` version; obtain credentials through environment variables. Keep private microdata outside the public repository.

Render static pages from validated outputs, then publish a coherent build. This extends the site's transformed-CSV pattern while avoiding its normal homepage render-time fetching for the new dashboard. Retain the previous valid build after failure and expose freshness separately. No Shiny service or new application framework is necessary.

The five largest risks are:

1. **Silent empirical changes.** Version samples, weights, deflators, seasonal status, horizons, component lists, and benchmarks. Get explicit decisions before changing specifications.
2. **False freshness.** Track observations, source vintages, retrieval times, and commentary dates independently; do not refresh timestamps when serving cached inputs.
3. **Incomplete or incompatible data.** Fail on duplicate dates, missing calendar periods, coverage collapse, and invalid joins. The audit reports only three industries in one latest wage-dispersion export.
4. **Causal overstatement.** Label graduate residuals, AI comparisons, matching calculations, and price/quantity quadrants as descriptive or conditional. Preserve uncertainty and sensitivity information.
5. **Maintenance exceeding editorial capacity.** Cap launch scope, assign an owner per source, retain logs and rollback artifacts, and require two successful release rehearsals. Check additive identities, units, real/nominal distinctions, populations, weights, SA/NSA alignment, and chart readability before publication.

## 8. Strongest recommendation

**Make each question an argument with a small evidence set and an explicit condition for changing your mind.** That uses your comparative advantage as an economist and writer.

Cut launch breadth: twelve graphics, five questions, and a selective calendar. Defer housing, intensive microdata extensions, family inflation, and a full GDP walkthrough. Build a product you can keep intellectually current during a busy release week.
