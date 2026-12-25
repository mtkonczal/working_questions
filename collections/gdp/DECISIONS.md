# GDP decisions and open questions

The economics inventory is `INVENTORY.md` (Head of Macro, 2026-11-11). This file records what the port did with it.

## Decided by the conductor on 2026-11-11, awaiting Mike's confirmation

1. **Four charts are built; two are held with the inventory's reasons.** `gdp-growth-by-component` stays held: four of its ten bars carry the
   wrong label in the source (lines 17, 18, 19 and 22 of Table 1.1.3 are labelled Imports, Total Government, Federal and State & Local; they
   are exports of goods, exports of services, imports and total government). **The label map is not fixed or ported.** `gdp-durable-goods-price-quantity`
   needs a scatter or path chart type. The source's empirical definitions are otherwise replicated exactly: BEA's published one-decimal growth
   rates are compounded for the averages, four-quarter growth is computed from levels, contributions are BEA's additive ones.
2. **Refresh downloads the quarterly BEA file.** `nipadataQ.txt`, `SeriesRegister.txt` and `TablesRegister.txt` go into the run's `raw/`.
   The snapshot code is copied from `collections/pce/R/snapshot.R` into `gdp/R` (not sourced across collections), changed for the quarterly
   file and for dating a quarter by its last month.
3. **The edition key is `2026-09` for 2026 Q3, and the estimate is recorded, not inferred.** The flat file carries no estimate label, so refresh
   takes a required `--estimate advance|second|third`, stores it in the run manifest, and the build puts it in each chart's caption (this run: the
   advance estimate). The second and third estimates republish the same `2026-09` edition (README runbook).
4. **Positional lags stay, guarded.** `lag(value, 4)` is kept; the build stops if any series it uses is not contiguous at three-month
   spacing, so a positional lag is always a calendar lag. All eleven series are contiguous in the first run.
5. **Calendar-year baselines stay hard-coded as in the source.** The overview's reference lines are the compound annual growth of 2023-24 and
   of 2025 (`config.yml: baselines`). They do not move with the calendar: a 2027 edition would still show them.

## Choices made in the port, awaiting Mike's confirmation

6. **Quarter wording instead of a renderer change.** The shared renderer has no quarter option (its axis format is `%b\n%Y` and its tooltip
   `%B %Y`; the spec has no field for either), so it was not touched. The axis still reads "Sep 2026" for 2026 Q3. Each caption says
   "Quarterly through 2026 Q3; latest is the advance estimate", generated from the data; window buttons read "4 Quarters", "8 Quarters" and
   "Max (2023 Q1)". The page footer and the build's `reference_month` still say 2026-09. Open question 5 of the inventory (add a quarter format to the renderer) is unchanged.
7. **Series are checked by table, code, line, label and metric.** `A191RL` (percent change) and `A191RX` (chained dollars) carry the same label
   "Gross domestic product", so the metric is checked too. The source filtered `T10401` and `T10403` by line number alone for the final-sales series; here the code is pinned.
8. **A build uses data through its reference quarter only**, so a run pulled after a later release still builds the quarter it was asked for.
9. **A baseline year must be complete.** If a run lacks a full calendar year of a hard-coded baseline (for example a reference quarter before
   2025 Q4), that chart is PENDING rather than compounding a partial year.
