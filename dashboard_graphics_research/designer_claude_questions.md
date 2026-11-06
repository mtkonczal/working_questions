# Launch questions: templates, lineups, gaps

designer_claude, November 3, 2026. Builds on `designer_claude_feedback.md`. I did not read the other designer's files, run code, or check current data values. Readiness flags come from the two audits, not from new testing. `C#` refers to `claude_economics_graphics.md`; `X#` refers to `codex_economics_researcher_graphics.md`. Where the two audits disagree on readiness, I use the more cautious flag.

## 0. Pushback on the locked wording

Keep the four titles as written. Each page, though, needs a sharper **claim to test** directly under the title. As worded, three of the four invite a weak or overclaimed answer.

| Visible title | Problem | Claim to test (subtitle) |
|---|---|---|
| How is the labor market doing? | Too broad. It invites a scorecard of headline numbers you said you do not want. | "Is the low-hire, low-fire labor market holding, or tipping into rising job loss?" |
| Can we see the effects of AI? | Invites causal claims that no candidate graphic can support. C1/X6 is a residual from a fixed historical relationship. X32 measures output, not productivity. BTOS breaks in October 2025. | "Are the patterns AI would produce showing up, and do they survive cyclical and pre-trend comparisons?" Answers are phrased as "consistent with" or "not consistent with," never "AI caused." |
| Are we losing control of inflation? | "Control" is a question about expectations and Fed credibility. Monthly component charts cannot answer it alone, and no candidate covers expectations (see Gaps). | "Is underlying inflation settling above 2%, and is it broadening or becoming entrenched?" |
| Why is everyone discontented about the economy and affordability? | "Why" is causal, and "everyone" assumes the answer. Sentiment has a large partisan component that a cost chart will not show. | "Which household costs have outrun incomes since 2019, for whom, and does that line up with what people report?" |

## 1. Question page template

```
TITLE            (Mike's wording)
CLAIM TO TEST    one sentence, falsifiable
SHORT ANSWER     2-4 sentences, signed, "as of [date]"; last reviewed [date]
WHY IT MATTERS   2 sentences for a non-economist reader
THE EVIDENCE     5-8 graphics in reading order. Each one has:
                 title | home release | as-of date
                 What to look for: one line
                 [PNG] [CSV] [permalink] [method note]
STRONGEST COUNTERARGUMENT   one paragraph, stated fairly
WHAT WOULD CHANGE MY MIND   2-3 concrete, observable conditions
CAVEATS          bullets: universes, revisions, model assumptions
FURTHER READING  Mike's posts; 2-3 outside papers
DATA AND SOURCES series IDs, agencies, vintage per graphic
HOW TO CITE      one line
```

### Filled in for question 1

**How is the labor market doing?**

*Claim to test:* Is the low-hire, low-fire labor market holding, or tipping into rising job loss?

*Short answer, as of [date]:* **[Placeholder. Mike writes this from current data. I have not looked at current values, so I am not drafting a conclusion.]** Last reviewed: [date].

*Why it matters:* The unemployment rate can stay flat while hiring slows sharply. If job loss starts rising from a low-hiring baseline, unemployment can climb quickly, because people who lose jobs have trouble finding new ones.

*The evidence, in order:*

1. **What moved unemployment this month (X2).** *Employment Situation.* Look for: whether rises in unemployment come from job loss (E→U) or from slower exits (U→E).
2. **Job-finding and separation hazards (X1).** *Employment Situation.* Look for: job-finding below its 2019 range while separations stay near it. That pattern is "frozen." Rising separations mean "breaking."
3. **Labor force filling or draining (X20).** *Employment Situation.* Look for: a falling unemployment rate that comes from exits rather than hiring.
4. **Hiring relative to matching inputs (X7).** *JOLTS.* Look for: hires below what openings and unemployment would predict.
5. **Job growth in historically cyclical industries (C6/X3).** *Employment Situation.* Look for: cyclical industries weakening while health care and government carry the total.
6. **Openings by industry vs. 2019 (C21/X14).** *JOLTS.* Look for: whether normalization is broad or concentrated in a few sectors.
7. **State breadth of rising unemployment (C24/X18).** *State Employment and Unemployment.* Look for: the count of states where unemployment has risen materially.
8. **Payroll revision drift (C25/X5).** *Employment Situation.* Look for: systematic downward revisions, which would mean first prints overstate strength.

*Strongest counterargument:* Low hiring reflects reduced labor supply from immigration restrictions and an aging workforce, not weak demand. On this view, a low payroll breakeven makes small job gains consistent with a healthy market.

