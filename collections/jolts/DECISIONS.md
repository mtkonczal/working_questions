# JOLTS decisions and open questions

The economics inventory is `INVENTORY.md` (Head of Macro, 2026-11-11). This file records what the port did with it.

## Decided by the conductor on 2026-11-11, awaiting Mike's confirmation

1. **The source's empirical definitions are replicated exactly, including the ones the inventory flags as questionable.** No corrections.
   - Matching efficiency is computed as coded: total private hires rate over (unemployment rate^0.4 x total private job openings
     rate^0.6), divided by its December 2019 value. The inputs are rates with different denominators and different populations (total
     private JOLTS rates against the total civilian unemployment rate). The source's subtitle printed the inverse of the expression; the
     chart text here describes what is plotted.
   - Baseline windows are the source's: calendar 2019, calendar 2017, and July 2017 to June 2018. The last one is editorial (chosen
     because unemployment averaged 4.1%); the source's check on that average is kept and the caption states the window.
   - The industry chart keeps State and local next to total private and leaves Federal out, as in the source.
2. **Data come from the BLS API, not the jt flat files.** The source repo used `tidyusmacro::getBLSFiles("jolts", <contact address>)`,
   which reads `download.bls.gov/pub/time.series/jt/` and needs a contact address in the request. This collection pulls the same
   published series through the BLS Public Data API v2 with `BLS_KEY`, as `collections/jobs` does (the fetch code is copied from
   `collections/jobs/R/sources/bls_api.R`, not sourced across collections). One agency, one mechanism, no contact address. The API
   returns the same published values as the flat files; this was not compared file against file here, because the flat files were not
   downloaded.
   Consequence: industry names do not come from `jt.industry`. They are in `config.yml` (`series.industries`), taken from the inventory.
3. **Unemployment comes from BLS, not FRED.** `LNS14000000` (the published one-decimal rate, the series behind FRED `UNRATE`) and
   `LNS13000000` (the series behind FRED `UNEMPLOY`) are pulled in the same API request, so a build needs one saved run and no second host.
4. **October 2025 unemployment stays missing in the data and the line is drawn straight across it, following the jobs-page rule.**
   No household survey was taken. In `data.csv` and in every calculation the month has no value: nothing is interpolated and the row is
   not dropped (matching efficiency for 2025-10 is NA). For display only, `jolts-openings-vs-unemployed` and
   `jolts-matching-efficiency` carry `bridge_dates: ["2025-10-01"]`, so the line is continuous across that one month and the tooltip
   reads "No data". This is Mike's standing decision of 2026-11-05 (`public/site/renderer.js::bridgeRows`, used on the jobs page): the
   missing October 2025 survey month is the one gap a line bridges; every other gap stays a break. The caption names the missing month.
5. **Held figures.** Anything needing a scatter or path chart type (both Beveridge curves, the three Phillips-curve charts) or a price
   series from FRED stays held, registered with its reason.

## What the first refresh found (run `run-20261111T053402Z-b5e4`, retrieved 2026-11-11 05:34 UTC)

The inventory could not check these offline. From the saved run:

1. **Latest JOLTS month: 2026-09**, for all 15 pinned JOLTS series, flagged preliminary (`P`). Confirmed; the reference month is right.
2. **The twelve industry series IDs all exist and return data**, one value for every month from December 2000 through September 2026,
   no missing or suppressed values. The API itself could not confirm their names: BLS returned "Unable to get Catalog Data" for every
   JOLTS series (titles came back only for the two CPS series). **The pairing is confirmed from the source repo instead**:
   `BLS-JOLTS-Analysis/data/jolts_august_2022.dta` (an R data file despite its extension: `jt.data` joined to `jt.industry` by the old
   loader) carries all twelve IDs, and each one's `industry_text` equals the `bls_label` in `config.yml`, with one difference in wording:
   in 2022 BLS called industry 600000 "Education and health services"; the inventory and `config.yml` use the current name, "Private
   education and health services". Checked by the Head of Macro and re-checked by the programmer on 2026-11-11.
3. **October 2025 JOLTS data are present** for all 15 JOLTS series. There is no JOLTS gap; `known_gaps.jolts` is empty.
4. CPS in the same run: latest month 2026-10 (one month ahead of JOLTS, as the inventory expected); October 2025 has no value in either
   CPS series (BLS returns "-").
5. The source's guard on the July 2017 to June 2018 window passes: the unemployment rate averaged 4.117% over those twelve months.

## Choices made in the port, awaiting Mike's confirmation

6. **CPS is used through one month after the reference month** (`cps_months_ahead: 1`). On `jolts-openings-vs-unemployed` the unemployed
   line therefore runs to October 2026 while openings end in September 2026, as in the source's full join. Every other chart uses
   unemployment only on JOLTS months. Set it to 0 to cut both lines at the reference month.
