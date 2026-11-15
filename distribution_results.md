# Inflation distribution: Step 1 results (exporter, R reference, tests)

Run 2026-11-14. All numbers below are real output from `content/lab/inflation-distribution/tests/distribution.checks.R` and the test files named in each section. Nothing has been committed. The piece has been published locally to `public/lab/inflation-distribution/` (see "Lab publication" below); that is the only change under `public/` made by this work.

## Run guard and the stale CPI run (resolved 2026-11-14, approved by Mike)

CPI run `run-20261110T133246Z-19a4` has manifest status `stale` because the required input `effect_12m_nsa` is missing; the exporter never reads it. `load_verified` now calls `check_run_manifest`, which accepts a `stale` run only when every missing required input is one this exporter does not read (CPI reads `index_sa`, `index_nsa`, `weight_1m`; PCE has no tolerance, so a stale PCE run always fails). All other checks are unchanged: hashes, run id, non-rehearsal, both verification flags. A tolerated run prints a loud message and is recorded per source in `metadata.json` (`manifest_status`, `tolerated_missing_inputs`).

Output of the real run: `!! RUN GUARD: cpi run run-20261110T133246Z-19a4 is "stale". Tolerating missing required input(s) this exporter does not read: effect_12m_nsa. Inputs read (index_sa, index_nsa, weight_1m) are present.` The recorded metadata has `"manifest_status": "stale", "tolerated_missing_inputs": ["effect_12m_nsa"]` for CPI and `"complete"`, `[]` for PCE.

Tests (`tests/export.test.R`): stale with only `effect_12m_nsa` missing is accepted and returns that input; two tolerated inputs are accepted; the message names the input; stale with `index_sa`, `index_nsa` or `weight_1m` missing fails; stale with no named missing input fails; status other than stale fails; stale PCE fails; rehearsal, failed verification flags and a wrong run id fail; the real run is accepted by `load_verified` and the real export (to a scratch copy) records the tolerated input.

## Real export (done)

`Rscript content/lab/inflation-distribution/scripts/update.R --cpi-run run-20261110T133246Z-19a4 --pce-run run-20261111T052234Z-b2e7` ran through the normal CLI. The `data/` pointer now targets a schema 2 artifact (`artifacts/artifact-ff07305a3acc7d92`, re-exported after `support/PROVENANCE.md` was rewritten so the published provenance matches). The original schema 1 artifact `artifact-c04057ea8f8afbfa` and the intermediate `artifact-c64a34d83bc3df53` are still in `artifacts/`. The page was then published locally with `python3 -m editor lab publish inflation-distribution` to `public/lab/inflation-distribution/index.html` (single version, no date folder).

## Lab publication (done, local only)

- **Publisher** (`editor/lab.py`): new opt-in `versions: single` in `lab.yml` (default `dated`, so Completed Fertility is untouched). A single-version publish stages a complete folder and swaps it into `public/lab/<slug>/` (so a failed publish leaves the previous page), deletes old dated folders for that slug, and writes no redirect. `picker_html`, `published_pieces`, `versions`, `rebuild` (repoints the assets hash, never replaces `index.html`) and `write_index` handle both layouts. Docs updated: `docs/QUESTIONS_LAB_PLAN.md`, `docs/DESIGN.md`, the `lab` help line in `editor/__main__.py`.
- **Piece**: `index.html`, `piece.js`, `piece.css` replaced with the prototype's views and controls on the publisher contract (tokens, site theme, vendored d3, data inlined so it works from `file://`, data vintage shown from `metadata.json`). `lab.yml` description no longer says equal-weight. `support/PROVENANCE.md` and `README.md` rewritten; every number in PROVENANCE was taken from the output in this file.
- **Result**: `public/lab/inflation-distribution/index.html` is the page itself; no dated folder; `public/lab/index.html` links to it with the new description; Completed Fertility still resolves (its bare URL redirects to `2026-11-11/index.html` and it draws). The page loads from `file://` in headless Chrome with no console errors and no remote requests.
- **Tests run**: `python3 -m unittest editor.tests.test_lab` (17 tests: the 8 new single-version tests, the original dated tests and the Chrome tests for Completed Fertility, all OK); `tests/export.test.R`; `tests/piece.test.cjs` (7 R-reference slices); `tests/density.test.cjs` (8 R `density` fixtures for the weighted Gaussian density, worst error 6.4e-14); `tests/browser.test.py` (4 smoke tests: published layout, every control, click-a-bar item list, unavailable slices explain themselves).
- The prototype (`content/lab/inflation-distribution/prototype/`) was deleted after the page replaced it, and its server on port 8767 was stopped.
- Not mine: `editor.tests.test_questions.HomepageGuardTests.test_the_real_registry_and_the_baked_homepage_list_match_exactly` fails (6 baked homepage questions, 5 expected) because a new `content/questions/doordash` question and an edit to `public/index.html` appeared during this session from someone else's work; `lab publish` does not write `public/index.html`.

