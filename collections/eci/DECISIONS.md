# ECI decisions and open questions

The economics inventory is `INVENTORY.md` (Head of Macro, 2026-11-11). This file records what the port did with it.

## Decided by the conductor on 2026-11-11, awaiting Mike's confirmation

1. **Seven charts are built; two are held as the inventory says.** `eci-health-share` needs the ECEC, a second BLS survey released a quarter earlier,
   and its contributions are the source's own approximation. `eci-unrate-cross` is a scatter and its SIC/NAICS stitch is unverified. The source's
   empirical definitions are replicated exactly: BLS's one-decimal rates are compounded, baselines and display starts are hard-coded as in the source,
   headline CPI-U is the only deflator, and the SIC history is drawn where it overlaps NAICS.
2. **Source: the BLS API with `BLS_KEY`** for the ten ECI series and for CPI-U (`CUSR0000SA0`), in one saved run (the source repo used
   `getBLSFiles("eci", <personal contact address>)`, the ci flat files, plus a separate API loader for CPI-U). The fetch code is copied from
   `collections/jolts/R/bls_api.R` (not sourced across collections), with quarterly dating (`Q01`..`Q04` -> March, June, September, December, the
   convention of `tidyusmacro::bls_parse_period`).
   **First-refresh check against the flat files** (`scripts/verify_against_flatfiles.R`, run 2026-11-11 05:51 local, flat files downloaded into a scratch
   folder outside the repository, contact address read from `BLS_CONTACT_EMAIL` and never printed or saved):
   - **1,018 ECI values compared across the 10 series, maximum absolute difference 0** (first quarter 2001 Q1, or 2006 Q1 for the incentive series;
     last 2026 Q3; 103 quarters per series, 83 for the incentive series, 111 for the health series). No value appeared only in the API.
   - 68 values appeared only in the flat file: the health insurance series (`CIU2150000000000A`) begins in 1982 and the refresh asked for 1999 on, so
     1982 Q1 to 1998 Q4 were outside the request. No chart uses them (the health chart starts in 2002).
   - **Every pinned series ID exists in `ci.series`** and its BLS title matches its role: the four 3-month series and the index are the private and civilian
     wages and total compensation series, `CIU2020000000710Q` is "Wages and salaries for private industry workers, excluding incentive-paid occupations,
     3-month percent change", `CIU2150000000000A` is health insurance, `CIU2020000000000A` is wages and salaries (12-month).
   - **Union and nonunion are confirmed:** `CIU2020000000510A` is subcell 23 = "Union" and `CIU2020000000520A` is subcell 24 = "Nonunion" (`ci.subcell`).
   - **CPI-U (API) against the CPI collection's flat-file run `run-20261110T133246Z-19a4`:** 333 monthly values compared, maximum absolute difference 0, first
     1999-01, last 2026-10; October 2025 is missing in both.
   - The API returned no catalog text (series titles) for these series, so labels live in `config.yml`; the titles above come from `ci.series`.
