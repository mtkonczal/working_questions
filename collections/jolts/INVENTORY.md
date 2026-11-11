# JOLTS figure inventory (economics inventory for the port)

Written 2026-11-11 by hand from the source repo, sibling `BLS-JOLTS-Analysis` (HEAD `973ef2f`, "Rerun JOLTS graphics in ESP theme; add 2017 and 4.1% unemployment baselines"; tracked files are clean). Nothing here has been built yet. **Unlike PCE, the source repo holds no saved JOLTS data from 2026**, so I could not compute fixtures or confirm column contents offline; everything marked "verify in the saved run" is read from code, not from data.

Line references are `file:line` in the source repo.

**Which script is the monthly entry point.** The task named `01_run_monthly_analysis.R`, `01_monthly_analysis.R`, `4_graphics.R` and `jolts.R`. Only one of them is live:

- `01_monthly_analysis.R` is the current monthly script. It loads the data, sources `scripts/02_jolts_scripts.R` (chart functions) and saves the graphics. All eleven PNGs it writes are stamped November 3, 2026, 11:04.
- `01_run_monthly_analysis.R` and `4_graphics.R` are byte-identical to each other and are **dead**: they `setwd()` to a path under `/Users/mkonczal/`, use the `Larsseit` font and `theme_modern_rc`, depend on a 2022 snapshot `jolts_august` and an `eci` object nothing creates, and contain a syntax error (a pipe ending at line 230). Their outputs (`jolts1_*.png`, `jolts2_*.png`, ...) are dated September 2025 or older.
- `jolts.R` is a 2022 notepad (hard-coded `setwd`, `historical jolts.csv`, CPI and ECI objects from other scripts).
- `scripts/01_read_jolts.R` and `better_data_loader.R` are the old hand-rolled loaders, replaced by `tidyusmacro::getBLSFiles`.

## 1. Data source for refresh

**What the monthly run pulls** (`01_monthly_analysis.R:18-27`):

```r
jolts <- getBLSFiles("jolts", "<contact email>")
source("scripts/02_jolts_scripts.R")
ur <- fred_xts("UNRATE")
ur <- tibble(date = index(ur), urate = as.numeric(ur$UNRATE) / 100)
jolts <- jolts %>% left_join(ur, by = "date")
stopifnot(any(!is.na(jolts$urate)))
```

- **BLS JOLTS flat files**, `https://download.bls.gov/pub/time.series/jt/`, via `tidyusmacro::getBLSFiles("jolts", email)` (tidyusmacro 0.3.0). Files: `jt.data.1.AllItems` (about 34 MB), `jt.series`, and the lookups `jt.area`, `jt.dataelement`, `jt.industry`, `jt.ratelevel`, `jt.seasonal`, `jt.sizeclass`, `jt.state`. The result is one row per series and period with `series_id, year, period, value, date, is_average, seasonal, industry_code, state_code, area_code, sizeclass_code, dataelement_code, ratelevel_code` plus text columns (`dataelement_text`, `industry_text`, `sizeclass_text`) and `industry_display_level`. The package turns non-numeric values ("-") into NA.
- **Credentials: none**, but BLS requires a contact address in the User-Agent. The source hard-codes a personal address; the collection should read it from `BLS_CONTACT_EMAIL` as CPI does and keep it out of the repo.
- **Third source, and it matters for the offline build: FRED.** Downloaded over `curl` from `https://fred.stlouisfed.org/graph/fredgraph.csv?id=<ID>` (`scripts/02_jolts_scripts.R:26-34`), no key:
  - `UNRATE` (unemployment rate, SA, percent, published to one decimal). Joined onto every JOLTS row as `urate`, a fraction. Needed by the Beveridge curves, the matching-efficiency chart and the vacancy-to-unemployment Phillips curve.
  - `CPILFESL` (core CPI index, SA). Fetched inside `draw_bc_pc_curve` each time it is called.
  - `UNRATE, CPILFESL, JTSJOR, JTSQUR, PCEPILFE, JTSQUL, PAYEMS`: fetched **as a side effect of sourcing** `scripts/02_jolts_scripts.R` (`:281-289`), to draw the core PCE against quits chart at the bottom of that file.
  - `UNRATE` is the BLS series `LNS14000000`; `UNEMPLOY` is `LNS13000000`. The refresh can take both from BLS and avoid FRED for every chart recommended as migrated (see open question 1). The held Phillips-curve charts are the only ones that need CPI or BEA data.