## Missing base weights (new rule, approved)

When the base weight month has no published weights at all (the whole month is absent, CPI 2025-10 and 2025-11), the slice uses the most recent earlier month with weights; never a later one; never for a single item missing inside a month that has weights. Each slice reports `weight_month` and `weight_month_requested`; the page says so when they differ. Mirrored in the page JavaScript (`piece.js`) and tested against R (`tests/piece.test.cjs`). Effects: CPI 12-month 2026-09 is now available (178 items, 97.5% covered, weights from 2025-09 instead of the unpublished 2025-10); CPI 12-month 2026-10 is still unavailable, now because of missing prices (6 items, 11.4% covered: almost no 2025-10 indexes were published), not missing weights.

## What changed

- `R/export.R`: rewritten to schema 2. Kept: `load_verified`, support hash checks, `.export-lock`, content-addressed artifact, atomic pointer swap, `scripts/update.R` CLI (untouched; it still reads `old$sources$CPI$run_id`). Added optional `piece=` and `loader=` arguments to `export_distribution` (defaults reproduce old behavior; used only to export into a scratch directory).
- Artifact per measure: item dictionary, index levels as published (CPI unadjusted and adjusted series separately), weights per item and month, `weight_total` per month, headline series ids. No rates.
- `R/export.R` also holds the reference calculations: `slice_items`, `slice_reference`, `headline_rate`, `weighted_median`, `weighted_trimmed_mean`, `index_rate`, `weight_coverage`, `read_artifact`.
- `R/diagnostics.R` (new): `pce_gap_trace`, `cpi_weight_dating_test`.
- `tests/export.test.R` rewritten; `tests/distribution.checks.R` added (the checks below).
- `support/`: the four frozen v1 lists moved to `support/legacy/` byte-for-byte; `SHA256SUMS` paths updated to `legacy/...` (hashes unchanged) and still verified by the exporter. `support/PROVENANCE.md` and `README.md` still describe the old equal-weight method and are copied into the artifact; they need rewriting in Step 3 (I did not touch them).
- Git note: `git status` now shows this directory as tracked (the files I moved appear as `D` plus untracked `support/legacy/`). I did not stage anything.

## Method as implemented (choices to know about)

- CPI: area 0000, periodicity R, months M01 to M12 only (M13 and semiannual rows excluded), seasonal U rows carry the weights. 182 distinct leaf codes over time (14 classes, 168 strata). Grid is 2011-03 to 2026-10; the first 12 months are denominators only; weights start 2012-03.
- PCE: 177 Dallas components; price matched on series code (line and label cross-checked for all 177); spending matched on BEA line number with identical label for all 177 (codes differ: `...RG` vs `...RC`, and `IA000629` vs `LA000629`). Grid 1976-01 to 2026-09. Weights are nominal spending; share = item / line 1 total.
- Weighted median: lower weighted median (first item whose cumulative renormalized weight reaches 0.5), no interpolation.
- **Trim fraction is my choice, not in the spec**: `trim` is a parameter, default 0.25 per tail. Please confirm.
- Histogram: fixed bins, left-closed, 1pp wide from -10% to +20% with open tails (32 bins). Also my choice, parameterized.
- Item must have a base-period weight strictly > 0 and both endpoints published and > 0.
- Covered share = included base-period weight / `weight_total` at the base-weight month (CPI: All items weight 100; PCE: line 1).

## Check 1: leaf weights and uncovered remainder

