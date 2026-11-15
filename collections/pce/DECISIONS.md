# PCE decisions and open questions

The economics inventory is `INVENTORY.md` (Head of Macro, 2026-11-11). This file records what the port did with it.

## Decided by the conductor on 2026-11-11, awaiting Mike's confirmation

1. **The source's empirical definitions are replicated exactly, including the ones the inventory flags as questionable.** No corrections.
   - Both contribution annualization rules are kept. `pce-three-categories` weights then compounds, `(1 + w*r)^12 - 1`; the contribution
     table compounds then weights, `w * ((1 + r)^12 - 1)`. For September 2026 core non-housing services that is 2.29 pp against 2.32 pp.
     The two will not tie out.
   - The non-housing services index is the source's hand-built one (contribution difference over share difference, lagged shares in the
     numerator and same-month shares in the denominator, chained from February 1959). BEA's published index (`IA001260`, Table 2.8.4
     line 28) is in every saved run's raw file and is not used.
   - Weights are nominal PCE shares from Table 2.4.5U lagged one month, an approximation to BEA's Fisher contributions.
   - Table columns beyond one month apply one lagged share to a compounded multi-month rate, so components need not sum to the total.
   - The trend on the spending charts is fitted December 2021 through December 2024 inclusive (37 points); the outlier filters
     (`> -0.04`, `> -0.02`, `> -0.03`) are applied as written.
2. **Series are selected by `SeriesCode` and `LineNo`, never by label.** Twelve labels sit on two lines of Table 2.4.4U and the source's
   `group_by(SeriesLabel)` runs `lag()` across them. Selecting the line the source effectively uses reproduces its numbers: the test
   suite compares all eleven price series with `tidyusmacro::getPCEInflation` (1-month change, weight and contribution) and they agree.
   The label is still checked, so a renamed line stops the build.
3. **Positional lags are kept, with a guard.** The build stops if any series it uses skips a month, so a positional lag is always a
   calendar lag. No series skips a month in the first run (history from January 1959; real spending from January 2007).
4. **Real spending is labelled billions.** The charts plot the same numbers as the source (Table 2.8.6 is in $ millions; the source
   divides by 1,000). Those numbers are billions of chained dollars; the source's subtitle said "Trillions". The label is fixed, the
   numbers are not changed. Say if you would rather show trillions (divide by 1,000,000).
5. **Held figures.** `pce-contribution-table` and `pce-contribution-table-12m` are held because the page has no table renderer. Their
   numbers are computed in every build (`contribution_table.csv`) and tested against the fixtures and the original functions.
   `pce-market-services-momentum` and `pce-cyclical` are held for the reasons in the inventory. Nothing needing a scatter or path chart
   type, or FRED, is built.

## Choices made in the port, awaiting Mike's confirmation

6. **Chained-dollar base year is read from the data, not from the table title.** The inventory suggested reading it from the Table 2.8.6
   title, but the title in `TablesRegister.txt` is "…Monthly, Chained Dollars" with no year. The build takes the one full calendar year in
   which real PCE equals nominal PCE on average (2017 in the first run) and stops if there is not exactly one. The year appears in the
   caption; the subtitle says "Billions of chained dollars" because the chart-text check does not allow a year in a subtitle.
7. **A build uses data through its reference month only.** If a run is pulled after a later release, months after the reference month
   are ignored and the manifest records the file's own latest period. Revised history in that later file is used as is.
8. **Display differences from the source PNGs, none of which change a number:**
   - `pce-core-monthly`: the source prints value labels on the bars from January 2025; the shared column renderer has no value labels
     (values are in the tooltip).
   - `pce-three-categories`: one shared y axis across the three panels, as in the source. Data are limited to the source's display window
     (2023 on) so the shared axis is not stretched by 2021-22.
   - `pce-real-spending-categories`: the source's dotted January 2025 line is not drawn, because facet panels in the shared renderer do
     not carry vertical markers. It is drawn on `pce-real-spending`, labelled "Jan 2025".
   - The trend line is coral and the level navy (the source draws both navy), so the legend can tell them apart.
   - Each chart's longest window is the source's display start; shorter windows are offered as on the CPI page.
9. **Neutral titles** replace "PCE Inflation Fell Last Month", "Core PCE Inflation Now at 2 Percent?!", "Core Non-Housing Services Remains
   Elevated", "PCE Non-Housing Core Services Jumped Up This Month" and "Consumers Are Spending Less Money in 2026". Captions credit BEA
   and Mike Konczal; the "Roosevelt Institute" credit and the "Tables 2.4.4 and 2.4.5" wording are gone (the tables are 2.4.4U and
   2.4.5U; that detail lives in `INVENTORY.md` and each chart's `metadata.json`).
   `pce-three-categories` keeps the source's disclosure that contributions are approximated with nominal spending shares. Two caveats
   in the source caption are dropped from the chart and recorded here: "Housing is rental and imputed rental", and the note about the
   omitted April 2020 bar (it is outside this chart's 2023 window). Its title and subtitle say what the bars are: contributions to
   TOTAL PCE inflation from the three core categories, named as the panels name them (core goods, housing, core services excluding housing). For September 2026 they sum to 3.42 pp, core's contribution to total PCE
   inflation, against core PCE inflation of 3.86%. `pce-core-momentum` says the April 2020 bar is omitted as an outlier: the value is
   -3.82%, removed by the source's -2% filter, not off the scale.
10. **A filtered month is not a missing month.** If an outlier filter removes the reference month's own bar, the chart still builds (the
    bar is absent and the caption says so). A chart is PENDING only when the underlying value does not exist.

## Parity record (first run, `run-20261111T052234Z-b2e7`, reference 2026-09)

- The run's `nipadataM.txt` has md5 `cb02b5ff2d24d6fdbe6bd3b0aae7ddf1`, the same bytes as the source repo's October 29, 2026 vintage.
- Every fixture in `INVENTORY.md` is reproduced to the precision quoted there (shares, core 1-, 3- and 6-month rates, three categories,
  the non-housing services index, real spending level and trend, all 35 table cells within 5e-7).
- The verbatim source code under `support/legacy_snapshot/` (working-tree copies, hashes in `SHA256SUMS`) gives the same numbers as this
  collection: the non-housing services index (every month from 1959), the three categories (every month from 2023), the contribution
  table for both windows, and the real-spending level and trend, to 1e-10 or better.
- `pce-real-spending-categories`: the test suite does not evaluate the source's grouped `logLinearProjection` call (each panel uses
  the fit function that is tested for the total). The Head of Macro checked that call against the source independently on
  2026-11-11: the four trends match to 5e-12. The Head of Macro also recomputed all six charts from the raw BEA file; every number matches.
- Not checked: the rendered PNGs themselves.

## Open questions for Mike (from the inventory)

1. Contribution table: keep held, add a table type, or show it as a grouped column chart meanwhile?
2. Real spending in billions or trillions?
3. Keep both contribution annualization rules or standardize?
4. Non-housing services: hand-built index or BEA's `IA001260`? Should the table eventually use BEA's own price contributions (Table 2.8.8)?
5. `pce-cyclical`: fix the three unmatched names and promote, or leave held?
6. `pce-market-services-momentum`: in or out?
7. Keep the December 2021 to December 2024 trend window and the January 2025 marker?
