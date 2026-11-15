> November 15 UI update: the approved Chart Desk is now the current single-version page, with overlays, view-only tail cropping, threshold shares and PNG export. The mathematical module and artifact are unchanged. Earlier status notes below describe previous stages.

# Inflation distribution project: agreed method and remaining work

## Status (updated 2026-11-14)

Written so another model can pick this up. Details and numbers: `distribution_results.md`.

**Done (Step 1, plus a prototype):**
- `R/export.R` exports schema 2 (item dictionary, index levels as published, weights per item and month, no rates). The real export has run: `data/` points to `artifacts/artifact-ff07305a3acc7d92` (schema 2); the old schema 1 artifact `artifact-c04057ea8f8afbfa` is still in `artifacts/`. Built from CPI `run-20261110T133246Z-19a4` and PCE `run-20261111T052234Z-b2e7`.
- R reference calculations: `slice_reference()` in `R/export.R` (items, series type, base and renormalized weights, item count, covered share, 90% floor, mean, median, trimmed mean, threshold count and share, histogram).
- Settled by test: CPI base weight for a k-month change ending in t is the weight dated t-k+1 (`CPI_WEIGHT_OFFSET <- 1L`; the weight dated t is the base for month t's change).
- Run guard: `load_verified` accepts a `stale` CPI run only if every missing required input is one the exporter does not read (it reads `index_sa`, `index_nsa`, `weight_1m`); tolerated inputs are printed and recorded in `metadata.json`. PCE has no tolerance.
- Whole-month weight gaps (CPI 2025-10 and 2025-11): the base weight month falls back to the latest earlier month with published weights; each slice reports the weight month used. Single missing items are never filled.
- Diagnostics (`R/diagnostics.R`, `tests/distribution.checks.R`): weight dating, headline reproduction, PCE gap traced to lines 333 and 145, comparison with the Dallas Fed trimmed mean (reproduced to 0.02 pp using 1-month items, 24/31 fractional trim, compounding).
- The page: `content/lab/inflation-distribution/{index.html,piece.js,piece.css}` (plain working version of the views and controls; visual design is a later step), published locally as a single-version Lab piece at `public/lab/inflation-distribution/index.html` (`versions: single` in `lab.yml`, publisher change in `editor/lab.py`). Its math is tested against R: `tests/piece.test.cjs`, `tests/density.test.cjs`, smoke test `tests/browser.test.py`.
- Tests: `Rscript content/lab/inflation-distribution/tests/export.test.R`; `Rscript tests/piece-fixtures.R` then `node tests/piece.test.cjs`; `Rscript tests/distribution.checks.R CPI_RUN PCE_RUN [--fred]`.

**Remains:**
1. Visual design of the page, and the choices below. The page already implements the views; Step 2 is now design and wording, not building.
2. Decisions for Mike before the page leads with them: default trim fraction (0.25 symmetric is a placeholder; the Dallas-matching version is 24% lower / 31% upper applied to 1-month changes and compounded), histogram bins, which summary numbers to feature (the weighted mean of annualized short-window rates does not reproduce the headline), and handling of the PCE net insurance lines (`DTINRG` etc.), whose price indexes produce absurd monthly rates in a few months (1984-02, 2001-10, 1979-04, 1983-07).
3. Design review, then a deliberate decision on committing and on any public deployment. `support/PROVENANCE.md` and `README.md` have been rewritten for the new method. The page is published locally only; nothing has been committed.
4. Open items: the `data/` pointer and `prototype/distribution.json` hold the export from the stale-status CPI run; refresh with `scripts/update.R` when a complete CPI run exists (it will then record no tolerated inputs). The release scripts have not been changed or re-tested against schema 2. Republish after any re-export with `python3 -m editor lab publish inflation-distribution`.


Agreed with Mike on 2026-11-14. This replaces the earlier equal-weight, frozen-basket plan. The purpose of the piece: show whether inflation is in tail items or the bulk of the basket, and produce talking points such as "out of X items covering nearly 100% of the basket, N items rose more than 3% over the past year, and Y% of the basket rose more than 4%".

## Why the earlier version is being replaced

- The frozen 140 CPI series cover only 83 to 86% of relative-importance weight. `seasonal == 'S'` dropped every item BLS does not seasonally adjust (limited service meals, wireless phone service, health insurance, about 33 items).
- The frozen 126 PCE "Level 4" series sum to 91% of nominal PCE in 1960 and 102 to 103% now (parents mixed with leaves, nonprofit gross-output lines double counted).
- Membership was matched on label strings from a 2020-era list.
- Variable coverage had no floor: the October 2025 collection gap leaves 5 CPI categories for some windows.

What was correct and is kept: exact calendar endpoints, the rate formula `(I_t / I_{t-k})^(12/k) - 1`, never reading `value_interp`, run hash verification, the content-addressed artifact with atomic pointer swap and last-good preservation, and the browser density code (matches R to 5e-13).

## Agreed method

1. **CPI basket, rebuilt each month from published weights.** Universe: US city average (area 0000), items with a relative-importance weight that month (`weight` column of the saved CPI table, sourced from `cu.aspect`). Leaves are `SE` item strata (6-character codes) plus expenditure classes (4-character codes) with no weighted stratum that month. Drop intermediate sub-aggregates (SE codes that are neither 4 nor 6 characters, e.g. SEEEC, SERAC, SERAS). Use the class SEHC for owners' equivalent rent instead of its single stratum SEHC01. Strata whose class has no weight that month (SEHP01 to SEHP04) are leaves. Where published strata fall short of the class weight, keep the strata and report the remainder as uncovered weight. Never invent a price.
2. **PCE basket.** The 177 lines of `tidyusmacro::dallasTrimPCEcomponents`, matched on series code with line number and label as cross-checks against the saved run. Prices from U20404, nominal spending from U20405.
3. **Weights.** Base-period expenditure weights: for a k-month change ending in month t, the item's share at t-k. CPI uses relative importance; PCE uses nominal share of total PCE (line 1). Item count is an alternative view (a vector of ones), not a separate dataset.
4. **Series type (CPI).** The 12-month window uses unadjusted indexes for every item, matching what BLS publishes. Windows of 1, 3 and 6 months use the seasonally adjusted series where both endpoints are published, otherwise the unadjusted series. Record which series each rate used.
5. **Missing data.** An item enters a slice only when both published endpoints exist and are positive and it has a base-period weight. Remaining weights are renormalized. A slice is unavailable when covered base-period weight is below 90%. No interpolation, no bridging of prices. Amended 2026-11-14 (approved by Mike): when the base weight month has no published weights at all (CPI 2025-10 and 2025-11), the most recent earlier month with weights is used, never a later one, and never for a single item missing inside a month that has weights; each slice reports the weight month used and the page says when it differs. CPI base weight month is t-k+1 (weight dated t is the base for month t's change), settled by test.
6. **History.** CPI from March 2012 (first month with weights). PCE from January 1977 (first month all 177 components have prices). Earlier index values are kept only as denominators.
7. **Storage.** The artifact stores index levels as published and weights per item and month, plus the item dictionary. Rates and all views are computed downstream. Schema version 2.
8. **Views (page, later step).** Fixed-bin histogram, threshold share over time, summary numbers (headline, weighted median, trimmed mean) and the smoothed density are all built; the default is chosen after Mike sees them. Every slice reports item count, covered weight share, and both the number of items and the share of the basket above a threshold.

## Checks that must pass

- CPI leaf weights sum to 100 within a stated tolerance in every month; report the uncovered remainder by month.
- Weight dating: determine whether the weight dated month t is the base for month t's change or the end-of-month share, by testing which dating makes weighted item changes reproduce All items. Use the winner.
- Weighted mean of item changes reproduces the headline change (CPI All items unadjusted for 12-month, adjusted for 1-month; PCE line 1) within a reported tolerance.
- PCE: trace the roughly 0.3% gap between the 177 components and total PCE to specific lines.
- PCE trimmed mean on this basket lands near the Dallas Fed published series (close, not identical: Dallas uses two-period average weights and asymmetric trims).

## Step order

1. Exporter, R reference calculations and tests (in progress, programmer agent). Results go to `distribution_results.md`.
2. Page views in `piece.js`, tested against R fixtures. The current page reads schema 1 and will not load a schema 2 artifact until this step is done.
3. Methods text, design review, publish. Publishing stays a deliberate, separate step.

## Key files

- `content/lab/inflation-distribution/R/export.R`, `scripts/update.R`, `tests/`
- `content/lab/inflation-distribution/piece.js`, `index.html`
- `content/lab/inflation-distribution/support/` (old frozen lists; the directory is untracked in git, so nothing here may be deleted, only moved to `support/legacy/`)
- Saved runs: CPI `run-20261110T133246Z-19a4` (October 2026), PCE `run-20261111T052234Z-b2e7` (September 2026)
- `collections/cpi/scripts/release.sh`, `collections/pce/scripts/release.sh` (call `scripts/update.R`; keep its command-line interface)