10. **Display differences from the source PNGs, none of which change a number:**
    - One overview chart carries both reference lines (the superset of the source's three variants: one average, none, two).
    - Not drawn, because the renderer has no such option: the highlight colour of the latest bar, the value printed inside each bar, the highlighted
      fourth-quarter points on the four-quarter chart, and the bar labels on the contribution charts (tooltips carry every value).
    - The panels share one y axis, as in the source (`facet_wrap` default); the contribution charts use two columns of panels.
    - Every bar chart is navy or one colour per panel; the source used viridis and a blue/orange/green set.
    - **Fixed y-axis domains, a display choice.** The spec sets one y-axis domain, computed from the plotted data (and the reference lines) when the chart is built and always including
      zero, shared by the two panels of `gdp-growth-overview` and of `gdp-yoy-growth`. The source let ggplot choose: the same shared axis for the column panels, but for the four-quarter lines
      an axis that did not have to reach zero. The domain does not change with the date window the reader selects.
11. **Neutral titles** replace "GDP Slowed in 2025", "Real Growth Values Slowed in 2025", "Slower GDP Number Driven by Consumption" and
    "Investments Broken Down". The source file `00_summary.R` was last saved on 2026-02-27, so unless overridden in the console the October 29 PNGs
    carried the 2025 titles. In the 2026 Q3 data consumption contributes 2.52 pp, the same as 2026 Q2's 2.51.
12. **`gdp-contributions` carries a second caption line** (`caption_lines: 2` in its YAML; every other caption stays on one line of 120 characters) so it can say "Components may not
    sum to total growth because of rounding." (3.37 pp against 3.4% in 2026 Q3). The chart-text standard allows a second line only when a caveat changes how the chart is read; the
    conductor asked for it, so it awaits Mike. `gdp-investment-components` has the same property (its three panels sum to line 7 within rounding) and does not carry the note.
13. **Dateline.** The shared page footer shows "reference 2026-09". The inventory suggested the dateline use the release date (October 29), as for JOLTS; that is not changed here.

## Parity record (first run, `run-20261111T143700Z-a0bc`, reference 2026-09, advance estimate)

- The run's `nipadataQ.txt` has md5 `ff9fc1be6bc7b4151c6d65a6c016ce96`, the same bytes as the vintage the inventory fixtures were computed from.
- Every fixture in `INVENTORY.md` is reproduced: the fifteen quarterly growth rates for both series, the four reference lines (3.03342, 3.31014, 2.03230,
  2.44857 percent), four-quarter growth for both series (the 2025 Q1 to 2026 Q3 values, the fourth-quarter values, and 2.0657392375537764 for
  2026 Q3, which is `8_gdp_release.r`'s figure), the seven quarters of contributions and their sums, and the five quarters of investment components.
- The assignments of the verbatim source scripts `01_real_gdp.R`, `02_contribute_rgdp.R` and `03_contribute_investment.R`
  (`support/legacy_snapshot/`), evaluated on `getNIPAFiles()` output from the saved run, give the same numbers as this collection (plotted
  data exactly, four-quarter growth to 1e-10, reference lines to the spec's four decimals).
- Not checked: the held charts, the rendered PNGs, and the numbers in `8_gdp_release.r` other than the one above.

## Open questions for Mike (from the inventory)

1. `g2_annualized_growth`: confirm the four mislabelled bars, and whether to relabel by line or drop them. Is "four-quarter growth" the intended measure?
2. Do you use all three overview variants, or is one chart with both averages enough (built here)?
3. Should the 2023-24 and 2025 reference lines stay as written?
4. Edition key: one edition per quarter that updates in place (built here), or a separate edition per estimate?
5. Add a quarter label option to the renderer, or keep month labels with quarter wording in the captions (built here)?
6. Is `8_gdp_release.r` a one-time fact sheet or a standing release-day tool?

## Revision charts (2026-11-25, second estimate of 2026 Q3)
- Three category-bar charts (`gdp-revisions-contributions`, `gdp-revisions-price-nominal`, `gdp-revisions-measures`, library section 05) compare the current run with an earlier estimate of the same quarter. Since 2026-12-22 `params.prior_run: previous_estimate` picks the saved run of the estimate just before this one (second less advance, third less second), and labels name the two estimates; a run id pins it instead. The builder refuses a prior run that is not an earlier estimate of the same quarter, so an advance-only build shows these as PENDING.
- Both vintages are read from the runs' raw BEA files (the saved `gdp_tables.csv.gz` holds only four tables). Nothing is downloaded.
- Nominal growth in `gdp-revisions-price-nominal` is computed from current-dollar levels; real growth and prices are BEA's one-decimal rates, so the three agree only approximately (largest gap, structures, about 0.35 pp).
- The advance-estimate edition was backed up before the refresh: `collections/gdp/work/backups/advance-estimate-20261125/` (frozen edition, published pages, advance run, build; verified identical to the originals).
- The story prose in `content/releases/gdp/story.md` ("Where The Revisions Were") is a draft for Mike's review. The attributions of the revisions to new spending data and a deflator change are read off the BEA tables; BEA's release text has not been checked for its stated sources.

- 2026-12-23: the GDP writeup is a standing text (`evolving: true` in `editor/pages.yml`). Releases publish charts only, archive the text that comes off the page, and keep it whole in the working story. The release session then updates its numbers and analysis and runs `publish-text`. Mike asked for this after the third estimate took the second-estimate writeup off the page. Since the same day every release works this way, so the `evolving` flag is gone; see the `release` skill.