- **No ECI** in the current monthly path. ECI appears only in retired scripts (`0_2_JOLTS_ECI.R`, `1_b_JOLTS_ECI_data.R`, `5_JOLTS_eci_analysis.R`).
- **Latest reference month expected as of 2026-11-11: September 2026** (preliminary), with August 2026 revised. This is inferred, not verified from data: the graphics were all regenerated at 11:04 on Tuesday, November 3, 2026, which fits a 10:00 JOLTS release that morning, and September is the month a JOLTS release in the first week of November normally covers. Confirm `max(date)` for `JTS000000000000000JOR` on the first refresh. October 2026 should follow in early December.
- **Timing against the jobs report.** CPS runs about a month ahead of JOLTS: the October 2026 unemployment figures arrived with the jobs report around November 6. A refresh taken now will have unemployment for a month JOLTS does not cover. The Beveridge and matching charts left-join unemployment onto JOLTS dates, so the extra month is ignored; the openings-against-unemployed chart full-joins, so its unemployment line can run one month past openings. Record the CPS vintage in the run manifest.

## 2. Recurring monthly figures

All series are seasonally adjusted, monthly, U.S. total, all size classes. JOLTS series IDs are `JT` + seasonal (`S`) + industry (6) + state (2) + area (5) + size class (2) + data element (2) + rate/level (1). `000000` is total nonfarm, `100000` is total private.

JOLTS rate definitions (BLS): the **hires rate** and **quits rate** are the month's hires or quits as a percent of employment; the **job openings rate** is openings on the last business day as a percent of employment plus openings. Levels are in thousands.

How I know these are the ones Mike uses: they are exactly the outputs of the one live script, all regenerated on the latest release day, and the latest commit message describes rerunning them and adding the 2017 baselines.