7. **A build uses JOLTS through its reference month only**, so a run pulled after a later release still builds the month it was asked for.
8. **Missing months stop the build** unless listed in `known_gaps`. The source would have skipped silently.
9. **Baselines must be complete.** A baseline window with a missing month is an error; the source's `mean()` would have returned NA.
10. **Display differences from the source PNGs, none of which change a number:** every line is navy with a coral dashed baseline (the
    source colours the three measures differently); the industry panels wrap long names; each chart's longest window is the source's
    display start, with shorter windows offered; the matching-efficiency chart shows a dotted line at 1.
11. **Two charts are allowed a second caption line** (`caption_lines: 2` in the chart YAML; the build check otherwise holds every
    caption to one line of 120 characters). `jolts-matching-efficiency` states what the index is (the expression, the populations, the
    base month), the missing month and the preliminary latest month. `jolts-openings-vs-unemployed` says where each line ends, because
    the unemployed line runs a month past openings and both ends are labelled. The chart-text standard permits a second line only when a
    caveat changes how the chart is read and says to ask first; the conductor asked for this content, so it awaits Mike.
    Every JOLTS caption says "Latest month preliminary" when BLS flags the reference month with footnote `P`.
12. **Neutral titles** replace "Hires and Quits Sit Below 2019 Levels; Job Openings Have Nearly Returned", "Compared With 2017, Job
    Openings Are Higher but Hires and Quits Are Lower", "In 2017-18, With 4.1% Unemployment, Hiring and Quits Ran Higher Than Today" and
    "Matching Efficiency Remains Well Below Its December 2019 Level". The openings-against-unemployed title no longer changes with the data.
13. **`01_monthly_analysis.R` is not copied into this repository**, because it hard-codes a personal contact address. Its hash is recorded
    in `support/legacy_snapshot/PROVENANCE.md`; the function file it sources is copied verbatim.

## Parity record (first run, reference 2026-09)

There are no numeric fixtures for JOLTS (the source repo holds no saved 2026 data). Parity is against the original code:

- `draw_three_headlines` (all three baselines), `job_openings_by_industry` and `draw_efficiency_curve`, evaluated from the verbatim
  copy on the saved run, plot the same values as this collection's builders for every month and every baseline (exact for the series,
  1e-4 for baselines because the spec rounds them to four decimals, 1e-12 for matching efficiency).
- Limit of that test: the data frame handed to the source functions is rebuilt from the API run, with the text columns the source filters
  on (`dataelement_text`, `industry_text`, `industry_display_level`) filled from `config.yml`. It tests the transformations, not the
  source's text-based selection of series, and not the flat files against the API.
- Openings against unemployed: the two series divided by 1,000, checked against the raw API values; the jobs repo script itself was not
  executed (it calls the network).
- Not checked: the rendered PNGs.

## Open questions for Mike (from the inventory)

1. Unemployment from BLS instead of FRED: confirm (done here on the conductor's decision).
2. Add a scatter/path chart type? It would unlock both Beveridge curves and the three Phillips-curve charts.
3. Matching efficiency: is hires over u^0.4 v^0.6 the intended series, and is total private against the total unemployment rate deliberate?
4. Are the two 2017 baseline variants monthly staples or a one-time comparison?
5. Openings by industry: keep State and local with total private, keep Federal out?
6. Which Beveridge pairing is standard: total nonfarm openings and total private quits, or one population for both?
7. A prior-month revisions chart once two runs are saved?

## 2026-12-01 changes (Mike)

- **Basis: total nonfarm.** The hires, quits and job openings rates, the by-industry "Total" panel, the matching-efficiency inputs and the three-measures charts now use the total nonfarm series (`JTS000000000000000HIR/QUR/JOR`), replacing total private. The legacy-parity test (`tests/run_tests.R`, "ORIGINAL CODE") selects total private by ID, so it is skipped until it is pointed at a total private run.
- **New charts.** `jolts-beveridge-curve` (now built), `jolts-hires-beveridge`, `jolts-quits-beveridge` (built; no longer held): the rate against the unemployment rate, one point per month, joined in date order, colored by era (Dec 2000 to 2019, 2020 to 2024, 2025 on). They use renderer type `scatter` with `curves`, `dot_r` and `height`. `jolts-hires-by-industry` and `jolts-quits-by-industry` repeat the openings panel layout (12 panels, each against its 2019 mean). The refresh pulls the 36 industry series (JOR, HIR, QUR for the same 12 industries).
- **Three-measures colors.** Hires, quits and job openings each get their own color, and each dashed baseline repeats its own line's color.
- **Order.** Section 01 measures, 02 by industry (openings, hires, quits), 03 Beveridge curves (openings, hires, quits) then matching efficiency, 04 the held Phillips-curve charts.
