# Things I am genuinely watching: four question pages

Independent proposal by designer_codex, November 3, 2026.

The four titles stay as specified; subtitles define testable claims. **C#** refers to Claude's audit; **X#** to Codex's. Numbering follows the audits, not preview labels. I reviewed audit entries and official sources for additions. I did not refresh data, run pipelines, or read the other designer's response.

## 1. A reporter-ready page template, filled for question 1

Template: question; testable claim; dated short answer; five to eight ordered graphics; strongest counterargument; what would change the answer; methods, vintages, and citation instructions.

**Visible title:** How is the labor market doing?

**Claim to test:** Is deteriorating job finding broadening into a more general deterioration in employment and earnings?

**Mike's short answer:** Awaiting review of validated data. Illustrative hypothesis, not a current finding: “I would look first at hiring. Concern would increase if weaker job finding coincided with broader cyclical losses and worsening outcomes beyond new entrants.” Mike must review the conclusion; date it separately from chart updates.

**Evidence sequence:**

1. **X1, transition hazards:** Look for weaker job finding versus increased employment-to-unemployment transitions.
2. **X2, unemployment decomposition:** Identify which flows actually changed unemployment, including the accounting residual.
3. **X3, cyclical industries:** Test whether weakness extends beyond isolated sectors.
4. **X14, industry vacancies:** Check whether advertised demand is retreating across industries.
5. **X5, revisions:** Ask whether later estimates materially change the initial payroll story.
6. **X6, graduate residual:** Test whether entry-level difficulties exceed their historical association with aggregate unemployment.
7. **X22, real weekly earnings:** Check whether full-time workers' purchasing power is improving across earnings percentiles.
8. **X13, mothers' employment:** Examine a group whose employment can reflect both labor demand and care constraints.

**Strongest counterargument:** Slower hiring and fewer vacancies may represent normalization, while employment-to-unemployment transitions remain contained. Graduate outcomes and family-specific participation cannot establish economy-wide weakness by themselves.

**What would change my mind:** Sustained improvement in job finding, broad cyclical gains, and favorable revisions would weaken the deterioration hypothesis. Persistent increases in employment-to-unemployment transitions, spreading industry losses, and broader subgroup weakness would strengthen it. Define comparison windows before reviewing new prints; do not invent a composite recession threshold.

**Evidence limits:** Published CPS flows are not a layoff series. Different panels cover different periods and populations. Six-month microdata pools do not measure this month's change. Weekly earnings cover full-time wage and salary workers, not household disposable income.

**Sources and citation:** Give each chart its observation window, download vintage, source URL, series IDs, transformation version, and aggregate CSV. X1/X2 use BLS CPS gross flows; X3/X5 use CES; X14 uses JOLTS; X6 uses NY Fed college-labor data; X22 uses CPS earnings and CPI; X13 uses IPUMS CPS aggregates. Link the exact inputs from the audits. Suggested citation: “Mike Konczal, ‘[chart title],’ Things I am genuinely watching, data through [period], vintage [timestamp], [permanent URL].” Preserve a dated snapshot so citations remain reproducible.

## 2. Graphic lineups and readiness

**Ready** means implemented, subject to refresh and validation. **Needs a fix** names an audit issue. **Not ready** requires substantial work before launch. None means production-tested. Related C/X entries are not automatically interchangeable.

Each chart retains one home; other releases supply dependencies. “CPS microdata update” is separate from jobs day.

### Question 1: How is the labor market doing?

