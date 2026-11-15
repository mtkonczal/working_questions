# GDP figure inventory (economics inventory for the port)

Written 2026-11-11 by hand from two sources, both read-only:

- `/Users/mtkonczal/Documents/R Projects/GDP` (called `GDP/` below). Not a git repository, so the working tree is the only copy; nothing in it can be checked against a HEAD. `CLAUDE.md` in that folder describes the pipeline.
- `/Users/mtkonczal/Documents/GitHub/BEA-PCE-Inflation-Analysis/8_gdp_release.r` (called `8_gdp_release.r`), untracked in that repo.

Every number labelled "fixture" was computed offline by me from one saved file: `BEA-PCE-Inflation-Analysis/data/gdp_pce_20261029T214305Z/nipadataQ.txt` (with its two register files), retrieved 2026-10-29 21:43 UTC and holding the advance estimate for 2026 Q3. The same vintage's `manifest.csv` lists md5 `ff9fc1be6bc7b4151c6d65a6c016ce96` for `nipadataQ.txt`. I read it with `tidyusmacro::getNIPAFiles(location = <dir>, type = "Q")` and selected by series code, then compared with the source scripts' statements. No network pulls.

Line references are `file:line` in the source folder named.

## Which script Mike runs on GDP day, and how I can tell

Two things were produced on October 29, 2026, and they are different jobs.

1. **The charts: `GDP/00_summary.R`**, which loads the quarterly NIPA file once and sources `01_real_gdp.R`, `02_contribute_rgdp.R`, `03_contribute_investment.R`, `05_compare_2024_2025.R` and `06_supply_demand_goods.R` (`00_summary.R:23-30`). Evidence: eight PNGs in `GDP/graphics/` are stamped Oct 29 09:01, 31 minutes after the 8:30 release: `g1_overview`, `g1_overview_no_avg`, `g1_overview_two_avg`, `g1_yoy_gdp` (all from 01), `g2_components`, `g2_annualized_growth` (02), `g2a_investment_components` (03), `g6_supply_demand` (06). Their names match the numbered scripts exactly. Nothing else in the folder is newer than February 20, 2026. `CLAUDE.md` calls `00_summary.R` "the main entry point".
2. **A fact sheet: `8_gdp_release.r`**, written for the October 29 TikTok script (its first line says so). It downloaded the four BEA text files at 17:43 local time that evening, saved a vintage with md5s, and wrote `script_metrics.csv`, `quarterly_chart_data.csv`, `monthly_chart_data.csv`, `inflation_chart_data.csv`. It hard-codes `quarter <- "2026Q3"`, `month <- "2026M09"` and a target release date (`8_gdp_release.r:10-11, 32`), is untracked, and no chart reads its output. It is new this quarter.

So the chart set for the GDP collection is the `GDP/` numbered scripts. `8_gdp_release.r` is a numbers checklist for text and video. Its vintage guard (`:37-41`) and cell-lookup helper (`:50-54`) are worth copying into the refresh; its metrics are not charts and stay out (section 4). The PCE inventory was right to leave it out of PCE; it belongs here.

Caveats on the run itself:

- `05_compare_2024_2025.R` left no new output (its PNGs are July 2025) and reads `data/job_revisions.csv` (`05_compare_2024_2025.R:46`), which is not in `GDP/data/` (it sits at the folder root). It probably fails inside `00_summary.R`; `06` still has a fresh output, so Mike may be sourcing scripts one at a time. Either way 05 is not a recurring figure (FRED, local file, table renderer).
- `00_summary.R:19-20` sets `title_g1_overview <- "GDP Slowed in 2025"` and `g2_title_components <- "Slower GDP Number Driven by Consumption"`. The file's modified date is February 27, 2026, so unless these were overridden in the console, the October 29 PNGs carry 2025 titles. The collection needs neutral titles regardless.

## 1. Data source for refresh

**What the chart run pulls** (`00_summary.R:15-16`):

```r
nipa <- getNIPAFiles() %>%
  clean_names()
```

