# PCE figure inventory (economics inventory for the port)

Written 2026-11-11 by hand from the source repo, sibling `BEA-PCE-Inflation-Analysis` (working tree, not HEAD: `1_three_dashboard_graphics.R`, `2_pce_spending.R`, `4_inflation_chart.R` and `7_market_based_services.R` have uncommitted edits, and those are what Mike ran on October 29). Nothing here has been built yet. Every number quoted as a "fixture" was computed offline by me from the saved vintage `BEA-PCE-Inflation-Analysis/data/gdp_pce_20261029T214305Z/` (reference month 2026-09) using the source's own statements; no network pull was made.

Line references are `file:line` in the source repo.

## 1. Data source for refresh

**What the monthly run pulls** (`0_run_monthly_graphics.R:11-16`):

```r
nipa <- getNIPAFiles(type = "M")
pce <- getPCEInflation(frequency = "M", NIPA_data = nipa) %>%
  mutate(LineDescription = SeriesLabel, DataValue = Value)
```

- Package: `tidyusmacro` 0.3.0 (`getNIPAFiles`, `getPCEInflation`, `logLinearProjection`). `library(bea.R)` and `library(quantmod)` are loaded at the top of the run script but nothing in the monthly path calls them.
- `getNIPAFiles(type = "M")` reads three public flat files from `https://apps.bea.gov/national/Release/TXT/`: `SeriesRegister.txt`, `TablesRegister.txt`, `nipadataM.txt` (about 37 MB). It joins data to the series register, splits the `TableId:LineNo` field on `|` and unnests, so **one series appears once per table line it sits on**. Columns: `SeriesCode, Period, Value, date, SeriesLabel, MetricName, CalculationType, DefaultScale, TableId, LineNo, TableTitle`. `date` is the first of the month.
- **Credentials: none.** No BEA API key is used (flat files, not the API). `BEA_KEY` is not needed.
- **Third sources: none** for the monthly figures. No FRED, CPI or ECI. (Some non-recurring scripts use FRED; see section 4.)
- NIPA tables actually used:

| TableId | Title | Used for |
|---|---|---|
| `U20404` | Table 2.4.4U, Price Indexes for PCE by Type of Product (underlying detail, monthly) | every price index (`Value`), index 2017=100 |
| `U20405` | Table 2.4.5U, PCE by Type of Product (nominal, $ millions, SAAR) | weights: nominal share of total PCE (`DPCERC`) |
| `U20403` | Table 2.4.3U, Real PCE by Type of Product | `quantity` column only; not used by any recurring figure |
| `T20806` | Table 2.8.6, Real PCE by Major Type of Product, Monthly, Chained (2017) Dollars ($ millions, SAAR) | the two real-spending figures |