| Order / graphic | Home release | What it shows here | Readiness |
|---|---|---|---|
| 1. X1: transition hazards | Employment Situation | Hiring weakness versus transitions out of employment. | **Ready**; retain calendar gaps and origin-stock denominators. |
| 2. X2: unemployment decomposition | Employment Situation | Contributions to the actual rate change. | **Ready**; preserve sample/population residual and identity check. |
| 3. X3: cyclical industry growth | Employment Situation | Whether demand-sensitive industries are weakening together. | **Needs a fix:** latest adequately covered month; preserve 1991–2019 estimation sample. |
| 4. X14: industry vacancy departures | JOLTS | Breadth of vacancies relative to each industry's 2019 baseline. | **Needs a fix:** validate industry, state, and size-class filters. |
| 5. X5: payroll revision drift | Employment Situation | Whether initial reports consistently misstate growth. | **Needs a fix:** plot revision deltas, flag immature third estimates, handle scraper failure. |
| 6. X6: graduate unemployment residual | NY Fed college-labor update | Uneven labor-market entry conditions. | **Needs a fix:** replace hardcoded cache date; quarterly refresh of monthly observations. |
| 7. X22: real weekly earnings percentiles | Usual Weekly Earnings | Purchasing power across the full-time earnings distribution. | **Needs a fix:** remove or explicitly label Q4 2025 display interpolation. |
| 8. X13: mothers' employment | CPS microdata update | Employment among native-born prime-age women with young children. | **Needs a fix:** refresh extract; show counts, uncertainty, and pooling window. |

### Question 2: Can we see the effects of AI?

Use the subtitle **“Where do adoption, hiring, and output patterns line up, and what else could explain them?”** The existing evidence cannot isolate AI's causal effect.

| Order / graphic | Home release | What it shows here | Readiness |
|---|---|---|---|
| 1. C28: AI adoption by industry | Census BTOS | Establish where firms report adoption before examining outcomes. | **Ready** with existing wording-break quarantine; never splice across the October 2025 change. |
| 2. X6: graduate unemployment residual | NY Fed college-labor update | Whether graduate weakness exceeds its historical macro relationship. | **Needs a fix:** dated-cache refresh; residual is not an AI estimate. |
| 3. C2: age-by-year unemployment heatmap | CPS microdata update | Whether weakness is concentrated at labor-market entry. | **Needs a fix:** narrow-age noise requires explicit pooling and uncertainty decisions. |
| 4. C26: tech employment versus trend | Employment Situation | Distinguish software, infrastructure, and telecom paths. | **Ready** as a descriptive comparison with a fixed pre-2022 trend. |
| 5. C30: young-worker industry shares | CPS microdata update | Whether entry-oriented industries are changing workforce age composition. | **Needs a fix:** first-pass analysis, pooling, and small-cell precision. |
| 6. X31: young versus midcareer hiring | Census QWI | Administrative-data check across AI-adoption groups. | **Not ready:** fixed state coverage, disclosure flags, and stale 2025Q2 endpoint need resolution. |
| 7. X26: unemployment by remotability | CPS microdata update | Evaluate remote-work exposure as an alternative explanation. | **Not ready:** annual analysis cannot become quarterly without an explicit specification decision. |
| 8. X32: output by adoption group | GDP by Industry | Check output patterns and pre-existing industry trends. | **Not ready:** annual-to-quarterly adaptation, fixed groups, NAICS and wording regimes. |

The last three remain a research queue. Launch the first five after repairs. Output growth is not productivity growth without labor inputs.

### Question 3: Are we losing control of inflation?

Use the subtitle **“Is inflation becoming broader and more persistent, and are longer-run expectations shifting?”** An elevated print alone does not establish lost policy control. The expectations clause requires new evidence below.