| Figure | Source script | Source output | Series IDs | Population | Denominator | Adj. | Horizon | Units | Weight | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| `jolts-three-measures` | `01_monthly_analysis.R:46-48` / `scripts/02_jolts_scripts.R::draw_three_headlines` | `graphics/three_measures.png` | `JTS100000000000000HIR`, `JTS100000000000000QUR`, `JTS100000000000000JOR` | Total private | Employment (hires, quits); employment plus openings (openings) | SA | Monthly rate, level of the rate; dashed line is the calendar-2019 mean | percent | none | **MIGRATED** |
| `jolts-three-measures-2017` | `01_monthly_analysis.R:51-59` | `graphics/three_measures_2017.png` | same | same | same | SA | same; dashed line is the calendar-2017 mean | percent | none | **MIGRATED** |
| `jolts-three-measures-2017-18` | `01_monthly_analysis.R:61-74` | `graphics/three_measures_2017_18_unrate_4_1.png` | same, plus `UNRATE` for a check only | same | same | SA | same; dashed line is the July 2017 to June 2018 mean | percent | none | **MIGRATED** |
| `jolts-openings-by-industry` | `01_monthly_analysis.R:87-94` / `::job_openings_by_industry` | `graphics/jolts_openings_industry.png` | `JTS100000000000000JOR` plus the job openings rate for each display-level-2 industry except Federal (list in section 3) | Total private and 11 industries | Employment plus openings, by industry | SA | Monthly rate; dashed line is each industry's 2019 mean | percent | none | **MIGRATED** |
| `jolts-matching-efficiency` | `01_monthly_analysis.R:107-113` / `::draw_efficiency_curve` | `graphics/jolts_matching.png` and `graphics/efficiency_graph.png` (same chart saved twice) | `JTS100000000000000HIR`, `JTS100000000000000JOR`, `UNRATE` | Total private (JOLTS) against total civilian unemployment rate | see section 3 | SA | Monthly, index | index, December 2019 = 1 | none | **MIGRATED** (needs the unemployment rate in the saved run) |
| `jolts-openings-vs-unemployed` | Jobs repo `15_openings_vs_unemployed.R` (verbatim copy at `collections/jobs/support/legacy_snapshot/`); a copy of its output sits in this repo as `graphics/openings_vs_unemployed.png`, November 3 10:36, with no script here that writes it | `15_openings_vs_unemployed.png` | `JTS000000000000000JOL`, `LNS13000000` | Total nonfarm openings; civilian unemployed 16 and over | n/a (levels) | SA | Monthly levels since January 2023 | millions | none | **MIGRATED** (assigned to the JOLTS module by Mike, 2026-11-05, per `jobs-openings-vs-unemployed.yml`) |
| `jolts-beveridge-curve` | `01_monthly_analysis.R:77-80` / `::draw_beveridge_curve` | `graphics/jolts_bc.png` | `JTS000000000000000JOR`, `UNRATE` | Total nonfarm openings rate against unemployment rate | n/a | SA | Monthly, December 2000 on, connected path coloured by decade | percent against percent | none | **HELD** (renderer has no scatter or path type) |
| `jolts-quits-beveridge` | `01_monthly_analysis.R:82-84` | `graphics/jolts_quits_bc.png` | `JTS100000000000000QUR`, `UNRATE` | Total private quits rate against unemployment rate | n/a | SA | same | percent against percent | none | **HELD** (same) |
| `jolts-pc-quits` | `01_monthly_analysis.R:97-98` / `::draw_bc_pc_curve` | `graphics/pc_quits.png` | `JTS100000000000000QUR`, FRED `CPILFESL` | Total private quits rate against core CPI | n/a | SA | 3-month annualized core CPI; quadratic fit | percent against percent | none | **HELD** (scatter with regression line; needs CPI) |
| `jolts-pc-vu` | `01_monthly_analysis.R:100-105` | `graphics/pc_jo.png` | `JTS000000000000000JOR`, `UNRATE`, `CPILFESL` | Openings rate divided by unemployment rate, against core CPI | n/a | SA | same | ratio against percent | none | **HELD** (same) |
| `jolts-pc-core-pce-quits` | `scripts/02_jolts_scripts.R:280-359` (runs when the file is sourced) | `graphics/jolts_PC_quits.png` | FRED `JTSQUL`, `PAYEMS`, `PCEPILFE` (and `UNRATE`, `CPILFESL`, `JTSJOR`, `JTSQUR` fetched, mostly unused) | Quits level over payroll employment, against core PCE | Payroll employment | SA | 3-month annualized core PCE; quadratic fit | percent against percent | none | **HELD** (scatter with regression; needs BEA and CES data) |

## 3. Transformations, as the source computes them

### jolts-three-measures (and the two baseline variants)

```r
# scripts/02_jolts_scripts.R:54, 59-78
topline_series <- c("JTS100000000000000HIR", "JTS100000000000000QUR", "JTS100000000000000JOR")
baseline_2019 <- jolts %>%
  filter(period != "M13", seasonal == "S", series_id %in% topline_series) %>%
  mutate(value = value / 100) %>%
  filter(date >= baseline_start, date <= baseline_end) %>%
  group_by(series_id) %>%
  summarize(avg_2019 = mean(value)) %>% ungroup()
jolts %>%
  filter(period != "M13", seasonal == "S", ratelevel_code == "R", series_id %in% topline_series) %>%
  mutate(value = value / 100) %>%
  filter(year >= 2021) %>%
  left_join(baseline_2019, by = "series_id") %>%
  mutate(dataelement_textF = factor(dataelement_text, levels = c("Hires", "Quits", "Job openings")))
```

No transformation beyond units: the published rate (percent) is plotted as is. Three line panels in the order Hires, Quits, Job openings, free y scales, display from January 2021. The dashed reference line in each panel is the arithmetic mean of the monthly rate over the inclusive baseline window:

| Chart | `baseline_start` | `baseline_end` | Label in the subtitle |
|---|---|---|---|
| `jolts-three-measures` | 2019-01-01 | 2019-12-01 | "2019" |
| `jolts-three-measures-2017` | 2017-01-01 | 2017-12-01 | "2017" |
| `jolts-three-measures-2017-18` | 2017-07-01 | 2018-06-01 | "July 2017 to June 2018, when unemployment averaged 4.1%" |

The third variant is guarded by a check that the build should keep (`01_monthly_analysis.R:63-65`):

```r
ur_window <- jolts %>% filter(series_id == "JTS000000000000000JOR", date >= "2017-07-01", date <= "2018-06-01")
stopifnot(nrow(ur_window) == 12, abs(mean(ur_window$urate) - 0.041) < 0.001)
```

The comment gives the neighbours: July 2017 to June 2018 averages 4.12%, the closest 12-month window to 4.1% in 2017-18. One calc with `baseline_start`, `baseline_end`, `baseline_label` as params covers all three. In renderer terms: `facets` with one `ref_lines` entry per panel.

### jolts-openings-by-industry

```r
# scripts/02_jolts_scripts.R:144-163
baseline_2019i <- jolts %>% filter(period != "M13", seasonal == "S", ratelevel_code == "R") %>%
  filter(industry_display_level == 2 | series_id == "JTS100000000000000JOR") %>%
  filter(dataelement_text == "Job openings") %>%
  filter(industry_text != "Federal") %>%
  mutate(value = value/100) %>%
  filter(year == 2019) %>%
  group_by(industry_text) %>% summarize(avg_2019 = mean(value)) %>% ungroup()
# main series: same four filters, then
  filter(year >= 2021) %>% left_join(baseline_2019i, by = "industry_text") %>%
  mutate(industry_text = str_replace_all(industry_text, "Professional and business services", "Professional/business services")) %>%
  mutate(industry_text = str_replace_all(industry_text, "Trade, transportation, and utilities", "Trade and transportation"))
```

Published job openings rate, no transformation; one line panel per industry with free y scales, display from January 2021, dashed line at each panel's calendar-2019 mean. Panels are ordered alphabetically by the (renamed) industry text.

Expected series: total private plus eleven industries. The industry codes below are from my knowledge of the JOLTS industry file and from the names in `by_industry.R:8-21`, **not read from data: verify against `jt.industry` (display level 2) in the saved run and fail if the filter does not return exactly 12 series.**

| Panel (source label) | Series ID |
|---|---|
| Total private | `JTS100000000000000JOR` |
| Mining and logging | `JTS110099000000000JOR` |
| Construction | `JTS230000000000000JOR` |
| Manufacturing | `JTS300000000000000JOR` |
| Trade and transportation (Trade, transportation, and utilities) | `JTS400000000000000JOR` |
| Information | `JTS510000000000000JOR` |
| Financial activities | `JTS510099000000000JOR` |
| Professional/business services | `JTS540099000000000JOR` |
| Private education and health services | `JTS600000000000000JOR` |
| Leisure and hospitality | `JTS700000000000000JOR` |
| Other services | `JTS810000000000000JOR` |
| State and local | `JTS920000000000000JOR` |

Federal (`910000`) is excluded by name. State and local is kept, so the chart is not private-only despite the total-private panel. The source filter has no explicit `state_code`, `area_code` or `sizeclass_code` condition; it relies on industry detail existing only at the national, all-sizes level. Pin the IDs instead.

### jolts-matching-efficiency

```r
# scripts/02_jolts_scripts.R:248-254
matching <- jolts %>% filter(series_id %in% c("JTS100000000000000HIR", "JTS100000000000000JOR")) %>%
  select(date, dataelement_text, value, urate) %>%
  pivot_wider(names_from = dataelement_text, values_from = value) %>%
  rename(job_openings = `Job openings`, hires = Hires) %>%
  mutate(alpha = 0.4) %>%
  mutate(matching_efficiency = hires/((urate^alpha)*job_openings^(1-alpha))) %>%
  mutate(matching_efficiencyN = matching_efficiency/matching_efficiency[date == "2019-12-01"])
```