CPI (`leaf sum` as percent of 100; remainder = 100 minus leaf sum):

| year | months | leaves min-max | leaf sum min-max | remainder max |
|---|---|---|---|---|
| 2012 | 10 | 182-182 | 98.89-98.90 | 1.11 |
| 2013 | 12 | 181-182 | 98.65-98.91 | 1.35 |
| 2014 | 12 | 181-182 | 98.72-99.02 | 1.28 |
| 2015 | 12 | 181-182 | 98.71-98.99 | 1.29 |
| 2016 | 12 | 181-182 | 98.67-98.97 | 1.33 |
| 2017 | 12 | 180-182 | 98.39-98.98 | 1.61 |
| 2018 | 12 | 181-182 | 98.71-99.01 | 1.29 |
| 2019 | 12 | 181-182 | 98.69-99.01 | 1.31 |
| 2020 | 12 | 179-182 | 97.68-98.77 | 2.32 |
| 2021 | 12 | 179-181 | 97.72-98.44 | 2.28 |
| 2022 | 12 | 179-180 | 96.67-98.70 | 3.33 |
| 2023 | 12 | 177-181 | 97.13-98.64 | 2.87 |
| 2024 | 12 | 175-180 | 95.69-98.62 | **4.31 (2024-08)** |
| 2025 | 10 | 175-179 | 97.01-98.07 | 2.99 |
| 2026 | 10 | 175-178 | 97.47-98.44 | 2.53 |

Stated tolerance, passing in all 174 weighted months: leaf sum never above 100.05 (published rounding) and remainder at most 5 points. Months inside the span with no published weights: **2025-10 and 2025-11**. Source of the remainder (spot checks of 2024-08, 2012-03, 2026-10): the OER class SEHC exceeds its stratum SEHC01 by about 1 point (we use the class, so this is covered); the rest is strata short of their class weight (2024-08: Hospital and related services SEMD, class 2.306 vs 0.327 in strata, is 1.98 of the 4.31) and the dropped 5-character aggregates (SEEEC, SERAC, SERAS) hold weight that is dropped by rule; I did not verify whether the strata fully cover them.

PCE: the 177 lines sum to between 99.57% and 100.59% of line 1 in every month (largest absolute difference 0.594% at 1996-11). Latest month 2026-09: 99.70%. Full per-year table is in the checks output; stated tolerance 0.6%, passes.

## Check 2: CPI weight dating (evidence)