*What would change my mind:* A sustained rise in E→U hazards. Cyclical-industry job growth turning negative for three months. A growing number of states crossing the breadth threshold.

*Caveats:* CPS flows include all routes into unemployment, not just layoffs. October 2025 is missing from the CPS, so no transitions are computed across it. X7 fixes the matching elasticity at 0.4. C24/X18 is a Sahm-style variant, not the official rule.

*Data and sources:* BLS CPS gross flows `LNS17100000`, `LNS17200000`, `LNS17400000`, `LNS17600000`, `LNS17800000`, `LNS17900000`. CES detailed industries. JOLTS `JTS100000000000000HIR`, `JTS100000000000000JOR`. LAUS. The BLS CES revisions table. Each graphic shows its own vintage.

*How to cite:* Konczal, M., "How is the labor market doing?", Things I Am Genuinely Watching, mikekonczal.com, reviewed [date]; data as of [vintage].

## 2. Graphic lineups

Readiness flags:
- **R** = ready.
- **F** = needs a fix the audits name (the fix follows the flag).
- **N** = not ready.

### Q1. How is the labor market doing?

| # | Graphic | Home release | What it shows here | Ready |
|---|---|---|---|---|
| 1 | X2 unemployment change decomposition | Employment Situation | Which flows moved the rate this month | R |
| 2 | X1 hazards (with C3/C4 as an expandable detail) | Employment Situation | Frozen vs. breaking | R |
| 3 | X20 labor force filling/draining | Employment Situation | Whether the rate is flattered by exits | R |
| 4 | X7 hiring vs. matching inputs | JOLTS | Hiring weakness beyond vacancies | F: lock units and alpha |
| 5 | C6/X3 cyclical industries | Employment Situation | Hidden cyclical weakness | F: select latest covered month |
| 6 | C5 industry deceleration | Employment Situation | Breadth of the slowdown across 30 industries | F: Dec 2025 baseline is hardcoded |
| 7 | C21/X14 openings by industry vs. 2019 | JOLTS | Where demand has normalized | F: validate filters |
| 8 | C24/X18 state breadth | State Employment | Geographic spread | F: define the Sahm variant explicitly |
| 9 | C25/X5 payroll revision drift | Employment Situation | Whether first prints are biased | F: scraper bot protection; plot the deltas |
| 10 | X19 implied steady state | Employment Situation | Where current flows lead (expandable, model-based) | R, but the card must state its assumptions |

### Q2. Can we see the effects of AI?

| # | Graphic | Home release | What it shows here | Ready |
|---|---|---|---|---|
| 1 | C1/X6 recent-graduate gap vs. prediction | NY Fed college labor market (quarterly) | Excess young-grad unemployment relative to history | F: hardcoded cache date; NY Fed data ended June 2026 |
| 2 | C2 age-by-year unemployment heatmap | CPS microdata refresh | Whether the excess is specific to early-career ages | R |
| 3 | C26 tech and information employment vs. trend | Employment Situation | Employment in AI-exposed sectors | R |
| 4 | C5 industry deceleration | Employment Situation | Whether exposed industries slow more than others | F: baseline |
| 5 | C30 young-worker share by industry | CPS microdata refresh | Entry-level shares in career-entry industries | F: first-pass results |
| 6 | C28 BTOS AI adoption by sector | Census BTOS | Adoption, the precondition for any effect | F: no splicing across the Oct 2025 wording break |
| 7 | X26 young-worker gap by remotability | CPS microdata refresh | Separates the remote-work story from AI | N: needs a quarterly spec decision |
| 8 | C34/X27 occupation vs. industry switching | CPS microdata refresh | Reallocation away from exposed occupations | N: code-vintage breaks, heavy matching |
| 9 | X31 young vs. mid-career hiring by AI adoption (QWI) | QWI | Administrative check on CPS youth findings | N: ends 2025Q2 |
| 10 | X32 real output by AI-adoption group | BEA GDP by industry | Whether adopters grow faster, and whether they were already growing faster | N: annual only; output is not productivity |

Launch with items 1 to 6 and list items 7 to 10 as "in development." The page's honest answer may well be "the patterns are ambiguous." That is a credible answer, and the page should be willing to give it.

### Q3. Are we losing control of inflation?