3. **The seasonal adjustment replicates the source: the same package and the same call.** `seasonal::seas(ts(values, start = c(min(year), 2), frequency = 4))`
   with defaults (X-13ARIMA-SEATS), `final()`, and the source's date construction from `time()` shifted back one month. That shift is right only if the first
   observation is a first-quarter value; the build asserts it, and also that the series has no gap, no annual row and no non-quarterly period, and that the
   shifted dates equal the rows' own dates, and **stops** otherwise (the chart is PENDING). If `seasonal` or its X-13 binary is not installed it stops;
   nothing else is substituted. The condition holds in the first run: `CIU2020000000710Q` begins 2006 Q1 in both the API and `ci.series`. The run uses
   `seasonal` 1.10.0 and `x13binary` 1.1.61.2 (recorded in the chart's `metadata.json`). One call differs in form, not in result: the source calls
   `as.Date()` on a `yearmon` with `zoo` attached (`library(xts)`); here `zoo::as.Date.yearmon` is called explicitly.
   **Disclosure, awaiting Mike (the adjustment itself is as coded and is not changed):** the source builds `ts(values, start = c(first_year, 2), frequency = 4)` although
   the first observation is 2006 Q1. The plotted dates come out right, because the source's later one-month shift undoes the label, but **X-13 itself runs with every
   quarter labelled one quarter late.** The default Easter regressor and the automatic outlier therefore land in the wrong quarter: the Easter coefficient is -0.073 as
   coded against +0.086 with true quarter labels, and the automatic outlier is AO2020.3 as coded against AO2020.2 with true labels. The Head of Macro's rerun with true labels
   shows the effect: up to 0.27 pp annualized in single quarters (2025 Q2 is 3.675 as coded against 3.583), the 2018-19 line 3.0056 against 3.0400, and the latest quarter 3.1961
   against 3.1966. **The build replicates the source; the first-quarter assertion validates the dates only, not the adjustment.** Also, the adjusted history is
   re-estimated on the whole series every run, so it revises each quarter (up to 0.06 pp unannualized when 2026 Q3 was added). Mike's call: keep the source's labelling
   or use true labels.
4. **The wage-versus-CPI charts are two lines.** The source's shaded gap between the lines (`ggh4x::stat_difference`) is dropped, as is the shaded gap on the
   health chart: the renderer has no band between two lines. Both gaps are visible as the distance between the lines.
5. **Quarter wording instead of a renderer change.** The shared renderer has no quarter option (its axis format is `%b\n%Y` and its tooltip `%B %Y`), so it
   was not touched; the axis still reads "Sep 2026" for 2026 Q3. Each caption says "Quarterly through 2026 Q3", generated from the data; window buttons read
   "4 Quarters", "8 Quarters", "Max (2001 Q1)" and so on.

## Choices made in the port, awaiting Mike's confirmation

6. **Every ECI series must be contiguous at three-month spacing**, and every CPI-U month must be present outside `known_gaps` (October 2025). Either failure stops
   the build (the quarterly lags and the X-13 time series are positional). All ten ECI series are contiguous in the first run.
7. **A build uses data through its reference quarter only.** CPI-U in the first run reaches October 2026, one month past the quarter; the extra month is ignored.
8. **Display differences from the source PNGs, none of which change a number:**
   - Not drawn, because the renderer has no such option: the value labels on the bars (four measures, seasonally adjusted series), the shaded gaps, and the
     direct "Health insurance / Wages" end labels in the source's form (the shared end labels show the values).
   - The four-measures panels share one y axis, as in the source (`facet_wrap` default); so do the union and nonunion panels.
   - `eci-health-vs-wages` is one chart with two windows ("Since 2018 Q1" and the full history from 2002 Q1) where the source drew two. Both dotted markers (the
     Affordable Care Act signing, 2010-03-23, and 2025 Q1) are drawn; the source drew them only in the long version, so the 2025 marker also shows in the short window.
     The source's marker text ("2025 Q1: health insurance outruns wages") is shortened to "2025 Q1" and "ACA signed".
   - The long-history chart draws the SIC and NAICS series where they overlap (19 quarters, 2001 Q1 to 2005 Q3), as the source does. Its caption reads "SIC through 2005 Q3;
     NAICS from 2001 Q1." (an earlier draft said "SIC to 2005 Q3, NAICS after", which was wrong: the two overlap).
   - **Fixed y-axis domains, a display choice.** The spec sets one y-axis domain, computed from the plotted data when the chart is built and including zero, shared by the panels of
     `eci-four-measures` and `eci-union-yoy`; the source let ggplot choose (a shared axis for `facet_wrap`, with the column charts anchored at zero and the union lines scaled to
     their data). The domain does not change with the date window the reader selects.
9. **Neutral titles** replace "ECI Wage Growth Cools Across All Four Measures in Q3 2026", "Fed's Favorite Measure Holds at 3.2%", "Nominal Wages in Line With
   Late 1990s Values.", "Inflation Outran ECI Wages in Q3 2026", "This is the Story of a Cost-Push Shock Playing Out", "Union Wage Growth Rebounds to 4.3%, Nonunion
   Slips to 3.0%", "Health Insurance Costs Are Growing at Twice the Pace of Wages" and "Health Insurance Costs Have Pulled Away From Wages Since 2025". In the first run the
   published figures behind them check out: union 4.3 and nonunion 3.0, the adjusted incentive-excluded series 3.2 annualized, private wages 3.24 below CPI-U 4.56, and
   health insurance 6.4 against wages 3.1 (ratio 2.06; 1.66 to 1.94 in the five quarters before, so "about twice" at most).
10. **Real wages are ECI wages and salaries over headline CPI-U**, as in the source. The ECI holds job mix and hours constant; this is not take-home pay or average hourly earnings.
11. **Two files are not copied into this repository** because each hard-codes a personal contact address in its `getBLSFiles()` call: `0_ECI_monthly_analysis.R` (the entry
    point) and `scripts/03_healthcare.R`. Their hashes are in `support/legacy_snapshot/PROVENANCE.md`. The other source functions are copied verbatim. The health chart is
    therefore checked against the source's saved values, not its code.
12. **The frozen history files are byte copies** (hashes in `support/SHA256SUMS`) with two different date conventions, which the code treats separately; only the 3-month file is read.

## Parity record (first run, `run-20261111T144509Z-bcd2`, reference 2026-09)

- **Fixtures** (all reproduced): CPI-U 3-month annualized and 12-month at five quarter-ends (4.5623, 2.7837, 5.3324, 2.2215, 3.5429 and 3.7173, 3.4635, 3.2860, 2.6533, 3.0226
  percent) and the index levels 336.298, 332.568, 324.245; the frozen SIC history (103 quarters, 1980 Q1 2.4 to 9.95 percent, 2005 Q3 0.7 to 2.83); the source's saved
  `fig1_health_vs_wages_2002.csv` (all 99 quarters of health insurance and wage growth, 2002 Q1 to 2026 Q3, equal to the API values); union 4.3 and nonunion 3.0.
- **The verbatim functions of `02_ECI_analysis.R`**, evaluated on the saved run (the source's CPI loader stood in for by the run's CPI-U), plot the same numbers as this
  collection: the four measures, the SIC and NAICS lines, the seasonal adjustment itself (values and dates identical to 1e-12), its chart data and 2018-19 line, both
  wage-versus-CPI charts, and union and nonunion (to 1e-10, the line to the spec's four decimals).
- **Not checked:** there is no saved external value for the seasonally adjusted series (the source's headline "3.2" is consistent with the 3.196 computed); the held charts; the
  rendered PNGs; the source's entry point and `03_healthcare.R` code (not copied); and whether BLS revises the seasonally adjusted series after publication (the first run is the only vintage).

13. **Open: is the frozen SIC history seasonally adjusted?** Not established. `support/eci_long.csv` carries only the label "ECI Wage Growth (SIC)" and the source says only that
    the data are "originally from https://www.bls.gov/eci/data.htm"; the source's own caption calls the whole chart "seasonally adjusted" but does not say how the SIC file was
    obtained. The `eci-long-history` caption therefore says only that the NAICS series is seasonally adjusted and does not claim it for SIC. Mike or BLS's data page can settle it.

## Open questions for Mike (from the inventory)

1. Real wages: headline CPI-U only, or also PCE prices or average hourly earnings?
2. The shaded gap: dropped (two lines, built here) or hold both wage-versus-CPI charts until the renderer can draw a band between lines?
3. `eci-incentive-sa`: migrated with the dating check (built here) or held; and is the X-13 default specification the one you intend?
4. Are the health insurance charts a standing quarterly figure or a one-off for the October 30 post?
5. May the ECI refresh use the BLS API (done here, checked against the flat files)?
6. Union and nonunion labelling: confirmed here from `ci.subcell`.
7. Should the SIC history (1976 to 2005) stay in the long-history chart given it is a different classification and overlaps NAICS between 2001 and 2005?