- Package: `tidyusmacro` 0.3.0. `getNIPAFiles()` defaults to `type = "Q"`. Several scripts also `library(govMacroTools)` (`01_real_gdp.R:5`, `06_supply_demand_goods.R:3`), the old name of the same package; the collection should not depend on it.
- **Files:** `https://apps.bea.gov/national/Release/TXT/` `SeriesRegister.txt`, `TablesRegister.txt` and `nipadataQ.txt` (about 35.6 MB; 2,608,771 rows after the table unnest in this vintage). Same host and register files the PCE collection already downloads. **The PCE collection does not download `nipadataQ.txt`** (its `config.yml` lists only `SeriesRegister.txt`, `TablesRegister.txt`, `nipadataM.txt`), so a GDP refresh must fetch the quarterly file; the two register files are identical in kind and could be re-fetched or shared.
- **Credentials: none.** Public flat files; no BEA API key, no `BEA_KEY`.
- **Third sources: none for the migrated charts.** `11_labor_share.R` and `05_compare_2024_2025.R` use FRED (`PRS85006173`, `UNEMPLOY`); `07_cbo_comparison.R` uses a local CBO csv; `04_pce_cpi_comparison.R` needs BLS CPI. All of those stay out (section 4).
- **Columns after `clean_names()`:** `series_code, period, value, date, series_label, metric_name, calculation_type, default_scale, table_id_line_no, series_code_parents, table_id_list, table_id, line_no, table_title`. A series appears once per table line it sits on (`A191RL` is on eleven tables), which is why every selection below pairs the table with the line and the code.
- **Quarterly dating.** `getNIPAFiles` turns `2026Q3` into `2026-09-01` (`BEA_format_date`: Q1 to March, Q2 to June, Q3 to September, Q4 to December). That is the last month of the quarter and is the edition key the site wants. The saved file has all four quarter-end months and nothing else.
- **Which estimate is the latest: the advance estimate for 2026 Q3.** BEA released it on 2026-10-29 (the script's own target date, `8_gdp_release.r:32`); the file's latest period is `2026Q3` and no later one exists. **The flat file carries no estimate label**, so the refresh must be told (`--estimate advance|second|third`) and must record it in the manifest. Expected next vintages: second estimate in late November 2026 and third in late December 2026. I could not check the 2026 BEA release calendar offline, so confirm the dates before the first live refresh. As of 2026-11-11 the second estimate has not been published.
- **Detail that the advance file does not have.** `T11400` (corporate profits, `10_corporate_profits.R`) ends at 2026Q2 for lines 1, 17 and 27 while `T10101` and the rest end at 2026Q3; profits first appear with the second estimate. Not used by any recommended chart.
- **BEA overwrites these files in place.** The vintage guard in `8_gdp_release.r:37-41` (stop if the file's latest period is not the expected one) is the right pattern; copy it.

Series used by the recommended charts, with code and line (every one found on the stated table and line in the saved file; values as of the advance estimate for 2026Q3):

| Table | Line | Code | Label as BEA carried it | 2026Q3 |
|---|---|---|---|---|
| T10401 (1.4.1) | 1 | `A191RL` | Gross domestic product, % change from preceding period, annual rate | 3.4 |
| T10401 | 8 | `PB000003` | Final sales to private domestic purchasers, same | 4.9 |
| T10106 (1.1.6) | 1 | `A191RX` | Gross domestic product, chained dollars ($ millions) | 24,611,077 |
| T10403 (1.4.3) | 8 | `IB000003` | Final sales to private domestic purchasers, quantity index | 129.696 |
| T10102 (1.1.2) | 2 | `DPCERY` | Personal consumption expenditures, contribution (pp) | 2.52 |
| T10102 | 7 | `A006RY` | Gross private domestic investment | 3.27 |
| T10102 | 15 | `A019RY` | Net exports of goods and services | -3.32 |
| T10102 | 22 | `A822RY` | Government consumption expenditures and gross investment | 0.90 |
| T10102 | 9 | `A008RY` | Nonresidential | 1.78 |
| T10102 | 13 | `A011RY` | Residential | -0.12 |
| T10102 | 14 | `A014RY` | Change in private inventories | 1.61 |
| T10103 (1.1.3) | see section 3 | see section 3 | quantity indexes (2017=100) | see section 3 |
| T20303 (2.3.3) | 3 | `DDURRA` | Durable goods, quantity index | 154.947 |
| T20304 (2.3.4) | 3 | `DDURRG` | Durable goods, price index | 110.184 |

## 2. Recurring figures

All series are seasonally adjusted (BEA publishes quarterly NIPA SA only), U.S. total, quarterly. Percent changes are quarter on preceding quarter at an annual rate (BEA's own rate, published to one decimal) unless the row says otherwise.

| Figure | Source script | Source output | Series (table:line, code) | Basket | Denominator | Adj. | Horizon | Units | Weight | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| `gdp-growth-overview` | `01_real_gdp.R:16-155, 160-302` | `graphics/g1_overview.png` (one average line); `g1_overview_no_avg.png`; `g1_overview_two_avg.png` | T10401:1 `A191RL`; T10401:8 `PB000003` | Real GDP; real final sales to private domestic purchasers | n/a (growth rates) | SA | quarterly, annual rate; bars from 2023Q1; reference lines: compound annual growth 2023-24 and 2025 | percent, annualized | none | **MIGRATED** (one chart, both averages; see note) |
| `gdp-yoy-growth` | `01_real_gdp.R:307-386` | `graphics/g1_yoy_gdp.png` | T10106:1 `A191RX`; T10403:8 `IB000003` | same two measures | four quarters earlier | SA | 4-quarter change, from 2022Q1; Q4 values highlighted | percent | none | **MIGRATED** |
| `gdp-contributions` | `02_contribute_rgdp.R:6-68` | `graphics/g2_components.png` | T10102:2 `DPCERY`, :7 `A006RY`, :15 `A019RY`, :22 `A822RY` | Consumption, investment, net exports, government | contribution to total real GDP growth | SA | quarterly, annual rate; from 2023Q1 | percentage points | BEA's additive contributions | **MIGRATED** |
| `gdp-investment-components` | `03_contribute_investment.R:8-53` | `graphics/g2a_investment_components.png` | T10102:9 `A008RY`, :13 `A011RY`, :14 `A014RY` | Nonresidential fixed, residential fixed, change in inventories | contribution to total real GDP growth | SA | quarterly, annual rate; from 2023Q1 | percentage points | BEA's additive contributions | **MIGRATED** |
| `gdp-growth-by-component` | `02_contribute_rgdp.R:75-190` | `graphics/g2_annualized_growth.png` | T10103 lines 2, 3, 6, 7, 8, 16, 17, 18, 19, 22 (code-by-line in section 3) | Consumption, investment, trade, government, by sub-type | n/a | SA | change over the latest four quarters (not annualized) | percent | none | **HELD**: four of ten bars carry the wrong label in the source |
| `gdp-durable-goods-price-quantity` | `06_supply_demand_goods.R:12-86` | `graphics/g6_supply_demand.png` | T20303:3 `DDURRA`; T20304:3 `DDURRG` | Durable goods PCE | n/a | SA | quarterly levels since 2023, plotted as a path | index, 2017=100 | none | **HELD**: scatter/path chart type |

The `GDP/graphics/` files from July 2025 and December 2025 (`economy_summary`, `jobs_chart`, `labor_share`, `corporate_profits`, `pce_spending`, `g3a/b`, `g2_horizontal_snapshot`, `g2_nested_facets`, `g5_inventories`) and the February 2026 pair (`g4_pce_cpi_comparison`, `g7_cbo_comparison`) are not part of the October 29 run; see section 4.

Note on the three overview variants: the source saves all three on every run. One chart with both averages is the superset; keep the other two only if Mike uses them.

## 3. Transformations, as the source computes them

### gdp-growth-overview

```r
# 01_real_gdp.R:16-19
real_gdp <- nipa |>
  filter(series_code == "A191RL", table_id == "T10401") |>
  select(date, value) |> mutate(series = "Real Gross Domestic Product")
# :24-28   (selected by line only; pin PB000003 too)
pfdd <- nipa |> filter(table_id == "T10401", line_no %in% c(8)) %>% arrange(date) %>% ...
# :33-34
plot_df <- bind_rows(real_gdp, pfdd) |> filter(year(date) >= 2023) |> mutate(... value_pct = value / 100,
    label = 100 * round(value_pct, digits = 3), ...)
# :56-62
cagr_23_24 <- function(df) { df |> filter(year(date) %in% 2023:2024) |>
    mutate(qtr_factor = (1 + value / 100)^(1 / 4)) |> summarise(cagr = prod(qtr_factor)^(1 / 2) - 1) |> pull(cagr) }
# :206-212
cagr_2025 <- function(df) { df |> filter(year(date) == 2025) |>
    mutate(qtr_factor = (1 + value / 100)^(1 / 4)) |> summarise(cagr = prod(qtr_factor) - 1) |> pull(cagr) }
```

Two facet panels ("Real Gross Domestic Product", "Final Sales to Private Domestic Purchasers"), columns, the latest quarter highlighted, the value printed in the bar. Reference lines are the compound annual growth rate for calendar 2023-24 (geometric mean of the eight quarterly annualized rates, expressed per year) and for calendar 2025 (product of four). Both use BEA's published one-decimal rates, not levels.

Fixture (percent, annualized), 15 quarters from 2023Q1:

| Quarter | GDP | Final sales | | Quarter | GDP | Final sales |
|---|---|---|---|---|---|---|
| 2023Q1 | 3.4 | 4.7 | | 2025Q1 | 0.1 | 2.1 |
| 2023Q2 | 2.2 | 2.5 | | 2025Q2 | 4.0 | 2.7 |
| 2023Q3 | 4.5 | 3.0 | | 2025Q3 | 3.9 | 3.2 |
| 2023Q4 | 3.6 | 3.5 | | 2025Q4 | 0.2 | 1.8 |
| 2024Q1 | 1.4 | 2.3 | | 2026Q1 | 2.5 | 1.8 |
| 2024Q2 | 3.6 | 3.4 | | 2026Q2 | 2.2 | 4.6 |
| 2024Q3 | 3.2 | 3.7 | | 2026Q3 | 3.4 | 4.9 |
| 2024Q4 | 2.4 | 3.4 | | | | |

Reference lines: 2023-24 GDP 3.03342%, final sales 3.31014%; 2025 GDP 2.03230%, final sales 2.44857%.

### gdp-yoy-growth

```r
# 01_real_gdp.R:307-325
yoy_both <- bind_rows(
  nipa %>% filter(table_id == "T10106", line_no == 1) %>% select(date, value) %>% arrange(date) %>%
    mutate(yoy = value / lag(value, 4) - 1, series = "Real Gross Domestic Product"),
  nipa %>% filter(table_id == "T10403", line_no == 8) %>% select(date, value) %>% arrange(date) %>%
    mutate(yoy = value / lag(value, 4) - 1, series = "Final Sales to Private Domestic Purchasers")) %>%
  filter(year(date) >= 2022)
# :336-337
q4_dots <- yoy_both %>% filter(month(date) == 12, year(date) %in% c(2023, 2024, 2025), !is.na(yoy))
```

Computed from levels (chained dollars and a quantity index), so it is unrounded and will differ from compounding the published one-decimal rates. The lag is positional (4 rows). The highlighted Q4 points are hard-coded to 2023, 2024 and 2025.

Fixture (yoy, percent): GDP 2025Q1 2.31112, Q2 2.42061, Q3 2.60068, Q4 2.04604, 2026Q1 2.63917, Q2 2.19157, **Q3 2.06574**; final sales 3.11592, 2.94732, 2.83407, 2.43793, 2.37539, 2.84689, **3.27595**. Q4 points: GDP 2023Q4 3.41543, 2024Q4 2.64187, 2025Q4 2.04604; final sales 3.43381, 3.17821, 2.43793. Cross-check: `8_gdp_release.r:56` computes the same GDP figure, 2.0657392375537764 (`script_metrics.csv`).

### gdp-contributions

```r
# 02_contribute_rgdp.R:6-25
contr_gdp <- nipa %>%
  filter(table_id == "T10102", line_no %in% c(2, 7, 15, 22)) %>%
  mutate(value = value / 100, series_label = case_when(line_no == 2 ~ "Consumption", line_no == 7 ~ "Investment",
      line_no == 15 ~ "Net exports", line_no == 22 ~ "Government"), ...
      big_lbl = if_else(abs(value) >= big_cut, number(value * 100, accuracy = 0.1), NA_character_))
# :4   big_cut <- 0.003   # label if |contribution| >= 0.1 pp    (comment is wrong: 0.003 is 0.3 pp)
# :32-34, 59   filter(year(date) >= 2023) ... facet_wrap(~series_label)
```

Four column panels (each component in its own panel; the stacked view is not drawn), from 2023Q1, in percentage points, labels on bars of 0.3 pp or more. BEA's contributions are additive: the four lines sum to GDP growth within rounding.

Fixture (pp):

| Quarter | Consumption | Investment | Net exports | Government | Sum (GDP, published) |
|---|---|---|---|---|---|
| 2025Q1 | 0.44 | 3.86 | -4.04 | -0.12 | 0.14 (0.1) |
| 2025Q2 | 1.43 | -2.30 | 4.49 | 0.40 | 4.02 (4.0) |
| 2025Q3 | 2.45 | 0.15 | 1.00 | 0.28 | 3.88 (3.9) |
| 2025Q4 | 1.28 | 0.19 | -0.25 | -1.01 | 0.21 (0.2) |
| 2026Q1 | 0.49 | 1.25 | -0.04 | 0.80 | 2.50 (2.5) |
| 2026Q2 | 2.51 | 0.82 | -1.10 | -0.01 | 2.22 (2.2) |
| 2026Q3 | 2.52 | 3.27 | -3.32 | 0.90 | 3.37 (3.4) |

### gdp-investment-components

```r
# 03_contribute_investment.R:8-22
contr_gdp <- nipa %>% filter(table_id == "T10102", line_no %in% c(9, 13, 14)) %>%
  mutate(value = value / 100, series_label = case_when(line_no == 9 ~ "Non-residential",
         line_no == 13 ~ "Residential", line_no == 14 ~ "Inventories"), ...
         big_lbl = if_else(abs(value) >= big_cut, 100*round(value, digits = 3), NA))
# :4  big_cut <- 0.001
```

Three column panels from 2023Q1, pp, labels at 0.1 pp or more. Nonresidential plus residential is fixed investment (line 8); adding inventories gives total investment (line 7).

Fixture (pp, nonresidential / residential / inventories; sum equals the T10102:7 value): 2025Q3 0.54 / -0.25 / -0.14 (0.15); 2025Q4 0.30 / -0.07 / -0.04 (0.19); 2026Q1 1.36 / -0.29 / 0.18 (1.25); 2026Q2 1.25 / 0.10 / -0.53 (0.82); **2026Q3 1.78 / -0.12 / 1.61 (3.27)**.

### gdp-growth-by-component (held: label error)

```r
# 02_contribute_rgdp.R:75-78, 121-134
end_date   <- max(nipa$date[nipa$table_id == "T10103"])
start_date <- end_date %m-% years(1)
ann_df <- nipa %>% filter(table_id == "T10103", line_no %in% ann_line_nos) %>% group_by(line_no) %>%
  summarise(start_val = value[date == start_date], end_val = value[date == end_date], .groups = "drop") %>%
  mutate(bar_label = ann_label_map[as.character(line_no)], ..., growth = end_val / start_val - 1, ...)
```

The calculation (quantity index now over the index four quarters earlier, minus one) is fine and is **not annualized**, although the title is built as "Annualized Growth Rates: Sep 2025 to Sep 2026" (`:171`) and the subtitle says four quarters. **The label map (`:80-91, 93-104`) does not match Table 1.1.3 for four of the ten lines.** Lines 17 and 18 are exports of goods and exports of services; line 19 is imports of goods and services; line 22 is total government; federal is 23 and state and local is 26. The source labels 17 "Imports", 18 "Total Government", 19 "Federal", 22 "State & Local". Lines 2, 3, 6, 7, 8, 16 are labelled correctly.

Fixture, four quarters to 2026Q3 (percent; code in the file by line):

| Line | Code | Source label | Source value | Correct label | Value if relabelled |
|---|---|---|---|---|---|
| 2 | `DPCERA` | Total Consumption | 2.5333 | same | |
| 3 | `DGDSRA` | Goods | 2.3382 | same | |
| 6 | `DSERRA` | Services | 2.6227 | same | |
| 7 | `A006RA` | Total Investment | 7.8687 | same | |
| 8 | `A007RA` | Fixed Investment | 6.0771 | same | |
| 16 | `B020RA` | Exports | 1.9554 | same | |
| 17 | `B253RA` | **Imports** | 4.3599 | Exports of goods | |
| 18 | `B646RA` | **Total Government** | -2.0376 | Exports of services | |
| 19 | `B021RA` | **Federal** | 10.2943 | Imports of goods and services | |
| 22 | `B822RA` | **State & Local** | 0.9670 | Total government | |
| 23 | `B823RA` | not drawn | | Federal | 1.3838 |
| 26 | `B829RA` | not drawn | | State and local | 0.7797 |

Also: the value axis is limited to plus or minus 5 percent (`:166-167`) and group labels sit at a hard-coded `y = 0.058` (`:159`), so Total Investment (7.9), Fixed Investment (6.1) and the bar the source calls Federal (10.3) run off the axis. The held status is for Mike to decide whether the port uses the correct mapping (my recommendation: select by code, use 16 Exports, 19 Imports, 22 Government, 23 Federal, 26 State and local, and drop the mislabelled bars) or ports the source as is (not recommended). The shared `category_bar` type can draw it.

### gdp-durable-goods-price-quantity (held)

```r
# 06_supply_demand_goods.R:12-21
cc <- inner_join(nipa %>% filter(table_id == "T20303", series_code == "DDURRA") %>% select(date, goods_quantity = value),
                 nipa %>% filter(table_id == "T20304", series_code == "DDURRG") %>% select(date, goods_price = value), by = "date")
```

Path in (quantity, price) space from 2023Q1, five points labelled. Fixture: 2025Q4 quantity 150.741 price 107.477; 2026Q1 151.359 / 108.735; 2026Q2 154.071 / 109.601; 2026Q3 154.947 / 110.184. The title "Durable Goods Seeing a Supply Shock" is an interpretation the data alone do not carry (higher price with higher quantity is consistent with a demand increase too).

### Flagged notes (recorded, not changed; these are Mike's calls)

1. **Wrong labels on four bars of `g2_annualized_growth`** (above). Most serious item in the GDP folder: the published Oct 29 PNG, if it came from this code, labels exports of goods as "Imports", exports of services as "Total Government", imports as "Federal" and total government as "State & Local".
2. **Compounding rounded growth rates.** The 2023-24 and 2025 averages compound BEA's one-decimal annualized rates. 2025 compounds to 2.0323%; computed from levels, Q4 2025 over Q4 2024 is 2.0460% (`T10106`). The difference is 0.014 pp and comes only from rounding.
3. **Baselines and highlights are hard-coded to calendar years** (`2023:2024`, `== 2025`, Q4 dots for 2023 to 2025, `year(date) >= 2023`). They will not move with the calendar; a 2027 edition would still show "2023-24" and "2025".
4. **Stale and interpretive text.** Titles "GDP Slowed in 2025", "Slower GDP Number Driven by Consumption", "Real Growth Values Slowed in 2025", "Durable Goods Seeing a Supply Shock", "Investments Broken Down". The second says consumption drove the slowdown; in the Q3 2026 data consumption contributes 2.52 pp, the same as 2026Q2's 2.51.
5. **The Q3 number is the advance estimate**, which BEA revises twice within two months and again each September. Captions need to say so.
6. **`GDP/02_contribute_rgdp copy.R` and `GDP/05_compare_2023_24_2025.R` are stale duplicates** (December 2025 and July 2025); ignore.
7. **The data are quarterly but the axis labels are months.** `scale_x_date(date_labels = "%b\n%Y")` prints "Sep 2026" for 2026Q3. The source does the same; a reader can misread it.
8. **Contribution lines sum to published GDP growth only within rounding**: 3.37 against 3.4 in 2026Q3.

## 4. Not recurring: kept out of the monthly build

| Source | What it is | Why it stays out |
|---|---|---|
| `8_gdp_release.r` (PCE repo) | Fact sheet for the Oct 29 TikTok: GDP and PCE growth, contributions (PCE 2.52, computers 0.72, software 0.23, R&D 0.21 pp), private final demand 4.9, residential investment growth -3.3 and -19.08% from its 2021Q1 peak, headline PCE 3.649% and core 3.121% y/y, saving rate 3.8% (August 4.0%), real DPI -0.27% m/m | One release, hard-coded `2026Q3`/`2026M09`; a list of numbers, not a figure; needs the monthly file too. Its `script_metrics.csv` is a ready checklist for a briefing's text. The numbers in the list are tables T10101, T10102, T10106, T10401, T10502, T20304, T20305, T20306, T20600 |
| `GDP/ai_in_gdp.html` | Hand-built "AI in GDP and Inflation" page, Oct 29 | One-off HTML with editorial attribution |
| `GDP/05_compare_2024_2025.R` | Table of 2024 vs 2025 growth with payroll revisions (`gt`, `webshot2`) | FRED `UNEMPLOY`, local `job_revisions.csv` (wrong path), needs a table renderer |
| `GDP/07_cbo_comparison.R` | Real GDP level against CBO's January 2025 baseline | Local CBO csv and workbook from January 2025; last run Feb 2026 |
| `GDP/04_pce_cpi_comparison.R` | PCE vs CPI reconciliation (`U90100`) with BLS CPI | Commented out of `00_summary.R:32`; second source |
| `GDP/10_corporate_profits.R` | Corporate profits share (`T11400:27` over `:17`) | Not in the advance estimate (ends 2026Q2); not sourced by `00_summary.R` |
| `GDP/11_labor_share.R` | Labor share from FRED `PRS85006173` | Third source; hand-shifted dates (`+2 months`) |
| `GDP/03_pce_spending.R` is commented out; `99_pce_spending.R`, `consumption.R`, `99_contr_pce.R`, `99_autos.R`, `99_private_inventories.R`, `99_tk.R`, `supercore.R`, `05_compare_2023_24_2025.R`, `02_contribute_rgdp copy.R` | Exploratory or superseded | Not sourced by the run; `consumption.R` uses FRED `USREC` |
| `GDP/GDP r charts/` | 2022 to 2023 scripts using the BEA API and `0_helper_functions.R` | Old method, BEA key, stale |
| `GDP/my_nipaQ.rds`, `nipaQ.rds` | Cached April and July 2025 vintages | Stale; do not use as inputs |

## 5. Library sections, order and tier

Proposed `library.sections` (keys quoted):

- `'01'`: Headline growth
- `'02'`: What drove growth
- `'03'`: Components over four quarters
- `'04'`: Other measures

| seq | Chart | Section | Tier | Status |
|---|---|---|---|---|
| 1 | `gdp-growth-overview` | '01' | core | migrated |
| 2 | `gdp-yoy-growth` | '01' | core | migrated |
| 3 | `gdp-contributions` | '02' | core | migrated |
| 4 | `gdp-investment-components` | '02' | reserve | migrated |
| 5 | `gdp-growth-by-component` | '03' | reserve | held |
| 6 | `gdp-durable-goods-price-quantity` | '04' | archive | held |

Four charts build now. Renderer fit: overview is `column` facets with `ref_lines` per panel (two reference lines, one per baseline); yoy is `line` facets with highlighted points (`mark_dates` for the Q4 dots, or drop the highlight); contributions and investment are `facet_type: "column"` facets; `gdp-growth-by-component` would be `category_bar`.

## 6. Data gaps, revisions and quarterly dating

**Which estimate, and one edition per quarter.** The site keys editions by `YYYY-MM`. For GDP the same reference month, 2026-09, is published three times (advance 2026-10-29, second, third) and again after the annual update. If the edition key is only `2026-09`, the second estimate collides with the advance. Options for the conductor: key the edition `2026-09` and let a later estimate supersede it with the estimate recorded in the manifest and in the page's dateline ("Advance estimate"), or add an estimate suffix to the key. I recommend recording `estimate` in every run and build manifest and in each chart's caption regardless.

**Anything in the source that breaks under a quarter-end `YYYY-MM` key:**

1. **Positional lags.** `lag(value, 4)` (`01_real_gdp.R:313, 321`) is a calendar lag only if no quarter is missing. All series used are contiguous quarter by quarter in this vintage (checked: every code in the table above and every T10103 line in section 3 runs from 1947Q1 or 1947Q2 to 2026Q3 with no gap and no duplicate quarter). The PCE collection's `assert_contiguous` steps by one month; the GDP version must step by three.
2. **Month-based tests.** `month(date) == 12` for Q4 dots (`:337`) and `start_date <- end_date %m-% years(1)` (`02:76`) work with quarter-end dates; `date_breaks_n(n = 2, ...)` (`01:87`) picks every second quarter and is not a month rule. Port the intent, not the call.
3. **Labels and tooltips are months.** The shared renderer formats every date as a month: axis `%b\n%Y` (`renderer.js:89`) and tooltip `%B %Y` (`:38`). A 2026Q3 point will read "Sep 2026" and "September 2026", which looks like a monthly figure. Either add a quarter format to the renderer (my recommendation: a spec field that formats `2026-09-01` as "2026 Q3") or state in every subtitle and caption that dates are quarter-end months. This is a renderer change decided with Mike.
4. **Windows.** The `windows` presets in months (12, 24, 36) work but "1 Year" will show four points. State quarters in the labels.
5. **Edition-month vs data-month.** Reference month 2026-09 and the release month (October) differ by a month, the same as JOLTS. The page's dateline should use the release date.
6. **Hard-coded years** (section 3, flag 3): not a key problem but they make a 2027 edition wrong.

**Revisions.** Advance to second to third estimate each revise the latest quarter's growth, contributions and levels (BEA states typical revision sizes in the release; I do not quote them). The annual update (usually September) revises several years back, and a comprehensive update can change the chained-dollar base year (2017 in this vintage). Consequences: history in every chart can change between runs; the 2023-24 and 2025 averages and the Q4 dots are not constants; never cache the file across runs.

**Shutdown quarters.** The saved data show 2025Q4 at 0.2% (federal government contribution -1.01 pp) and 2026Q1 at 2.5% (government +0.80 pp). I believe this reflects the 2025 lapse in appropriations but did not verify it from BEA documentation; no quarter is missing, so no `known_gaps` entry is needed. A caption should not attribute the quarter to the lapse unless Mike confirms.

**Series selection.** The source filters `line_no` alone in places (`T10401:8`, `T10403:8`, `T10102` lines). BEA renumbers lines; select by table, line and code and check the label, as the PCE collection does.

## 7. Open questions for Mike

1. `g2_annualized_growth`: confirm the four mislabelled bars, and whether to relabel by line as above or drop those four bars. Is "four-quarter growth" the intended measure?
2. Do you use all three overview variants (one average line, none, two), or one chart with both averages?
3. Should the 2023-24 and 2025 reference lines stay as written, or move (for example 2025 and "since 2025 Q4")? Both are calendar-year hard codes.
4. Edition key for GDP: one edition per quarter that updates in place (advance, second, third), or a separate edition per estimate?
5. Quarter formatting: add a quarter label option to the renderer, or accept month labels with a caption note?
6. Is `8_gdp_release.r` a one-time fact sheet or a standing release-day tool? If standing, do you want its numbers as a table in the briefing (needs a table type) rather than charts?