With h the total private hires rate, v the total private job openings rate and u the unemployment rate:

$$ME_t = \frac{h_t}{u_t^{0.4}\, v_t^{0.6}}, \qquad \text{plotted} = \frac{ME_t}{ME_{2019\text{-}12}}$$

`hires` and `job_openings` are in percent (not divided by 100) and `urate` is a fraction; the normalization removes the scale, so units do not affect the plotted series. Single line, full history from December 2000. The `nairu_est` block (`:257-260`) is computed and never plotted; it is used only to build date breaks. The same chart is saved under two file names.

### jolts-openings-vs-unemployed

From the jobs repo script (`15_openings_vs_unemployed.R:17-43, 74-81`):

```r
chart_start <- as.Date("2023-01-01")
unemployment_series <- "LNS13000000"            # CPS unemployment level, SA, thousands
openings_series <- "JTS000000000000000JOL"      # JOLTS total nonfarm job openings level, SA, thousands
... unemployed = as.numeric(.data[[unemployment_series]]) / 1000,
    openings   = as.numeric(.data[[openings_series]]) / 1000
plot_df <- openings_vs_unemployed %>% filter(date >= chart_start) %>%
  pivot_longer(c(unemployed, openings), names_to = "series", values_to = "value") %>% drop_na(value)
```

Two lines on one axis, millions, from January 2023, each labelled at its own last point. The source pulls from the BLS API (key `BLS_KEY`) with a FRED fallback (`UNEMPLOY`, `JTSJOL`); in this collection both series should come from the saved run. The legacy title is chosen by the data (`:102-107`: openings over unemployed at or above 1.03, at or below 0.97, or "about even"); a frozen chart needs a neutral title instead.

### Held figures (for the record, so they can be built when a chart type exists)

- **Beveridge curves** (`draw_beveridge_curve`, `:100-140`): x = `urate`, y = `value / 100` for one series, all months, drawn as a path in date order, coloured by decade (`floor(year / 10) * 10`), latest point enlarged and labelled with its month. `type = "Job Openings"` uses `JTS000000000000000JOR` (total nonfarm); `type = "Quits"` uses `JTS100000000000000QUR` (total private).
- **Phillips curves** (`draw_bc_pc_curve`, `:175-240`): y = core CPI 3-month annualized, `(CPILFESL / lag(CPILFESL, 3))^(12/3) - 1`; x = quits rate, or for openings `value / urate` (openings rate over unemployment rate, called "Vacancy-to-unemployment"); fit `lm(core_cpi ~ I(value^2))` (squared term only, no linear term) over all months; last four months joined by a path.
- **Core PCE against quits** (`:280-359`): `my_quits = JTSQUL / PAYEMS`, core PCE `(PCEPILFE / lag(PCEPILFE, 3))^4 - 1`, fit `lm(core_pce ~ my_quits + I(my_quits^2))`.

### Flagged notes (recorded, not changed; these are Mike's calls)