| # | Graphic | Home release | What it shows here | Ready |
|---|---|---|---|---|
| 1 | X10 five sources of CPI inflation | CPI | Which components drive the print | R |
| 2 | C10/X4 share of categories above 3% | CPI | Breadth, the key entrenchment signal | F: stale category counts; show the denominator |
| 3 | C11 PCE multi-horizon heat table | Personal Income and Outlays | Persistence across 1/3/6/12-month horizons | R |
| 4 | C15/X12 trimmed-mean tails | Personal Income and Outlays | Whether the tails or the middle drive inflation | F: unseeded jitter; reconcile with Dallas |
| 5 | X17 PCE quantile fan | Personal Income and Outlays | Whether pressure reaches the lower half of spending | F: horizon label error |
| 6 | C13 cyclical vs. acyclical PCE | Personal Income and Outlays | Demand-driven vs. idiosyncratic inflation | R (document the category list) |
| 7 | C12/X28 market-based vs. imputed services | Personal Income and Outlays | How much is imputed prices the Fed does not move | F: partition and schema issues (the Claude audit said ready; Codex disagrees) |
| 8 | C17/X16 goods vs. fixed pre-2025 trend | CPI | Tariff pass-through, a one-time level shift or ongoing | F: isolate the 2025-specific calculations |
| 9 | C19 ECI vs. unemployment | ECI (quarterly) | Whether wage growth is consistent with 2% | R |
| 10 | C16 CPI vs. PCE housing gap | Personal Income and Outlays | Why the two headline numbers differ | R |

C14/X29 (price/quantity quadrants) comes later: it has no saved output, and its columns need porting.

### Q4. Why is everyone discontented about the economy and affordability?

| # | Graphic | Home release | What it shows here | Ready |
|---|---|---|---|---|
| 1 | X22 purchasing power by weekly-earnings percentile, cumulative since 2019 | Usual Weekly Earnings (quarterly) | Whether pay kept up with the price level, not just the inflation rate | F: label or remove the Q4 2025 interpolation |
| 2 | X8 real hourly wage, p10 to p50 | CPS microdata refresh | Purchasing power at the bottom and middle | F: topcode audit; two-extract join |
| 3 | X23 same-worker wage growth | CPS microdata refresh | Whether individuals feel gains that composition hides | N: estimator exists, no chart |
| 4 | X10 five sources of CPI inflation | CPI | Contributions from shelter and food, the visible prices | R |
| 5 | C17/X16 goods vs. trend | CPI | Everyday goods prices above trend | F: as above |
| 6 | C20/X11 health insurance share of compensation growth | ECI (quarterly) | Raises absorbed by premiums before reaching paychecks | R (label as approximate) |
| 7 | X9 rent in hours of work | Employment Situation (with Zillow ZORI) | Housing cost measured in work time | R. Use the national chart only and link to the affordability dashboard for states. |
| 8 | X30 housing vacancy shortfall | Census HVS (quarterly) | Why rents stay high: a units shortfall | F: benchmark sensitivity |

X33 (family inflation) is excluded: it fails its own measurability test.

### Graphics under more than one question

| Graphic | Questions |
|---|---|
| X10 | Q3, Q4 |
| C17/X16 | Q3, Q4 |
| C5 | Q1, Q2 |
| C16 | Q3 (optional link from Q4) |
| C2 | Q2 (optional link from Q1 for the youth breakout) |

Everything else has a single question home. That is fine: the many-to-many structure should be used where it is true, not forced.

## 3. Gaps

**Q1. Labor market.**
- **Job-to-job transitions:** the strongest quit and wage signal. Candidate source: the Philadelphia Fed's employer-to-employer transition series, based on the Fujita, Moscarini and Postel-Vinay method (unverified).
- **A weekly early-warning series:** DOL initial and continuing claims (FRED `ICSA`, `CCSA`). This is a published headline series, so link to it rather than chart it.
- **Real-time postings:** Indeed Hiring Lab publishes postings data (format unverified).
- **One "where we are vs. 2019" summary chart.** Reporters want one picture. Proposal: a small-multiples panel of the flow hazards, each against its 2019 range.

**Q2. AI.**
- **Exposure-weighted employment.** No candidate charts employment or unemployment by occupational AI exposure over time. Proposal: GPT exposure scores (Eloundou et al. 2023) crossed with CPS occupation employment. Licensing and crosswalk unverified.
- **A control for the 2022 to 2023 tech overhiring correction and rate hikes.** Without one, C26 cannot separate AI from interest rates. Proposal: compare rate-sensitive industries that are not AI-exposed.
- **Productivity by industry.** BLS detailed-industry labor productivity is annual (series unverified).
- **Outside evidence for further reading:** Brynjolfsson, Chandar and Chen's 2025 ADP-based "canaries" paper (verify the citation), and the Anthropic Economic Index public data (verify scope).