Test: unadjusted, un-annualized; base-weighted mean of item changes (renormalized) versus the All items NSA change, slices with at least 90% coverage. Offset 0 = weight dated t-k is the base; offset 1 = weight dated t-k+1 is the base (the weight dated month t is the base for month t's change).

| window | offset | months | mean abs error (pp) | RMSE (pp) | max abs (pp) | share of months offset 1 is closer |
|---|---|---|---|---|---|---|
| 1 | 0 | 172 | 0.0150 | 0.0237 | 0.109 | |
| 1 | 1 | 174 | **0.0078** | 0.0128 | 0.050 | 73% |
| 3 | 0 | 170 | 0.0281 | 0.0411 | 0.183 | |
| 3 | 1 | 171 | **0.0148** | 0.0219 | 0.096 | 69% |
| 6 | 0 | 167 | 0.0398 | 0.0618 | 0.259 | |
| 6 | 1 | 168 | **0.0255** | 0.0439 | 0.247 | 74% |
| 12 | 0 | 162 | 0.0579 | 0.0786 | 0.325 | |
| 12 | 1 | 162 | **0.0485** | 0.0690 | 0.244 | 57% |

Winner: **offset 1** in every window. Implemented as `CPI_WEIGHT_OFFSET <- 1L` (base weight month = t - k + 1; base index month stays t - k). The margin is clearest at 1 month (error halves); at 12 months it is modest (57% of months). This matches BLS's labelling of the file as the 1-month-base relative importance.

Consequence of that choice with the 2025-10/2025-11 weight gap: a 12-month change ending 2026-09 or 2026-10 needs weights dated 2025-10 or 2025-11 and is unavailable. A 1-month change for 2025-11 (weight dated 2025-11) is unavailable too.

## Check 3: weighted mean vs headline (slices passing the 90% floor)

Linear error = un-annualized k-month change from the weighted mean minus the headline change (the accounting identity). Annualized error = weighted mean of annualized item rates minus annualized headline, which also contains the convexity of compounding dispersed short-window changes.

| measure | window | slices | linear MAE (pp) | linear max (pp) | linear bias (pp) | annualized MAE (pp) | annualized max (pp) |
|---|---|---|---|---|---|---|---|
| CPI | 1 | 174 | 0.103 | 1.62 | +0.103 | 1.32 | 23.3 |
| CPI | 3 | 171 | 0.099 | 0.80 | +0.097 | 0.41 | 3.44 |
| CPI | 6 | 168 | 0.065 | 0.38 | +0.055 | 0.13 | 0.79 |
| CPI | 12 | 162 | 0.049 | 0.24 | -0.021 | 0.049 | 0.24 |
| PCE | 1 | 608 | 0.304 | 52.5 | +0.304 | 41.5 | 16,590 |
| PCE | 3 | 606 | 0.120 | 5.37 | +0.119 | 0.50 | 25.3 |
| PCE | 6 | 603 | 0.087 | 0.83 | +0.085 | 0.18 | 1.76 |
| PCE | 12 | 597 | 0.074 | 0.30 | +0.065 | 0.074 | 0.30 |

Latest available slice:

| measure | window | month | headline | weighted mean | linear err (pp) | annualized err (pp) | items |
|---|---|---|---|---|---|---|---|
| CPI | 1 | 2026-10 | 4.29% | 5.12% | 0.067 | 0.84 | 177 |
| CPI | 3 | 2026-10 | 5.72% | 6.71% | 0.236 | 0.99 | 177 |
| CPI | 6 | 2026-10 | 3.07% | 3.19% | 0.057 | 0.12 | 176 |
| CPI | 12 | 2026-08 | 3.40% | 3.28% | -0.115 | -0.115 | 176 |
| PCE | 1 | 2026-09 | 6.05% | 8.63% | 0.202 | 2.58 | 177 |
| PCE | 3 | 2026-09 | 3.56% | 3.99% | 0.105 | 0.43 | 177 |
| PCE | 6 | 2026-09 | 3.34% | 3.52% | 0.091 | 0.18 | 177 |
| PCE | 12 | 2026-09 | 3.65% | 3.75% | 0.097 | 0.097 | 177 |

Three slices used a fallback weight month and are excluded from the table above and reported here: CPI 3-month 2025-12 (weights from 2025-09), linear error -0.022pp, 176 items; CPI 6-month 2026-03 (weights from 2025-09), +0.059pp, 175 items; CPI 12-month 2026-09 (weights from 2025-09), -0.123pp, 178 items. They sit inside the range of the others. The dating test (Check 2) also skips fallback slices, since the identity only holds for true base weights; its numbers are unchanged after this rule (re-run).

Reading this:
- **12-month: reproduces well** (CPI MAE 0.05pp, max 0.24pp; PCE MAE 0.07pp, max 0.30pp). PCE bias is positive because Fisher chain aggregates are not exactly nominal-share-weighted.
- **Short windows: the weighted mean of annualized item rates does not equal the annualized headline.** At the latest 1-month slices it is off by 0.84pp (CPI) and 2.6pp (PCE), purely from compounding dispersion. The page should not present the weighted mean of annualized 1-month rates as "inflation"; the headline, weighted median and trimmed mean are better summary numbers for short windows. Flagging this for the design discussion, not changing the rate formula.
- **Unresolved data problem, PCE 1- and 3-month**: a few months have absurd annualized item rates from near-zero or sign-changing net price indexes. 1984-02 (linear error 52.5pp), 2001-10 (40.1pp), 1979-04 (27.2pp), 1983-07 (13.8pp). Cause traced for 1984-02: `DTINRG` (Net motor vehicle and other transportation insurance) has an annualized 1-month rate of 1.3e5 with weight 0.12%. Net insurance lines are premiums less normal losses, so their price index can swing wildly. Under the agreed rules (no winsorizing, no exclusions) these months pass the 90% floor and carry the outlier. Only 6 of 608 PCE 1-month months exceed 1pp linear error. I did not adjust anything; this needs a decision.
- No pass/fail tolerance was agreed for this check, so none is asserted in the script; the numbers above are the report.

## Check 4: PCE gap traced to lines

Total PCE (line 1) minus the sum of the 177 components, 2026-09: 22,452,780 minus 22,384,968 = **67,812 ($ millions) = 0.302%**. The BEA line tree was rebuilt from additivity (`pce_gap_trace`); it closes, no Dallas line is double counted, and the whole gap is two lines:

- Line 333 Net foreign travel: 54,693
- Line 145 Net expenditures abroad by U.S. residents: 13,115
- Rounding residual: 4

Same two lines explain the gap in 2025-09 (13,215 + 43,071, residual -2), 2020-09 (10,955 - 19,067), 2010-09 (7,948 - 23,290) and 2000-09 (3,556 - 21,837). Net foreign travel is negative in years when foreign visitors spend more than US residents abroad, which is why the 177-line sum runs above total PCE in the 1990s and 2010s. Per the agreed method these lines stay outside the basket (no price index in the Dallas list).

## Check 5: trimmed mean vs Dallas Fed (one FRED call: `PCETRIM12M159SFRBDAL`, `PCETRIM1M158SFRBDAL`)

The call is in `distribution.checks.R --fred` only, never in the exporter. 501 months, 1985-01 to 2026-09. Symmetric weighted trims on our 177-line basket.

12-month window:

| measure | mean abs diff (pp) | RMSE | bias | correlation | max abs diff |
|---|---|---|---|---|---|
| weighted mean | 0.60 | 0.86 | +0.01 | 0.77 | 3.23 |
| weighted median | 0.33 | 0.42 | +0.30 | 0.958 | 1.83 |
| trim 20% | 0.24 | 0.32 | +0.22 | 0.972 | 1.17 |
| **trim 25% (default)** | 0.26 | 0.34 | +0.25 | 0.974 | 1.16 |
| trim 27.5% | 0.27 | 0.34 | +0.26 | 0.974 | 1.19 |
| trim 30% | 0.28 | 0.35 | +0.27 | 0.974 | 1.24 |

1-month window (Dallas series is annualized): trim 25% mean abs diff 0.35pp, correlation 0.994, bias +0.35pp. The weighted mean of annualized rates is useless here (mean abs diff 13pp, driven by the insurance outliers above); median and trims are robust.

Latest (2026-09), 12-month: Dallas **2.26%**, ours trim 20/25/27.5/30 = 2.98/3.05/3.11/3.17%, median 3.26%, mean 3.75%. 1-month annualized: Dallas 2.84%, ours trim 25% 3.14%, median 3.00%.

Verdict: on history the trimmed mean tracks Dallas closely (correlation 0.97 to 0.99, mean abs diff 0.26pp at 12 months) with a consistent +0.25pp bias, as expected from different weights and asymmetric trims. **At the latest 12-month point the gap is 0.8pp (3.05% vs 2.26%), which is larger than "near".** I did not tune the trim to close it. I have not diagnosed why the gap is larger now than its +0.25pp historical bias (not checked: FRED vintage versus the saved BEA run, Dallas using two-period average weights and asymmetric 24/31 trims, which matter more when the distribution is skewed).

## Item counts and coverage, latest month (after the weight-gap rule and the real export)

CPI latest month 2026-10, PCE 2026-09. Covered = included base-period weight share. Weight month = the month whose weights were used (CPI: t-k+1; PCE: t-k).

| measure | window | month | items | covered | available | weight month used | weight month requested |
|---|---|---|---|---|---|---|---|
| CPI | 1 | 2026-10 | 177 | 97.9% | yes | 2026-10 | 2026-10 |
| CPI | 3 | 2026-10 | 177 | 97.9% | yes | 2026-08 | 2026-08 |
| CPI | 6 | 2026-10 | 176 | 97.9% | yes | 2026-05 | 2026-05 |
| CPI | 12 | 2026-10 | 6 | 11.4% | **no (missing prices)** | 2025-09 | 2025-11 (fallback) |
| CPI | 12 | 2026-09 | 178 | 97.5% | yes | 2025-09 | 2025-10 (fallback) |
| CPI | 12 | 2026-08 | 176 | 97.0% | yes | 2025-09 | 2025-09 |
| PCE | 1 | 2026-09 | 177 | 99.7% | yes | 2026-08 | 2026-08 |
| PCE | 3 | 2026-09 | 177 | 99.8% | yes | 2026-06 | 2026-06 |
| PCE | 6 | 2026-09 | 177 | 99.7% | yes | 2026-03 | 2026-03 |
| PCE | 12 | 2026-09 | 177 | 99.7% | yes | 2025-09 | 2025-09 |

Other CPI: 1-month 2025-10 and 2025-11 are unavailable (no 2025-10 prices); 2025-12 is 173 items at 94.0%; 2026-01 174 items at 97.5%. Earlier tables in this file that show CPI 12-month 2026-09 as unavailable for missing weights are superseded by this one.

## Artifact size

Real artifact `artifact-ff07305a3acc7d92`: `distribution.json` 2,146,676 bytes (about 837 KB gzipped), same content as the scratch export; `metadata.json` about 3.2 KB. The published page inlines both files (index.html 2.15 MB). Content: CPI 188 months, 183 items including headline, 330 index series; PCE 609 months, 178 items (178 index series).

## Commands run

```
Rscript content/lab/inflation-distribution/tests/export.test.R
Rscript content/lab/inflation-distribution/tests/distribution.checks.R run-20261110T133246Z-19a4 run-20261111T052234Z-b2e7 --fred
```

Test output (final line): `Schema 2 exporter tests passed: calendar endpoints, series type, base weights, 90% floor, statistics, histogram, leaf rule, PCE mapping, saved-run integration, round trip, last-good pointer.` Checks output ends `All stated checks passed.` Tests cover: exact calendar endpoints and no positional lags, `value_interp` and M13/semiannual rows having no influence, series-type rule, base-weight dating and renormalization, 90% floor, median/trim/threshold/histogram on hand-computed slices, CPI leaf rule on a synthetic table, PCE mapping drift and repeated-row disagreement failing loudly, JSON round trip, exporter refusing the stale CPI run, last-good pointer preserved on failure, and a full scratch export.

## Not done, not worked, or unsure

1. The CPI run is still stale-status; refresh with a complete run when one exists (the export then records no tolerated inputs).
2. The two bullets above on short-window annualization and the PCE net-insurance outliers need a decision before the page leads with any "mean" view.
3. Dallas comparison at the latest point is 0.8pp apart, undiagnosed.
4. Trim fraction (0.25), histogram bins and the lower weighted median are my choices, flagged above.
5. `distribution.checks.R` takes about 5 minutes (dating test and 8 windows over 600 months in plain R loops); fine for checks, not for the exporter, which only computes latest-month slices.
6. In the 2024-08 remainder breakdown I looked at three months by hand, not every month.
7. The PCE gap tree parser is inferential (no parent codes in the flat file); it closes for the five months shown. An earlier version failed on "Less:" and negative lines; I fixed that and did not re-run 1992-09 or every month.

## Check 5b: Dallas-style comparison (follow-up, diagnostics only)

You were right that Check 5 compared different objects. Dallas trims each month's 1-month item changes (lower 24% and upper 31% of weight) and compounds the monthly trimmed means; it does not trim 12-month item changes. This section does it that way. Code: `weighted_trimmed_mean_asym`, `dallas_hard_trimmed_mean`, `dallas_month_items` in `R/diagnostics.R`; section 5b of `tests/distribution.checks.R` (run with `--fred --only-5b`; `--only-5b` just skips the slow sections 2 and 3). `export.R` is unchanged. The FRED data from Check 5 was not cached (it lived in a temp dir), so this run made one new `getFRED` call for the same two series (`PCETRIM1M158SFRBDAL`, `PCETRIM12M159SFRBDAL`).

Variants, all on the 177-line basket:
- `ours_frac`: our base-period weights (nominal share at t-1, renormalized), asymmetric 24/31 trim with fractional boundary items (the same mechanics as our symmetric trim).
- `ours_hard`: our weights, Dallas' hard rule as coded in `tidyusmacro::getDallasTrimPCE` (an item is trimmed only if it lies entirely inside the trimmed share; boundary items kept whole).
- `dallas_w`: Dallas two-period average weights (half the share of q_t*P_(t-1), half the share of q_(t-1)*P_(t-1), q = nominal/price), hard rule.
- `dallas_w_frac`: Dallas two-period weights, fractional boundaries.

(1) 1-month, annualized, versus `PCETRIM1M158SFRBDAL` (585 months, 1978-01 to 2026-09):

| variant | mean abs diff (pp) | bias (pp) | RMSE (pp) | correlation | max abs (pp) |
|---|---|---|---|---|---|
| **ours_frac** | **0.018** | +0.017 | 0.023 | 1.0000 | 0.12 |
| ours_hard | 0.086 | +0.052 | 0.144 | 0.9972 | 0.81 |
| dallas_w (hard) | 0.080 | +0.035 | 0.135 | 0.9974 | 0.76 |
| dallas_w_frac | 0.002 | -0.000 | 0.003 | 1.0000 | 0.005 |

Latest, 2026-09: Dallas 2.84%; ours_frac 2.85%; ours_hard 2.85%; dallas_w 2.84%; dallas_w_frac 2.84%.

(2) 12 compounded monthly trimmed means (each de-annualized, multiplied, minus 1), versus `PCETRIM12M159SFRBDAL` (574 months, 1978-12 to 2026-09):

| variant | mean abs diff (pp) | bias (pp) | RMSE (pp) | correlation | max abs (pp) |
|---|---|---|---|---|---|
| **ours_frac** | **0.017** | +0.017 | 0.019 | 1.0000 | 0.048 |
| ours_hard | 0.055 | +0.053 | 0.075 | 0.9995 | 0.26 |
| dallas_w (hard) | 0.043 | +0.036 | 0.061 | 0.9996 | 0.22 |
| dallas_w_frac | 0.002 | -0.000 | 0.003 | 1.0000 | 0.005 |

Latest, 2026-09: Dallas **2.26%**; ours_frac **2.27%**; ours_hard 2.28%; dallas_w 2.27%; dallas_w_frac 2.26%. The last six months of ours_frac track Dallas within 0.02 pp (2.39/2.45/2.30/2.31/2.22/2.27 vs 2.38/2.44/2.28/2.29/2.20/2.26).

(3) What two-period weights close:
- With fractional boundaries (the apples-to-apples comparison for `ours_frac`), the remaining gap goes from 0.018 to 0.002 pp mean abs difference at 1 month, and from 0.017 to 0.002 pp at 12 months. Bias goes from +0.017 to about 0. That is about 87% of an already tiny gap.
- With the hard rule, two-period weights close little (1 month 0.086 to 0.080; 12 months 0.055 to 0.043).

Conclusions:
1. The 0.8 pp gap at the latest 12-month point in Check 5 was entirely the method mismatch (12-month item changes trimmed, symmetric trim). Done the Dallas way, our basket and weights reproduce the published series to 0.02 pp on average and 0.05 pp at worst over 574 months. This also confirms the 177-line mapping, the price series and the spending weights independently.
2. **The published Dallas series matches fractional boundary trimming, not the hard rule.** The hard rule is how `getDallasTrimPCE` flags `is_trimmed` in its panel, but a trimmed mean built from that flag is 0.04 to 0.09 pp off on average and up to 0.8 pp in a month; fractional boundaries match to 0.002 pp. I take that to mean Dallas' computation cuts boundary items partially, and that the panel flag is only a labelling convention. I have not read Dallas' documentation to confirm this; it is inferred from the numbers.
3. Check 5's verdict ("at the latest point 0.8 pp apart, undiagnosed") is superseded: diagnosed, and not a problem with the basket.
4. Still open from before: the weighted mean of annualized 1-month rates and the PCE net-insurance outliers. They do not affect these comparisons because trimming removes the outlier items.
5. Our spec's symmetric trim (default 0.25) remains a separate design choice. If the page shows a "trimmed mean" meant to match Dallas, the asymmetric 24/31 fractional version applied to 1-month changes and compounded is the one that reproduces it; that is a Step 2 decision for you, not a rule I changed.