- **Latest reference month expected as of 2026-11-11: September 2026.** Verified, not assumed: the saved vintage retrieved 2026-10-29T21:43Z has `max(Period) == "2026M09"` (released with advance Q3 GDP on October 29, 2026). October 2026 has not been published yet; I do not know its release date, so check the BEA schedule before the first live refresh. BEA overwrites these files in place, so the refresh must save its own copy with hashes (the source's `8_gdp_release.r:23-31` already does this and is a good model: it refuses a run whose `max(Period)` is not the expected month).
- **A usable first run already exists on disk.** `data/gdp_pce_20261029T214305Z/` holds `SeriesRegister.txt`, `TablesRegister.txt`, `nipadataM.txt`, `nipadataQ.txt` and a `manifest.csv` with URLs, retrieval time and md5s (`nipadataM.txt` md5 `cb02b5ff2d24d6fdbe6bd3b0aae7ddf1`). `getNIPAFiles(location = <dir>, type = "M")` reads it offline. The quarterly file is not needed for PCE.

**`getPCEInflation` is the core transformation and every price figure depends on it.** Reimplement it exactly (tidyusmacro 0.3.0):

```r
total_gdp  <- U20405 rows with SeriesCode == "DPCERC"            -> (date, TotalGDP = Value)
pce_weight <- U20405, PCEweight = Value / TotalGDP, keep (date, SeriesLabel, PCEweight),
              distinct(date, SeriesLabel, .keep_all = TRUE)
PCE_Q      <- U20403 (SeriesLabel, date, quantity = Value), distinct(date, SeriesLabel)
pce_df     <- U20404 left_join pce_weight by (date, SeriesLabel) left_join PCE_Q by (date, SeriesLabel)
              group_by(SeriesLabel):
                DataValue_P1  = (Value - lag(Value, 1)) / lag(Value, 1)
                DataValue_P3  = Value / lag(Value, 3) - 1
                DataValue_P6  = Value / lag(Value, 6) - 1
                WDataValue_P1 = DataValue_P1 * lag(PCEweight, 1)
                WDataValue_P1a = (1 + WDataValue_P1)^12 - 1
```

So: `PCEweight` is the item's nominal share of total PCE in the same month, and the 1-month contribution `WDataValue_P1` is the 1-month price change times the **prior month's** nominal share. Weights are joined **by label, not by series code**.

Things the programmer must know about this function (all confirmed in the saved vintage):

- **Duplicate labels.** 12 labels appear on two lines of `U20404` (for example "Gasoline and other energy goods" on lines 113 and 382, "Child care" on 316 and 397). Because the function groups by `SeriesLabel` and does not order or de-duplicate, the two rows for one month sit next to each other and `lag()` runs across them. Result: the first row (lower line number) gets the correct 1-month change, the second row gets exactly 0, and `DataValue_P3`/`DataValue_P6` are wrong for both. None of the recurring figures use P3/P6 from this function, and the one place a duplicated label is used (`1_three_dashboard_graphics.R:132`) filters `LineNo != 382`. **Recommended implementation: select by `SeriesCode` + `LineNo` from the table below and compute lags on a clean one-row-per-month series; it reproduces the source numbers.** Parity-test against the fixtures.
- One label, "Household consumption expenditures" (`DHCERG`, line 151), has no weight match and `PCEweight` is NA. Not used.
- History starts 1959-01. No missing values in 2025-08 through 2026-01 (398 rows per month, 0 NA).

Series used by the recurring figures (price index code in `U20404`; the nominal counterpart in `U20405` has the same label):

| Label (as filtered in the source) | Price code | Line | Nominal share, 2026-09 |
|---|---|---|---|
| Personal consumption expenditures | `DPCERG` | 1 | 1.0000 |
| Goods | `DGDSRG` | 2 | 0.3108 |
| Food and beverages purchased for off-premises consumption | `DFXARG` | 73 | 0.0700 |
| Gasoline and other energy goods | `DGOERG` | 113 (also 382) | 0.0244 |
| Services | `DSERRG` | 150 | 0.6892 |
| Housing | `DHSGRG` | 153 | 0.1561 |
| Electricity and gas | `DELGRG` | 169 | 0.0168 |
| PCE food and energy | `DPFERG` | 370 | 0.1112 |
| PCE excluding food and energy | `DPCCRG` | 374 | 0.8888 |
| PCE goods excluding food and energy | `IA000062` | 375 | 0.2164 |
| PCE services excluding energy | `IA000063` | 376 | 0.6724 |
| Market-based PCE services | `DSEMRG` | 384 | 0.5578 |

Real spending, `T20806` (chained 2017 dollars, $ millions, SAAR; starts 2007-01): Personal consumption expenditures `DPCERX` line 1; Durable goods `DDURRX` line 3; Nondurable goods `DNDGRX` line 8; PCE services excluding energy and housing `LB001260` line 28; Housing `DHSGRX` line 29.

## 2. Recurring monthly figures

All inputs are seasonally adjusted (BEA publishes monthly PCE only SA; nominal and real levels are at annual rates). Basket is U.S. personal consumption expenditures (households plus NPISHs). "Weight" always means nominal PCE share from Table 2.4.5U, lagged one month.

How I know these are the ones Mike uses: `0_run_monthly_graphics.R` sources scripts 1, 2, 3, 4, 5, 6 in that order; the nine PNGs they save all carry the October 29, 2026 release-day timestamp (09:05 to 09:14); and the README says "Inflation chart is the most useful output." Nothing else in `graphics/` is newer than December 2025.

| Figure | Source script | Source output | Series (table:line, code) | Basket | Denominator | Adj. | Horizon | Units | Weight | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| `pce-contribution-table` | `4_inflation_chart.R` (`build_pce_table(pce)`) | `graphics/inflation_chart.png` | U20404/U20405: 1 `DPCERG`, 370 `DPFERG`, 375 `IA000062`, 376 `IA000063`, 153 `DHSGRG` | Total PCE = Food and energy + Core goods + Core non-housing services + Housing | Total PCE (nominal share) | SA | 1, 3, 6 months and since prior December, each annualized by compounding; Dec 2023 to Dec 2024; Dec 2017 to Dec 2019 annualized | contribution to total PCE inflation, annualized percentage points (source prints "%", 2 decimals) | lagged nominal share | **MIGRATED** 2026-11-25 (renderer's `table` type; no longer held) |
| `pce-contribution-table-12m` | `4_inflation_chart.R` (`window = "12m"`) | `graphics/inflation_chart_12m.png` | same | same | same | SA | same, with "Past 12 Months" replacing the since-December column | same | same | **MIGRATED** 2026-11-25 |
| `pce-three-categories` | `1_three_dashboard_graphics.R:117-192` | `graphics/three_categories.png` | U20404/U20405 lines 2, 73, 113, 150, 169, 153 | Core goods; Housing; Core services excluding housing (sum = core PCE) | Total PCE (nominal share) | SA | 1 month, contribution annualized by compounding | annualized percentage points | lagged nominal share | **MIGRATED** |
| `pce-core-monthly` | `1_three_dashboard_graphics.R:10-51` | `graphics/g1_core.png` | U20404:374 `DPCCRG` | PCE excluding food and energy | n/a (index growth) | SA | 1 month, annualized by compounding | percent, annualized | none | **MIGRATED** |
| `pce-core-momentum` | `1_three_dashboard_graphics.R:54-114` | `graphics/three_six_core_inflation.png` | U20404:374 `DPCCRG` | PCE excluding food and energy | n/a (index growth) | SA | 3 and 6 months annualized (lines), 1 month annualized (bars) | percent, annualized | none | **MIGRATED** |
| `pce-nhs-momentum` | `3_nhs_supercore.R` | `graphics/pce_nhs_inflation.png` | U20404/U20405 lines 376 `IA000063` and 153 `DHSGRG` | Services excluding energy and housing, index built by hand | n/a (constructed index) | SA | 3 and 6 months annualized (lines), 1 month annualized (bars) | percent, annualized | lagged nominal share in the numerator, same-month share in the denominator (see flag) | **MIGRATED** |
| `pce-real-spending` | `2_pce_spending.R:7-44` | `graphics/pce_overall_spending.png` | T20806:1 `DPCERX` | Total real PCE | n/a (level) | SA, annual rate | level, monthly; log-linear trend fitted Dec 2021 to Dec 2024 | chained (2017) dollars; source divides millions by 1000 (see flag) | none | **MIGRATED** |
| `pce-real-spending-categories` | `2_pce_spending.R:47-97` | `graphics/pce_broken_down.png` | T20806: 3 `DDURRX`, 8 `DNDGRX`, 28 `LB001260`, 29 `DHSGRX` | Durable goods; Nondurable goods; Housing; Services excluding energy and housing | n/a (level) | SA, annual rate | level, monthly; per-series log-linear trend Dec 2021 to Dec 2024 | same | none | **MIGRATED** |
| `pce-cyclical` | `6_shapiro_cyclical.R` | `graphics/cyclical_inflation.png` | 27 matched labels in U20404 (list in section 3) | "Cyclical" categories after Mahedy and Shapiro, attempted replication | Total PCE (nominal share) | SA | 1 month, summed contribution annualized by compounding | annualized percentage points | lagged nominal share | **HELD** (unfinished replication: 3 of 30 category names match nothing; untitled draft styling) |
| `pce-market-services-momentum` | `7_market_based_services.R` | `graphics/mbs_inflation.png` | U20404:384 `DSEMRG` | Market-based PCE services | n/a (index growth) | SA | 3 and 6 months annualized, 1 month bars | percent, annualized | none | **HELD** (not sourced by the run script; last output September 26, 2025) |

`5_supply_demand_charts.R` is sourced by the run script but saves nothing; see section 4.

## 3. Transformations, as the source computes them

General rule in this repo: **1-month rates are annualized by compounding** (`(1 + r)^12 - 1`), never times 12. Multi-month rates use the index ratio raised to `12/k`. All lags are positional row lags on a monthly series, so they are calendar-correct only if there are no missing months (true in this vintage; the build should assert consecutive months).

### pce-core-monthly (`g1_core.png`)

```r
# 1_three_dashboard_graphics.R:12-22
pce %>%
  filter(date >= "2022-01-01", LineDescription == "PCE excluding food and energy") %>%
  mutate(DataValue_P1a = (1 + DataValue_P1)^12 - 1) %>%
  filter(DataValue_P1a > -0.04) %>%
  ...
  mutate(num_label = round(100 * DataValue_P1a, 1)) %>%
  mutate(num_label = ifelse(abs(num_label) < 0.16, NA, num_label)) %>%
  mutate(num_label = ifelse(date >= "2025-01-01", num_label, NA))
```

Column chart from 2022-01. Value labels only from 2025-01 on, and only where the rounded label is at least 0.16 in absolute value. The `> -0.04` filter drops no month in the current window (checked: 0 of 57).
Fixture (1-month annualized): 2026-07 1.66528%, 2026-08 3.18982%, 2026-09 3.86484%.

### pce-core-momentum (`three_six_core_inflation.png`)

```r
# 1_three_dashboard_graphics.R:55-60
mutate(ThreeMonth = (DataValue / lag(DataValue, 3))^4 - 1) %>%
mutate(SixMonth   = (DataValue / lag(DataValue, 6))^2 - 1)
# :74-81
mutate(time_length = "3-Month Change", p1A = (DataValue / lag(DataValue, 1))^12 - 1) %>%
filter(p1A > -0.02)
```

Lags are computed on the full history, then the display is `date >= "2019-01-01"` (`:84`). Two lines (3-month, 6-month) with the latest value labelled, plus semi-transparent 1-month columns. The `p1A > -0.02` filter removes exactly one bar since 2019: April 2020 (the caption says so). In renderer terms this is a line chart with a `mark: "bar"` series.
Fixture 2026-09: 3-month 2.90252%, 6-month 2.92270%, 1-month 3.86484%.

### pce-three-categories (`three_categories.png`)

```r
# 1_three_dashboard_graphics.R:128-143
pce %>%
  filter(LineDescription %in% core_goods_fields, date >= as.Date("2018-01-01"), LineNo != 382) %>%
  select(date, LineDescription, WDataValue_P1) %>%
  pivot_wider(names_from = LineDescription, values_from = WDataValue_P1) %>%
  janitor::clean_names() %>%
  mutate(
    core_goods = goods - food_and_beverages_purchased_for_off_premises_consumption - gasoline_and_other_energy_goods,
    core_services = services - electricity_and_gas - housing,
    core_inflation = core_goods + core_services)
# :161-164
filter(year(date) >= 2023) %>%
mutate(WDataValue_P1a = (WDataValue_P1 + 1)^12 - 1) %>%
filter(WDataValue_P1a > -0.02)
```

`core_goods_fields` = Goods, Gasoline and other energy goods, Food and beverages purchased for off-premises consumption, Services, Electricity and gas, Housing. The subtraction is done on **1-month contributions** (price change times lagged share), and the difference is then compounded to an annual rate. Three column panels in the order Core Goods, Housing, Core Services excluding Housing, shared y axis (`facet_wrap` default), display from 2023-01. Note "core services excluding housing" here is Services minus Electricity and gas minus Housing.
Fixture 2026-09: core goods 0.522804, housing 0.601773, core services ex housing 2.29181 (annualized pp).

### pce-nhs-momentum (`pce_nhs_inflation.png`)

BEA's "PCE services excluding energy and housing" price index is not in Table 2.4.4U, so the source builds one:

```r
# 3_nhs_supercore.R:9-18
nhs_index <- pce %>%
  select(date, LineDescription, WDataValue_P1, PCEweight) %>%
  group_by(date) %>%
  summarize(nhsWP1 = WDataValue_P1[LineDescription == "PCE services excluding energy"] - WDataValue_P1[LineDescription == "Housing"],
            nhs_weight = PCEweight[LineDescription == "PCE services excluding energy"] - PCEweight[LineDescription == "Housing"]) %>%
  ungroup() %>%
  mutate(index = nhsWP1/nhs_weight+1) %>% filter(!is.na(index)) %>%
  mutate(index = cumprod(index))
# :27-30 and :35-39
mutate(month1 = (index/lag(index,1))^12-1) ... filter(month1 > -0.03)
mutate(month3 = (index/lag(index,3))^4-1, month6 = (index/lag(index,6))^2-1) ... filter(date >= "2022-01-01")
```

The implied 1-month change is (contribution of services ex energy minus contribution of housing) divided by (share of services ex energy minus share of housing), chained from 1959-02. Display from 2022-01: 3-month and 6-month lines, 1-month columns. `avg_2024` (`:32-33`) is computed and never plotted.
Fixture 2026-09: `nhsWP1` 0.00189130, `nhs_weight` 0.516333, 1-month 4.48518%, 3-month 3.36688%, 6-month 3.42474%.

### pce-real-spending (`pce_overall_spending.png`)

```r
# 2_pce_spending.R:7-14
nipa %>%
  filter(TableId == "T20806") %>%
  filter(SeriesLabel == "Personal consumption expenditures") %>%
  mutate(Value = Value / 1000) %>%
  mutate(projection = logLinearProjection(date, Value, "2021-12-01", "2024-12-01")) %>%
  filter(date >= "2023-06-01")
```

`logLinearProjection` (tidyusmacro 0.3.0): OLS of `log(value)` on `as.numeric(date)` (days since 1970) using observations with `start_date <= date <= end_date`, inclusive, so 37 monthly points; the projection is `exp(fitted)` for every date `>= start_date` and NA before. Solid line for the level, dotted line for the projection, dotted vertical line at 2025-01-01 (`:36`). Display from 2023-06.
Fixture 2026-09: level 16977.6, projection 16937.5 (source units, see flag); 2026-08: 16975.0 and 16901.0.

### pce-real-spending-categories (`pce_broken_down.png`)

Same as above for `pce_categories` = "PCE services excluding energy and housing", "Housing", "Durable goods", "Nondurable goods" (`2_pce_spending.R:47-52`), with `group = SeriesLabel` so each series gets its own fit (`:61-67`). Four line panels with free scales, display from 2022-06, same dotted trend and 2025-01-01 vertical line.

### pce-contribution-table (held, but compute and test it)

For each of the five categories in `CHECK_ITEMS`, on the series sorted by date:

```r
# 4_inflation_chart.R:38-45
period_contrib <- function(x, k_months, annualize = FALSE) {
  raw_rate <- (x$DataValue / dplyr::lag(x$DataValue, k_months)) - 1
  rate <- if (annualize) (1 + raw_rate)^(12 / k_months) - 1 else raw_rate
  w_tm1 <- lagged_weight(x$PCEweight, 1)     # lag 1, falling back to the same month if NA
  rate * w_tm1
}
```

- Columns `Past 1 Month`, `Past 3 Months`, `Past 6 Months`, `Past 12 Months`: `period_contrib` with k = 1, 3, 6, 12, annualized, at the latest month. The weight is always the share **one month before the latest month**, whatever the window length.
- Since-December column (`:119-130`): index at latest month over index at December of the prior year, annualized by `12 / months elapsed`, times the share one month before the latest month. Labelled `"<year> (So far)"`, or just the year when the latest month is December (`:215-219`).
- `2024` (`:133-138`): Dec 2024 over Dec 2023, not annualized (12-month span), times the November 2024 share.
- `2018-2019` (`:141-146`): Dec 2019 over Dec 2017, annualized over 24 months, times the November 2019 share.
- Row "Core Non-Housing Services" (`:160-199`) is the "PCE services excluding energy" row minus the "Housing" row, column by column, and the services-ex-energy row is then dropped. Row order: Total PCE Inflation, Food and Energy, Core Goods, Core Non-Housing Services, Housing.
- The default table (`window = "ytd"`) drops the 12-month column; the `12m` variant drops the since-December column (`:225-233`).

Fixture, reference month 2026-09 (fractions; multiply by 100 for display):

| Row | 1 month | 3 months | 6 months | 2026 so far | 12 months | 2024 | 2018-2019 |
|---|---|---|---|---|---|---|---|
| Total PCE Inflation | 0.060517 | 0.035582 | 0.033355 | 0.039657 | 0.036489 | 0.026478 | 0.017141 |
| Food and Energy | 0.027821 | 0.009851 | 0.007355 | 0.010552 | 0.008795 | 0.000733 | 0.001323 |
| Core Goods | 0.005216 | 0.003625 | 0.002554 | 0.004913 | 0.004327 | -0.000667 | -0.000768 |
| Core Non-Housing Services | 0.023157 | 0.017376 | 0.017697 | 0.019046 | 0.018550 | 0.019284 | 0.011645 |
| Housing | 0.006108 | 0.004850 | 0.005803 | 0.005323 | 0.004924 | 0.007404 | 0.005091 |

Cross-check: the total row's 12-month value, 3.6489%, equals the headline year-over-year rate that `8_gdp_release.r` computed independently from Table 2.3.4 line 1.

### Flagged notes (recorded, not changed; these are Mike's calls)

1. **Two different annualizations of a contribution in the same repo.** The three-categories chart compounds the weighted 1-month change, `(1 + w*r)^12 - 1`; the table weights the compounded change, `w * ((1 + r)^12 - 1)`. For September 2026 core non-housing services that is 2.29 pp against 2.32 pp. Each chart should keep its own rule; the two will not tie out and a reader comparing them will see it.
2. **Table columns are not additive beyond one month.** Component rows are weighted with a single lagged share applied to a compounded multi-month rate, so they need not sum to the total row (the source's footnote says "Totals may differ slightly due to rounding", which understates it).
3. **Weights are nominal expenditure shares, lagged one month**, an approximation to BEA's Fisher contributions (the captions say so).
4. **NHS index mixes weight timing.** The numerator uses lagged shares (through `WDataValue_P1`), the denominator uses same-month shares (`PCEweight`). The result is close to, but not the same as, BEA's published "PCE services excluding energy and housing" price index. That published index is in the same monthly file the refresh already saves: series `IA001260`, Table 2.8.4 line 28 (`T20804:28`; also `T20304:28`), 135 in 2026-09. It is the series behind FRED `IA001260M`, used in the non-recurring `nhs_from_fred.R`. The same file also carries BEA's own monthly price contributions for the major aggregates (`CE001260` at `T20808:28`, metric "Price Contributions"), which the source does not use. Both are noted so Mike can choose; the port keeps the hand-built index.
5. **Real spending is mislabelled.** `Value / 1000` on $ millions gives **billions**; the subtitle says "Trillions of Chained (2017) dollars" and the axis would read $16,978. The displayed number is right as billions and wrong as trillions. Needs a decision on display units; the neutral title and y-axis text should not repeat the error.
6. **Trend label.** The trend is fitted on December 2021 through December 2024 inclusive; the subtitle calls it "2022-2024".
7. **Chained-dollar components** in the categories chart are not additive; the chart shows them in separate panels and does not add them, so no issue unless someone stacks them.
8. **Stale, interpretive or month-specific titles** to be replaced with neutral ones: "PCE Inflation Fell Last Month", "Core PCE Inflation Now at 2 Percent?!", "Core Non-Housing Services Remains Elevated", "PCE Non-Housing Core Services Jumped Up This Month", "Consumers Are Spending Less Money in 2026" (used on both spending charts). Captions credit "Roosevelt Institute" in places; that is out of date.
9. **Caption table names.** Captions cite "NIPA Tables 2.4.4 and 2.4.5"; the data are the underlying-detail tables 2.4.4U and 2.4.5U.
10. **`pce-cyclical`**: of the 30 names in `cyclical_categories`, three match no label in the current file: "Household care services", "Religious Organizations' Services to HHs", "Final consumption expenditures of nonprofit institutions serving households (NPISHs) (132)" (the script's own comment says "Missing two"). "Child care" matches two lines (316 and 397); the second contributes exactly 0 through the duplicate-label behaviour, so the sum is unaffected. Computation: `sum(WDataValue_P1)` over matched labels by month, then `(sum + 1)^12 - 1`, display from 2018 (`6_shapiro_cyclical.R:40-43`). Fixture 2026-09: 1.07529 pp. It is a partial replication of the SF Fed cyclical series and should not be presented as that series.
11. The September 2026 data show total PCE at a 6.05% annualized 1-month rate with gasoline and other energy goods up 9.24% in the month. That is what the vintage contains; I flag it only so a parity test is not "fixed" for looking large.

## 4. Not recurring: kept out of the monthly build

| Source script | What it is | Why it stays out |
|---|---|---|
| `5_supply_demand_charts.R` | Price against quantity paths for goods, durable goods, services ex energy | Sourced by the run script but exploratory: no `ggsave`, no titles; needs a scatter/path chart type |
| `8_gdp_release.r` | Fact sheet for the October 29, 2026 GDP release (GDP, contributions, saving rate, real DPI) | One release, hard-coded `2026Q3`/`2026M09`; quarterly GDP belongs to a GDP collection. Its vintage-saving pattern is worth copying |
| `99_ai_inflation.R`, `ai_inflation_components_20261029.csv` | Share of 12-month PCE inflation attributed to AI buildout categories | One-off; depends on explicit attribution assumptions |
| `99_backup_inflation_table.R` | Older version of the contribution table (`old_inflation_chart.png`) | Superseded by `4_inflation_chart.R` |
| `99_market_versus_imputed.R` | Market-based against imputed services (`imputed.png`, July 2025) | One-off |
| `99_monthly_phillips_curve_charts.R`, `rolling_pc.R` | Phillips curve models | FRED (`UNRATE`, `NROU`, `PCEPILFE`), `fredr` key; blog-post analysis from 2023 |
| `99_quantile_distribution.R` | Distribution of price changes | Local file `data/median_pce_components.csv`; exploratory |
| `nhs_from_fred.R` | Non-housing services from FRED `IA001260M` (`nhs_fred.png`, August 2025) | Third source; duplicates `pce-nhs-momentum` |
| `22_supply_demand_changes.R`, `supply_demand*.R` (five files) | Shapiro-style supply and demand decomposition | Local `data/pce_items_lowest.csv`, old BEA API loader, stale since April 2025 |
| `pce_nhs_standalone.R`, `pce_nhs_market_based_standalone.R`, `vars_test.R` | Standalone and VAR experiments | Hard-coded `/Users/mkonczal/...` paths, a BEA key file on disk, missing `load_flatfiles.R`/`1a_helper_functions.R` |
| `q4_autos.R` | Q4 autos chart | One-off; calls `govMacroTools`, the package's old name |
| `cpi_pce_mapping/`, `old scripts/`, `graphics/flatfiles.R` | CPI to PCE mapping exercise and retired code | Not monthly; needs CPI data |
| `TikTok script*.md`, `fomc_ffr_all_projections_with_backfill.csv` | Video scripts and an FOMC projections file | Not charts from this pipeline |

## 5. Library sections, order and tier

Proposed `library.sections` (keys quoted):

- `'01'`: What is driving inflation
- `'02'`: Core momentum
- `'03'`: Consumer spending
- `'04'`: Other measures

Tier follows CPI and jobs usage: `core` for what leads a briefing every month, `reserve` for built-and-available, `archive` for kept-for-reference.

| seq | Chart | Section | Tier | Status |
|---|---|---|---|---|
| 1 | `pce-contribution-table` | '01' | core | migrated |
| 2 | `pce-contribution-table-12m` | '01' | reserve | migrated |
| 3 | `pce-three-categories` | '01' | core | migrated |
| 4 | `pce-core-monthly` | '02' | core | migrated |
| 5 | `pce-core-momentum` | '02' | core | migrated |
| 6 | `pce-nhs-momentum` | '02' | core | migrated |
| 7 | `pce-market-services-momentum` | '02' | reserve | held |
| 8 | `pce-real-spending` | '03' | core | migrated |
| 9 | `pce-real-spending-categories` | '03' | reserve | migrated |
| 10 | `pce-cyclical` | '04' | archive | held |

Six charts build in the first cut. All six fit existing renderer types: `column` (core monthly), `line` with a `mark: "bar"` series (the two momentum charts), `facets` with `facet_type: "column"` (three categories), `line` with a dashed series and a `vlines` entry (real spending), `facets` of lines (spending categories).

## 6. Data gaps and revisions the build must handle

- **No missing months.** Unlike CPI, BEA published October and November 2025; the saved vintage has all 398 `U20404` rows with values in every month from 2025-08 through 2026-01. No `known_gaps` entry is needed. My understanding is that BEA had to estimate October 2025 prices where the BLS CPI was not collected, so October and November 2025 one-month changes are softer than usual; I have not verified BEA's method and the chart text should not lean on those two months. The build should still assert consecutive months, because every lag in the source is positional.
- **Revisions are large and routine.** Each monthly release revises earlier months (prices, and nominal spending, hence the weights); the annual update each September revises several years; comprehensive updates can change the index base year. Consequences: (a) history in every chart can change between runs, so a frozen edition must be tied to its run; (b) the fixed baseline columns `2024` and `2018-2019` in the table are not constants; (c) a base-year change would alter levels in `T20806` and the "chained (2017) dollars" label, so read the base year from the table title rather than hard-coding it; (d) do not cache `pce` across runs.
- **Files are overwritten in place by BEA** with no vintage in the name. Save the three text files per run with hashes and record `max(Period)`; refuse to build if it is not the expected month.
- **Label matching is fragile.** The source filters on `SeriesLabel` text. BEA has renamed lines before (see the unmatched cyclical names). Select by `SeriesCode` and fail loudly if a code or its expected label is missing.
- **Outlier filters** (`> -0.04`, `> -0.02`, `> -0.03`) silently drop bars. Only April 2020 is affected today. Implement them as written and report in `metadata.json` which months were dropped.

## 7. Open questions for Mike

1. RESOLVED 2026-11-25: the table now renders through the shared renderer's `table` type. (Original question: the contribution table has no renderer. Hold it (as with the jobs table), or add a table type now, or show the same numbers as a grouped column chart in the meantime?)
2. Real spending: display in trillions (divide by 1,000,000) or billions? The source's number and its label disagree.
3. Keep both annualization rules for contributions (compound-then-weight in the table, weight-then-compound in the three-panel chart), or standardize on one?
4. Non-housing services: keep the hand-built index, or switch to BEA's published series (`IA001260`, Table 2.8.4 line 28, already in the saved file)? They differ slightly. Related: BEA publishes its own monthly price contributions (Table 2.8.8); should the table eventually use those instead of nominal-share approximations?
5. `pce-cyclical`: fix the three unmatched names and promote it, or leave it held?
6. `pce-market-services-momentum` is not in the run script but you edited it recently. In or out?
7. Should the trend window on the spending charts (December 2021 to December 2024) stay fixed, and is the January 2025 vertical line still wanted?