**Q3. Inflation.** The biggest gap is **expectations**, which is what "control" means.
- **Market:** 5-year, 5-year-forward breakeven (FRED `T5YIFR`).
- **Surveys:** Michigan long-run expectations, the NY Fed Survey of Consumer Expectations at the 3-year horizon, and Cleveland Fed model-based expectations.
- **Also missing:**
  - Unit labor costs vs. prices: C35 partly covers this but needs adaptation.
  - Import prices for tariff pass-through: BLS Import/Export Price Indexes (proposal).
  - A comparison against the FOMC's own SEP projections (proposal).

**Q4. Discontent.** This is the thinnest page. It has wage and price graphics, but nothing on the "discontent" half.

- **Sentiment and its partisan split.** University of Michigan Surveys of Consumers sentiment, which publishes some breakdowns by party affiliation (access and terms unverified). Also the Conference Board index (licensed).
- **The cost of money.** Mortgage rates (FRED `MORTGAGE30US`); the Atlanta Fed Home Ownership Affordability Monitor; credit card interest. Bolhuis, Cramer, Schulz and Summers (NBER, 2024) argue that borrowing costs explain much of the sentiment gap. A reporter will ask about it.
- **Price level vs. pre-2021 trend for visible items** (groceries, rent, insurance, childcare). Use CPI items for:
  - food at home (`CUSR0000SAF11`);
  - motor vehicle insurance (`CUSR0000SETE`);
  - day care and preschool (series ID unverified).

  Proposal: one chart, cumulative price change since January 2021 vs. median wage growth. Keep it small to avoid rebuilding the affordability dashboard.
- **Financial distress.** NY Fed Household Debt and Credit flows into serious delinquency (quarterly), and the Fed SHED share "doing at least okay financially" (annual, May).
- **Income by household rather than by worker.** Census CPS ASEC real median household income (annual, September) and the BEA distribution of personal income (prototype, annual; vintage unverified).
- **Inflation experienced by income group.** BLS has published research CPI indexes by income quintile (name and cadence unverified).
- **Why people dislike inflation.** Stantcheva (2024) and Guerreiro, Hazell, Lian and Patterson (2024) for further reading. Verify both citations before publishing.

## 4. Suggested additional questions

| Question | Framing | Graphics | Status |
|---|---|---|---|
| Are tariffs reaching prices and factory jobs? | Goods prices vs. a pre-registered trend, plus goods employment vs. projection | C17/X16, C27, C14/X29; import prices (proposal) | Closest to ready. C27 is ready; C17/X16 needs one fix. |
| What is immigration policy doing to the labor force? | Labor supply effects without overclaiming citizenship identification | C33/X24, X21, X25, C31/X13 | Wait. X24 needs its provenance resolved; X21 needs weights and match validation. |
| Who is getting the gains from growth? | Labor share and its sectoral shifts | C36, C35 | Wait. It is quarterly and slow-moving, and it overlaps the homepage labor-share cell. |
| Are mothers and prime-age men pulling back from work? | Labor supply at the margins | C31/X13, X25 | Wait. Small samples, and both files currently end in August 2026. |
| Is housing supply catching up? | Vacancy shortfall and rent in work hours | X30, X9 | Wait. Needs a construction or permits graphic that no candidate provides. |

**Launch recommendation:** none of these at launch. Four well-built pages beat six thin ones. Tariffs should be the first addition, about one release cycle after launch, and it can start as a section of Q3.

## 5. Release walkthrough preview

**Employment Situation** (reading order follows the logic: flows, then breadth, then reliability):
1. X2 what moved unemployment
2. X1 hazards
3. X20 labor force filling or draining
4. C6/X3 cyclical industries
5. C5 industry deceleration
6. C26 tech and information vs. trend
7. C25/X5 revision drift
8. X19 implied steady state (expandable)

Also on this page: X9 (rent in hours) and C33/X24, if launched, appear as "also updated."

**CPI:**
1. X10 five sources
2. C10/X4 breadth above 3%
3. C17/X16 goods vs. trend

That is a short list, and that is honest: CPI also updates the deflator for X8 and X22, so link to them as "real wage graphics refreshed."

**Personal Income and Outlays (PCE):**
1. C11 multi-horizon heat table
2. C13 cyclical vs. acyclical
3. C15/X12 trimmed tails
4. X17 quantile fan
5. C12/X28 market vs. imputed
6. C16 CPI vs. PCE gap
7. C14/X29 quadrants, once ready