| Order / graphic | Home release | What it shows here | Readiness |
|---|---|---|---|
| 1. X10: CPI contribution onion | CPI | Which components account for the latest print. | **Ready**; distinguish annualized percentage-point effects from compounded rates. |
| 2. X4: CPI breadth | CPI | Whether price pressure extends across categories. | **Needs a fix:** replace stale component counts with eligible monthly denominators. |
| 3. X16: goods versus fixed trend | CPI | Whether predetermined goods categories depart from their benchmark. | **Needs a fix:** isolate chart from fixed-2025 summaries; retain trend window. |
| 4. C11: PCE multi-horizon table | Personal Income and Outlays | Compare short-run pressure with longer-window composition. | **Ready** at audit level; confirm actual horizons and rate/contribution labels before publication. |
| 5. X17: weighted inflation quantiles | Personal Income and Outlays | Whether pressure reaches the middle and lower spending-weighted distribution. | **Needs a fix:** resolve three-month versus six-month calculation/label conflict explicitly. |
| 6. X28: market/imputed contributions | Personal Income and Outlays | How measurement components affect services inflation. | **Needs a fix:** legacy schema, overwritten object, additive units, and partition coverage. |
| 7. X12: PCE tail contributions | Personal Income and Outlays | Whether tails explain divergence from trimmed inflation. | **Not ready:** fractional trim boundaries, horizon mismatch, and official-series reconciliation. |
| 8. C18: ECI excluding incentive pay | Employment Cost Index | A composition-controlled wage signal alongside prices. | **Ready** at audit level; wages alone do not identify inflation causation. |

Keep X12 supplementary until repaired. Imputed prices are not inherently fictitious or immune to monetary policy; do not carry that interpretation over from C12's description.

### Question 4: Why is everyone discontented about the economy and affordability?

Use the subtitle **“Which households face persistent cost pressures, and how do those pressures relate to reported financial well-being?”** “Everyone” is a rhetorical premise to test, not a population finding.

| Order / graphic | Home release | What it shows here | Readiness |
|---|---|---|---|
| 1. X22: real weekly earnings percentiles | Usual Weekly Earnings | Whether purchasing power has recovered across full-time workers. | **Needs a fix:** interpolation labeling/removal, as above. |
| 2. X8: real hourly wage percentiles | CPS microdata update | Lower/middle hourly wages in the native-born universe. | **Needs a fix:** join extracts and audit topcodes; retain earnings weights and six-month windows. |
| 3. X9: rent in hours of work | Zillow ZORI update | Rent pressure relative to average hourly earnings. | **Ready**; disclose wage/renter universe mismatch and national/state seasonal differences. |
| 4. X11: health-cost contributions | Employment Cost Index | Why employer compensation costs can grow faster than cash wages. | **Ready** as an approximation using lagged ECEC shares; publish residual. |
| 5. X30: vacancy shortfall | Housing Vacancies and Homeownership | Housing scarcity relative to an explicit vacancy benchmark. | **Needs a fix:** rolling units chart, stale cache, and benchmark sensitivity. |
| 6. X13: mothers' employment | CPS microdata update | Employment differences that may intersect with family constraints. | **Needs a fix:** counts, uncertainty, extract refresh, and pooling labels. |

X9 should reuse the existing affordability calculation and link to that product, without duplicating its tracker interface. X13 does not measure childcare affordability or prove a childcare mechanism. Exclude X33: most family-inflation variants fail the project's own measurability diagnostic.

**Shared graphics:** X6 appears in questions 1 and 2; X22 and X13 appear in questions 1 and 4. Reuse identical estimates, methods, and vintages, with question-specific introductory sentences. The other selected graphics appear once.

## 3. Missing evidence

**Labor market:** None of this lineup measures job quality comprehensively or reconciles hours reductions with employment growth. Proposal: decompose underutilization using BLS Employment Situation tables A-8/A-15 and CES hours, rather than add another headline U-6 line. Exact implementation and series selection are **unverified**. Reporters also need uncertainty around subgroup differences, not just differing point estimates.

**AI:** No candidate establishes adoption timing at the same establishments where hiring or output changes. Industry comparisons can reflect interest rates, post-pandemic adjustment, or selection into adoption. Proposal: a documented exposure/timing design with comparison groups and pretrend checks using BTOS and linked employer outcomes, if access permits. Linkability and access are **unverified**. A causal claim requires new research, not another dashboard transformation.