1. **Mixed populations in the matching-efficiency chart.** Hires and openings rates are total private; the unemployment rate is total civilian. The inputs are rates with different denominators (employment; employment plus openings; labor force), not the levels or labor-force-normalized rates in Blanchard, Domash and Summers, which the caption cites.
2. **The subtitle formula is the inverse of what is plotted.** The subtitle prints matching efficiency as (u^alpha v^(1-alpha)) / h; the code computes h / (u^alpha v^(1-alpha)). The title ("Matching Efficiency Remains Well Below Its December 2019 Level") matches the code. The chart text needs the corrected expression.
3. **Beveridge curve pair is not like for like.** The openings version uses total nonfarm; the quits version uses total private. Both against the total unemployment rate.
4. **"Vacancy-to-unemployment" is a ratio of rates** (openings rate over unemployment rate), not openings per unemployed person. The openings-against-unemployed chart uses the levels, which is the usual V/U.
5. **The unemployment rate is the published one-decimal `UNRATE`**, not a rate recomputed from levels (the jobs collection computes it from `LNS13000000 / LNS11000000`). To match the source, use the rounded published rate, which is `LNS14000000`.
6. **`period != "M13"` is applied in some functions and not others** (the Beveridge, Phillips and matching functions filter on `series_id` only). For `JTS` (seasonally adjusted) IDs I do not expect annual-average rows, but verify in the saved run that each pinned series has exactly one row per month.
7. **The 2019 baseline in the three-measures function** does not filter `ratelevel_code == "R"`; harmless because the three IDs are rates.
8. **Sourcing `scripts/02_jolts_scripts.R` hits the network and writes a PNG.** The function file is not pure. Port the functions, not the file.
9. **Interpretive titles to replace with neutral ones:** "Hires and Quits Sit Below 2019 Levels; Job Openings Have Nearly Returned", "Compared With 2017, Job Openings Are Higher but Hires and Quits Are Lower", "In 2017-18, With 4.1% Unemployment, Hiring and Quits Ran Higher Than Today", "Matching Efficiency Remains Well Below Its December 2019 Level". Some captions still say "Economic Security Project" inconsistently and the dead scripts say "Roosevelt Institute".
10. **Total private hires and quits against the 2017-18 unemployment window** is a comparison across a business-cycle position chosen by the unemployment rate; the choice of window is editorial and belongs in the chart note.

## 4. Not recurring: kept out of the monthly build

| Source script | What it is | Why it stays out |
|---|---|---|
| `01_run_monthly_analysis.R`, `4_graphics.R` (identical) | 2022-era monthly script: quits Beveridge curve, openings by industry, quits change scatter, revision comparison against August 2022 | Dead: foreign `setwd`, missing font and objects (`jolts_august`, `eci`), syntax error. Superseded by `01_monthly_analysis.R` |
| `01_monthly_analysis.R:30-43` | Layoffs rate by establishment size, 2025 on | Printed to screen only, no title, not saved |
| `jolts.R`, `3_JOLTS_notepad.R` | Notepads; long-run Beveridge with the Barnichon help-wanted index | Local `data/historical jolts.csv`, hard-coded paths, objects from other repos |
| `bc_curve.R` (untracked) | Beveridge curve using `getUnrateFRED()` (unemployed over labor force, unrounded) | One-off variant with an in-joke title; scatter type |
| `by_industry.R` (untracked) | Openings rate by industry, latest month against the 2024 annual average (`jolts_change_M13_to_latest.png`, September 2025) | Uses old loader column names (`display_level.x`, `state_text`) that `getBLSFiles` does not produce; compares an SA month with an NSA annual average; needs a horizontal bar type. Candidate for later |
| `pc_jolts_analysis.R`, `standalone_nonlinear_BCPC_openings_quits.R`, `2_v_wages.R`, `last_mile_of_inflation.qmd`, `time_trend.ipynb` | Phillips curve and wage analyses for posts | Research one-offs; FRED, CPI, supply-chain CSV |
| `0_2_JOLTS_ECI.R`, `1_b_JOLTS_ECI_data.R`, `1_c_load_cpi_data.R`, `5_JOLTS_eci_analysis.R` | JOLTS against ECI by industry | Quarterly ECI and CPI pulls, local `eci_prior.csv`, `data/last_cpi_data.RData`; not run since 2023 |
| `scripts/01_read_jolts.R`, `better_data_loader.R` | Old loaders | Replaced by `getBLSFiles` |
| `make_logo.R` | Logo | Not a chart |
| `graphics/beveridge_by_state*.png`, `regression_line*.png`, `jolts_bc_quarters.png` and similar | Older outputs, September 2025 or earlier | No live script writes them |

## 5. Library sections, order and tier

Proposed `library.sections` (keys quoted):

- `'01'`: Openings, hires and quits
- `'02'`: By industry
- `'03'`: Beveridge curve and matching
- `'04'`: Labor market and inflation

