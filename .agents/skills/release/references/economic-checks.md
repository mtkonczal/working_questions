# Collection-specific economic checks

Read only the relevant collection. These checks identify what must be pinned down; they do not authorize a new specification.

## CPI and real wages

Record series IDs, CPI-U/CPI-W universe, SA/NSA status, dates, item basket, denominator, and the observation-month weight or published effect column. Check headline/core against the release at published precision and relative-importance coverage against the established review. Separate a category's own price change from its contribution in percentage points. For 3/6-month momentum, identify whether growth is compounded and annualized and match lags by calendar month under the adopted method.

For breadth, distinguish item counts, weights normalized within covered items, and the share of the full all-items basket. Report missing categories/coverage. For wages, identify all employees versus production/nonsupervisory employees; hourly versus weekly earnings; nominal versus CPI-adjusted values; CPI-U versus CPI-W; and the exact cumulative baseline. Weekly earnings also depend on hours. Preserve source deflators even when they differ from a BLS headline convention, and disclose that difference. Label interpolation and distinguish an estimate from a published year-over-year comparison.

Settled choices: the opening uses only the five-part headline onion, not the core onion or separate energy and goods/services breakdowns. The two onions use different source calculations (the core one compounds weighted monthly index changes, the headline one multiplies published effects by 12), so do not treat them as the same measure. A claim about a majority of *items* uses unweighted breadth. The cumulative real wage chart starts at December 2024 = 0%. October 2025 CPI was not collected: interpolated results are labeled estimates, and missing weights are not interpolated.

## PCE

Find the established BEA/source-repository workflow and exact table/line or series identifiers. Pin release vintage, reference month, price versus nominal spending versus real spending, headline/core/exclusion basket, seasonal adjustment, and annualization. Distinguish a monthly percent change from an annualized rate or an annual-rate level. Do not treat a price index level as a spending flow.

Preserve the source's treatment of weights and chain indexes. Do not assume chained-dollar components add to the total or derive additive contributions by summing them. Use the established contribution method and document its denominator. Match CPI/PCE horizons and populations when comparing them; do not transplant CPI weights or exclusions into PCE without an explicit methodological decision. Track revisions to earlier months separately from the latest change.

## JOLTS

Identify BLS series IDs, total private/total nonfarm or industry scope, SA/NSA status, release vintage, revision status, and units. Counts in thousands, rates in percent, and rate changes in percentage points must remain distinct.

Job openings are a stock measured on the last business day; hires, quits, layoffs/discharges, and other separations are flows over the month. Do not sum openings with hires or infer net payroll growth by subtraction across incompatible universes. Preserve each published rate's denominator; openings rates and hires/separations rates do not all use the same one.

Openings, hiring, quits, layoffs, and labor-market matching are different claims and need appropriate graphics. A vacancy/unemployment ratio or Beveridge curve additionally needs a compatible unemployment series and observation month. Identify lagged inputs, preliminary revisions, and any source-specific smoothing before interpreting a move.

## IPUMS CPS

Keep variable definitions exact: native-born is `CITIZEN %in% 1:3` (never `NATIVITY`, which shifts employment by ~2.6–3.0M); `ACTSAME` codes `1 = same duties, 2 = changed`. Keep November 2025 uniformly across all IPUMS and `aieffects` series.

Pooled annual charts use calendar years for history and the trailing 12 calendar months for the latest reading (pooling observed months). Disclose overlapping months with the prior calendar year and the 11-month 2025 pool due to missing October 2025. Pooled rates (`sum(unemp)/sum(lf)`) are pooled ratios rather than simple averages of monthly rates—describe them as "was", not "averaged", and distinguish trailing 12-month ratios from single-month values.

Construction is tracked as the foreign-born share of construction employment rather than raw CPS levels, with the caveat that annual CPS population-control updates can affect shares too. Job-finding flows (`ipums-job-finding-by-nativity`, `dep-job-finding`) lag the CPS reference month by one month and use a 12-calendar-month moving average (`min_obs = 10` around the October 2025 gap).

For `ai-occupations` regressions on `ai-effects`, verify all five exposure metrics (Consensus PCA, Anthropic AEI, Eloundou, Copilot, Felten), check Office & Administrative Support (Major 43) drop-one sensitivity, and check OpenAI transition tier growth from unrounded `ts.emp12` to avoid double-rounding. When publishing prose updates to question pages (`ai-effects`, `immigration-jobs`, `deportations-native-workers`), edit the question's `story.md` and let `scripts/release.sh finish` publish it; `questions refresh` carries the previous text forward unchanged.

## Other releases

Apply the same units/universe/weights/time-aggregation/vintage check. Read the relevant source methodology rather than assuming CPI, PCE, jobs, or JOLTS conventions apply. Keep original specifications intact until reproduced; bring proposed changes to Mike explicitly.