**Inflation:** Missing expectations and evidence distinguishing temporary relative-price shocks from sustained propagation. Proposal: compare short- and longer-horizon expectations using NY Fed SCE and Philadelphia Fed SPF, preserving different populations and price concepts. SPF provides [PCE10, ten-year PCE inflation expectations](https://www.philadelphiafed.org/surveys-and-data/pce10); SCE data are in its [official databank](https://www.newyorkfed.org/microeconomics/databank). These charts do not yet exist. Expectations help test anchoring, but cannot independently prove policy control.

**Discontent and affordability:** The six candidates provide material conditions, not an explanation of sentiment. Prioritize these explicitly proposed additions:

- **Directly reported experience:** Michigan's [chart catalog](https://data.sca.isr.umich.edu/charts.php?demographic=education) includes current personal finances and higher prices as reasons for worse finances. Compare these with broad sentiment across groups. Bulk-access/licensing and subgroup continuity are **unverified**.
- **Material hardship:** Annual [SHED](https://www.federalreserve.gov/consumerscommunities/shed.htm) can add bills, financial well-being, and emergency-expense capacity. Preserve “would pay” versus “could pay” distinctions and questionnaire changes. Keep annual evidence clearly dated.
- **Housing tenure and income:** ACS [B25070](https://api.census.gov/data/2024/acs/acs1/groups/B25070.html) measures rent relative to household income. Census also identifies B25091 for owner costs by mortgage status in its [housing report](https://www2.census.gov/library/publications/2025/demo/acs-61.pdf). Compare renter and owner burdens, with margins of error and consistent denominators. These are annual, not current-month measures.
- **Entry costs and debt:** Propose new-buyer payment scenarios using Freddie Mac PMMS rates and a documented house-price source; add debt-service/delinquency distributions from NY Fed household credit data. Exact series, comparable samples, and implementable pipelines are **unverified**.

Household income after taxes/transfers, childcare, insurance, and cumulative price levels remain gaps. Earnings percentiles cannot substitute for household resources. Do not infer individual discontent from aggregate price and sentiment correlations. Before claiming to answer question 4, add at least one direct well-being measure; otherwise label the page's conclusion incomplete.

## 4. Additional questions

| Question | Framing and candidates | Launch decision |
|---|---|---|
| Are workers getting more pay or more expensive benefits? | Cash versus total compensation; X11, C18, C20. | Content nearly ready; keep within questions 3/4 at launch. C20 overlaps X11. |
| Is labor-market weakness spreading geographically? | Regional breadth rather than a national average; X18/C24, C23. | Wait: nonstandard Sahm definition and unverified state Beveridge producer. |
| Is housing scarcity easing? | Vacancy benchmarks and purchasing-power consequences; X30, X9, C16. | Wait: thin evidence and outstanding repairs. |
| Who is missing from employment? | Family, age, and nativity comparisons; X13, X21, X25, C32. | Wait: matching, precision, and restricted-calendar problems. |
| Who receives the gains from production? | Labor share and proprietor-income allocation; C35, C36. | Wait: validate decomposition and actual frequency of detailed accounts. |

Add none at launch. Use subsections until these support distinct arguments.

## 5. Three release walkthrough previews

**Employment Situation:** X1 transitions → X2 rate-change accounting → X3 cyclical breadth → C26 tech-sector paths → X5 revision drift. This connects broad labor conditions to AI-adjacent industry evidence. Show a delayed status where detailed industries or flow files lag. Link to X6 and CPS microdata pages as previously available context, not new jobs-day evidence.

**CPI:** X10 component effects → X4 breadth → X16 fixed-benchmark goods. Then link to X22/X8 for purchasing power, showing their separate earnings periods and refresh status. CPI is a dependency for those charts, not their home. Three strong CPI panels are sufficient; do not pad the release with unrelated evidence.

**Personal Income and Outlays:** C11 multi-horizon composition → X17 weighted distribution → X28 market/imputed contributions → X12 tails only after validation. Distinguish the release of source tables from successful chart refresh. This is an inflation walkthrough; the current candidate set does not provide a complete income-and-spending account.

ECI is the next walkthrough to add: C18 wages → X11 health benefits. AI and affordability necessarily update across several release calendars; no single release page should imply otherwise.