| seq | Chart | Section | Tier | Status |
|---|---|---|---|---|
| 1 | `jolts-three-measures` | '01' | core | migrated |
| 2 | `jolts-openings-vs-unemployed` | '01' | core | migrated |
| 3 | `jolts-three-measures-2017` | '01' | reserve | migrated |
| 4 | `jolts-three-measures-2017-18` | '01' | reserve | migrated |
| 5 | `jolts-openings-by-industry` | '02' | core | migrated |
| 6 | `jolts-beveridge-curve` | '03' | core | held |
| 7 | `jolts-quits-beveridge` | '03' | reserve | held |
| 8 | `jolts-matching-efficiency` | '03' | reserve | migrated |
| 9 | `jolts-pc-quits` | '04' | archive | held |
| 10 | `jolts-pc-vu` | '04' | archive | held |
| 11 | `jolts-pc-core-pce-quits` | '04' | archive | held |

Six charts build in the first cut (four calcs: three-measures with baseline params, industry facets, matching efficiency, openings against unemployed). All fit existing renderer types: `facets` with `ref_lines`, and `line`. The Beveridge curve is tier `core` even though held, because it is the chart Mike leads with when a scatter type exists; that is the single renderer addition that would unlock five of the held charts.

## 6. Data gaps and revisions the build must handle

- **October 2025 unemployment does not exist.** There was no October 2025 household survey (lapse in appropriations), so `UNRATE`/`LNS14000000` and `LNS13000000` are missing for 2025-10 (the jobs collection records this as `known_gaps.cps: ["2025-10-01"]`). Effects: `jolts-matching-efficiency` is NA for 2025-10 and must show a gap, not an interpolated point; `jolts-openings-vs-unemployed` has a missing unemployed point (the legacy ggplot drops the NA row and draws straight from September to November; the renderer should show a null gap); the held Beveridge and vacancy-to-unemployment charts lose that month. The `jolts-three-measures-2017-18` check is unaffected. Carry the same `known_gaps` entry and test for it.
- **JOLTS itself, October 2025.** My recollection is that BLS collected and published October 2025 JOLTS late, together with September 2025, so there is no JOLTS gap. I could not verify this offline. The build should check each pinned series for consecutive months from December 2000 and fail loudly, with a `known_gaps` list ready if a month is absent.
- **Monthly revisions.** Every release revises the prior month (preliminary to final). The latest point is preliminary and the one before it changes from the last edition; frozen editions must be tied to their run. The dead script compared against a saved August 2022 snapshot to show revisions; with saved runs a prior-month revision chart becomes easy later, but it is not in the current monthly set.
- **Annual revisions.** With the January data (published in March), BLS re-benchmarks to CES and re-estimates seasonal factors, revising roughly five years of seasonally adjusted data. The 2019 and 2017 baseline means are therefore stable but not constants; compute them from the run, never hard-code.
- **History starts December 2000.** Any calc that needs lags or baselines should take the full history from the flat file.
- **Suppressed values** arrive as NA from `getBLSFiles`. Not expected for the national series used here; assert none.
- **Series are selected by text in places** (`dataelement_text == "Job openings"`, `industry_text != "Federal"`). Pin series IDs and check the labels match.

## 7. Open questions for Mike

1. Unemployment: may the JOLTS refresh take `LNS14000000` and `LNS13000000` from BLS instead of FRED `UNRATE`/`UNEMPLOY`? Same published numbers, one less host, and the build stays offline against a single saved run.
2. The Beveridge curve is held only for lack of a scatter/path chart type. Worth adding that type now? It would also unlock the quits curve and the three Phillips-curve charts.
3. Matching efficiency: the subtitle formula is inverted relative to the code. Confirm the plotted series (hires over u^0.4 v^0.6) is the intended one, and whether total private hires and openings against the total unemployment rate is deliberate.
4. Are the two 2017 baseline variants monthly staples or a one-time comparison from the November 3 release?
5. Openings by industry: keep State and local alongside total private, and keep Federal out?
6. Which Beveridge pairing do you want as standard: total nonfarm openings and total private quits (as now), or one population for both?
7. Is a prior-month revisions chart wanted once two runs are saved?
