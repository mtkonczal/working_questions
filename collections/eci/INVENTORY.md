# ECI figure inventory (economics inventory for the port)

Written 2026-11-11 by hand from the source repo `/Users/mtkonczal/Documents/GitHub/BLS_ECI_Monthly_Numbers` (called `ECI/` below; HEAD `8a4963f`; working tree has uncommitted edits to `scripts/03_healthcare.R` and new untracked `datawrapper/`). Nothing has been built.

**There is no saved ECI series data anywhere I could find.** The repo keeps only two frozen pre-2006 history files, a datawrapper kit and an ECEC contributions file (all three listed in section 3 as fixtures); `tidyusmacro/verification/eci.rds` is a data profile ending 2026-06, not data. So the parity fixtures below are weaker than for PCE and GDP: the 12-month NSA private wage and health insurance numbers are real saved values for 2026Q3; the CPI side is computed from a saved CPI run; the SA 3-month series used by most charts have **no saved Q3 2026 values**. Those must be checked on the first refresh. Where I am inferring rather than reading, I say so.

Line references are `file:line` in `ECI/`.

## Which script Mike runs on ECI day, and how I can tell

`ECI/0_ECI_monthly_analysis.R` (58 lines) is the entry point. It loads the data, sources `scripts/02_ECI_analysis.R` and saves seven PNGs (`:22, 28, 33, 39-44, 49, 53, 58`). All seven are stamped Oct 30 09:36, an hour after the 8:30 release: `ECI_long`, `ECI_incentive_SA`, `eci_difference`, `unrate_versus_eci`, `four_bars`, `ECI_union_YoY`, `eci_cpi_yoy`. Its titles are typed for Q3 2026 ("ECI Wage Growth Cools Across All Four Measures in Q3 2026", "Inflation Outran ECI Wages in Q3 2026"), so it is edited each quarter. `scripts/03_healthcare.R` was run later the same morning (PNGs 11:00 to 12:07) for the blog post; it is not called from the entry point and is new this quarter. The release date, **2026-10-30**, is confirmed by `datawrapper/README.md` ("ECI release of Oct 30, 2026 (data through 2026 Q3)") and the repo's commits.

## 1. Data source for refresh

**What the run pulls** (`0_ECI_monthly_analysis.R:14`):

```r
eci <- getBLSFiles("eci", "<personal email, hard-coded>")
```

- **BLS ECI flat files** via `tidyusmacro::getBLSFiles` (0.3.0): `https://download.bls.gov/pub/time.series/ci/`, `ci.data.1.AllData` (about 8.6 MB) plus lookups `ci.area`, `ci.estimate`, `ci.industry`, `ci.occupation`, `ci.owner`, `ci.periodicity`, `ci.seasonal`, `ci.subcell`. BLS requires a contact address in the request; the source hard-codes a personal one. The collection should read it from `BLS_CONTACT_EMAIL` (as CPI does) or avoid it: JOLTS here pulled the same kind of BLS series through the BLS Public Data API v2 with `BLS_KEY`, which has the further advantage of pinned series IDs. I recommend the API for the same reason (one saved run, no contact address). Cost: the API returned no catalog text for JOLTS, so labels would live in `config.yml`; every ID below has a label from the source's own comments or code.
- **Second source, from BLS, needed by two migrated charts: CPI-U.** `scripts/bls_api.R:17-43` (`prep_BLS_data`, package `blsR`, `BLS_KEY` from `.Renviron`) pulls **`CUSR0000SA0`**, CPI-U all items, U.S. city average, SA, 1982-84=100, monthly (called at `02_ECI_analysis.R:233, 260`). It is the same BLS API and key the ECI refresh would use. It is also already in the CPI collection's saved runs, but modules must not read each other's runs, so pull it again in the ECI run. Needs no other deflator: the source uses headline CPI-U for "real" wages, not PCE or an ECI-specific deflator.
- **`LNS14000000`** (unemployment rate, SA, monthly; `02_ECI_analysis.R:69`) is needed only by the held scatter chart; **`CES0500000003`** (`:342`) only by `draw_chart`, which is never called. Neither is in the migrated set.
- **Frozen local files, read from the working tree:** `data/eci_long.csv` (SIC 3-month wage growth, 1980 to 2005) and `data/sic_eci_yoy_long.csv` (SIC 12-month, 1976 to 2005), both from `https://www.bls.gov/eci/data.htm` (`02_ECI_analysis.R:44-45`). They are history that BLS no longer updates; copy them verbatim with a hash. See the date conventions in section 3.
- **ECEC (employer costs, series `CMU...D`) is a different BLS survey** (`getBLSFiles("ecec", ...)`, `03_healthcare.R:30`) released about a quarter earlier than ECI (Q2 2026 on 2026-09-09). Used only by the health-share charts, which stay held.
- **Credentials:** `BLS_KEY` only (API route), no other keys. No BEA, FRED or Census.
- **Latest reference month: 2026-09 (Q3 2026), published 2026-10-30.** The next ECI is Q4 2026, expected in late January or early February 2027 (not checked against BLS's calendar). The ECI release for Q3 2025 was late: the source's commit for it is dated 2025-12-10.
- **Quarterly dating, checked in the package source** (`tidyusmacro:::bls_parse_period`): `Q01` to `Q04` map to months 3, 6, 9, 12, so 2026 Q3 is `2026-09-01`. That is the edition key. `Q05` (annual) rows get `date = NA` and `is_average = TRUE`; the source never filters them out (it filters by `series_id`, so they drop out of every chart). The older loader `scripts/01_load_ECI_data.R:75-83` did the same mapping by hand.
- **Series IDs** (all private-industry or civilian, all occupations, all industries; descriptions from the source's own comments, titles and captions; I did not confirm them against `ci.series`):

| Series ID | Description | Adj. | Change type | Source evidence |
|---|---|---|---|---|
| `CIS2020000000000Q` | Wages and salaries, private industry workers, 3-month percent change | SA | 3-month | `02_ECI_analysis.R:112, 240, 298, 306`; label at `:308` |
| `CIS1020000000000Q` | Wages and salaries, all civilian workers, 3-month | SA | 3-month | `:298, 307-308` |
| `CIS2010000000000Q` | Total compensation, private industry, 3-month | SA | 3-month | `:298, 307-309` |
| `CIS1010000000000Q` | Total compensation, all civilian, 3-month | SA | 3-month | `:298, 307-309` |
| `CIS2020000000000I` | Wages and salaries, private industry, index level (2005Q4 = 100 in BLS's NAICS series; I have not checked the base) | SA | index | `:62, 265` |
| `CIU2020000000710Q` | Wages and salaries, private industry, all workers, excluding incentive paid occupations, 3-month | **NSA** | 3-month | `ts_analysis.R:8` quotes the BLS title; `02_ECI_analysis.R:147` |
| `CIU2020000000510A` | Wages and salaries, private industry, union workers (labels in the source come from `subcell_text`), 12-month | NSA | 12-month | `:284-285` |
| `CIU2020000000520A` | same, nonunion workers | NSA | 12-month | `:284-285` |
| `CIU2150000000000A` | Health insurance, private industry, 12-month | NSA | 12-month | `03_healthcare.R:6-8, 72` |
| `CIU2020000000000A` | Wages and salaries, private industry, 12-month | NSA | 12-month | `03_healthcare.R:10, 71` |

Reading the IDs: `CIS` seasonally adjusted, `CIU` not adjusted; final letter `Q` 3-month change, `A` 12-month change, `I` index. BLS publishes seasonally adjusted data for wages and salaries and total compensation, private and civilian, which is why only those four are SA. The union and nonunion labels follow the source's titles ("Union wage growth rebounds to 4.3%, nonunion slips to 3.0%") and the subcell codes 51 and 52; I believe that pairing is right but could not confirm it, so the build must check it against `ci.subcell` or the BLS series-ID page once.

## 2. Recurring figures

All series are U.S. national. Price figures use headline CPI-U SA at the ECI quarter-end month. "Annualized by compounding" means `(1 + v/100)^4 - 1` applied to BLS's one-decimal 3-month change.

| Figure | Source script | Source output | Series IDs | Population | Denominator | Adj. | Horizon | Units | Weight | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| `eci-four-measures` | `02_ECI_analysis.R::draw_toplines_graphic_quick` `:296-331` (called `0_ECI_monthly_analysis.R:48`) | `graphics/four_bars.png` | `CIS2020000000000Q`, `CIS1020000000000Q`, `CIS2010000000000Q`, `CIS1010000000000Q` | Private-industry wages; civilian wages; private total compensation; civilian total compensation | n/a (index growth) | SA | 3-month change, annualized by compounding; from 2019Q1 | percent, annualized | none | **MIGRATED** |
| `eci-long-history` | `::draw_long_eci_graphic` `:110-145` (called `:19-22`) | `graphics/ECI_long.png` | `CIS2020000000000Q`; frozen `data/eci_long.csv` | Private-industry wages, SIC 1980 to 2005, NAICS from the series start | n/a | SA (NAICS series); SIC file as published | 3-month change, annualized by compounding; full history | percent, annualized | none | **MIGRATED** (needs the frozen file) |
| `eci-incentive-sa` | `::seasonal_adjustment`, `::draw_eci_SA_series` `:147-191` (called `:25-28`) | `graphics/ECI_incentive_SA.png` | `CIU2020000000710Q` (NSA in, SA by X-13 in the script) | Private wages excluding incentive paid occupations | n/a | NSA input, SA output computed here | 3-month change, annualized by compounding; from 2018; dashed line 2018-19 average | percent, annualized | none | **MIGRATED** (highest parity risk; build and check last) |
| `eci-wages-vs-cpi-quarterly` | `::eci_versus_inflation_graph` `:231-255` (called `:31-33`) | `graphics/eci_difference.png` | `CIS2020000000000Q`; `CUSR0000SA0` | Private wages against headline CPI-U | n/a | SA | 3-month, annualized, both; from 2018 | percent, annualized | none | **MIGRATED** (two lines; the shaded gap is dropped, see note) |
| `eci-wages-vs-cpi-yoy` | `::compare_cpi_eci` `:259-277` (called `:56-58`) | `graphics/eci_cpi_yoy.png` | `CIS2020000000000I`; `CUSR0000SA0` | Private wages against headline CPI-U | n/a | SA | 4-quarter and 12-month change; full ECI history | percent | none | **MIGRATED** (same note) |
| `eci-union-yoy` | `::draw_union` `:282-291` (called `:51-53`) | `graphics/ECI_union_YoY.png` | `CIU2020000000510A`, `CIU2020000000520A` | Private wages, union and nonunion workers | n/a | NSA | 12-month change; full history | percent | none | **MIGRATED** (check the label pairing) |
| `eci-health-vs-wages` | `03_healthcare.R:60-72, 395-402` (`draw_health_vs_wages`) | `graphics/health_1_vs_wages.png`, `health_1b_vs_wages_recent.png` | `CIU2150000000000A`, `CIU2020000000000A` | Private industry: health insurance costs against wages and salaries | n/a | NSA | 12-month change; two windows: from 2002 and from 2018 | percent | none | **MIGRATED** (new this quarter; one chart, two windows) |
| `eci-unrate-cross` | `::draw_eci_unemployment` `:53-105` (called `:36-44`) | `graphics/unrate_versus_eci.png` | `CIS2020000000000I`, `LNS14000000`; frozen `data/sic_eci_yoy_long.csv` | Change in private wage growth against unemployment rate, 1976 on | n/a | SA | change in 12-month growth over four quarters | percent | none | **HELD**: scatter plus regression line; also needs `LNS14000000` |
| `eci-health-share` and the ECEC health charts | `03_healthcare.R` (`health_2`, `health_3`, `health_3b`, `health_3c`, `health_extra_*`) | `graphics/health_*.png` | ECEC `CMU2010000000000D`, `CMU2020000000000D`, `CMU2030000000000D`, `CMU2150000000000D` plus the ECI 12-month series | Private industry cost shares and approximate contributions | ECEC total compensation | NSA | quarterly levels and shares | share, pp | ECEC share of total compensation, lagged four quarters | **HELD**: a second BLS survey released a quarter earlier than ECI, and the contributions are the source's own approximation |

## 3. Transformations, as the source computes them

### eci-four-measures

```r
# 02_ECI_analysis.R:298-315
toplines <- c("CIS1010000000000Q", "CIS1020000000000Q", "CIS2010000000000Q", "CIS2020000000000Q")
eci %>% filter(series_id %in% toplines) %>%
  # Key on series_id, not series_title: BLS has reworded the titles before and a text match silently returns all NA.
  mutate(typeF = factor(series_id, levels = c("CIS2020000000000Q", "CIS1020000000000Q", "CIS2010000000000Q", "CIS1010000000000Q"),
    labels = c("Wages and salaries for Private industry workers", "Wages and salaries for All Civilian workers",
               "Total compensation for Private industry workers", "Total compensation for All Civilian workers"))) %>%
  filter(date >= "2019-01-01") %>%
  mutate(value = (1 + value / 100)^4 - 1) %>% mutate(num_label = round(100 * value, 1)) %>%
  mutate(num_label2 = ifelse(date >= "2021-09-01", num_label, NA))
```

Four column panels, shared fill colours per panel, from 2019Q1, value labels from 2021Q3. The subtitle ("Wages, private workers, 3 month percent change annualized.", `:321`) describes only one of the four panels.

### eci-long-history

```r
# 02_ECI_analysis.R:43-50   (frozen SIC history; file dates are the month AFTER quarter end)
eci_long <- read_csv(location) %>% filter(type == "ECI Wage Growth (SIC)") %>% mutate(date = date %m-% months(1))
# :111-119
eci_long <- eci %>% filter(series_id == "CIS2020000000000Q") %>% select(date, value) %>% mutate(type = "ECI Wage Growth (NAICS)") %>%
  rbind(eci_long) %>% group_by(type) %>% mutate(value = (1 + value / 100)^4 - 1) %>% ungroup() %>% arrange(date)
# :123, :127
final_value = eci_long[which.max(eci_long$date),2]
... mutate(last_value = value[date == max(date)]) ...   # dashed horizontal line at the latest NAICS value
```

Two lines (SIC green, NAICS navy) and a dashed coral line at the latest value, annualized by compounding. The SIC file runs 1980Q1 to 2005Q3 and the NAICS series starts earlier than the end of the SIC file, so both are drawn over the overlap; where the NAICS series begins I could not check without the data. File dates: first row `1980-04-01` value 2.4 becomes `1980-03-01` (1980 Q1), last row `2005-10-01` value 0.7 becomes `2005-09-01` (2005 Q3). Fixture for the frozen part: 1980Q1 2.4% to 9.95% annualized; 2005Q3 0.7% to 2.83%.

### eci-incentive-sa

```r
# 02_ECI_analysis.R:147-155
incentive_pay <- eci %>% filter(series_id == ts_series_id)                     # CIU2020000000710Q
incentive_pay_ts <- ts(incentive_pay$value, start = c(min(incentive_pay$year), 2), frequency = 4)
m <- seas(incentive_pay_ts); incentive_pay_SA <- final(m)
incentive_pay_ts <- data.frame(value = as.matrix(incentive_pay_SA), date = as.Date(as.yearmon(time(incentive_pay_SA))), ...)
incentive_pay_ts$date <- incentive_pay_ts$date %m-% months(1)
# :165-168
mutate(value = (1 + value / 100)^4 - 1) %>% filter(date > "2018-01-01") %>% mutate(num_label2 = ifelse(date >= "2021-09-01", num_label, NA))
# :170-176
ip_line <- incentive_pay_ts %>% filter(year(date)>=2018 & year(date) <=2019) %>% select(date, value) %>%
  mutate(ip_line = cumprod(1+value/100), ip_lineA = ip_line^(0.5)-1) %>% filter(date == max(date)) %>% pull(ip_lineA)
```

The seasonal factors come from running X-13ARIMA-SEATS through `seasonal::seas()` with defaults on the NSA 3-month changes, then annualizing the adjusted series. The dashed line is the geometric average annual growth over the 2018 and 2019 SA quarters (cumulative product of the eight quarterly changes, to the power 0.5).

**Dating hazard (verify first).** The date arithmetic works only if the series' first observation is a first-quarter value: `ts(..., start = c(first_year, 2))` labels the first row as Q2, `as.yearmon(time())` returns the first month of that quarter, and the `-1 month` shift then lands on the previous quarter-end. If the series actually begins in Q1 of `min(year)` the dates come out right (the first row is mislabelled Q2 and the shift undoes it); if it begins in any other quarter the whole chart is one or more quarters off, and the 2018 and 2019 window would not hold eight quarters. I could not check without the data; the build must derive each SA date from the raw row's own date, not from `ts` arithmetic, and the first refresh must compare the two. The `ts` also assumes the rows are sorted and contiguous. Separately: X-13 re-estimates the factors on the whole series every quarter, so past SA values change every run, and the result depends on the `seasonal` and `x13binary` versions, which the manifest should record. A hold on this chart until that is checked would be defensible; I list it as migrated because it is the "Fed's favorite measure" chart Mike leads with.

### eci-wages-vs-cpi-quarterly

```r
# 02_ECI_analysis.R:233-235
cpi <- prep_BLS_data("CUSR0000SA0", start_year = 2016) %>% mutate(cpi = (value/lag(value,3))^4-1) %>% select(date, cpi)
# :240-247
wages <- eci %>% filter(series_id == "CIS2020000000000Q") %>% select(date, value) %>% mutate(wages = (1+value/100)^4-1) %>% select(date, wages)
wages %>% left_join(cpi, by="date") %>% filter(year(date) > 2017) %>% draw_real_wage_ribbon(...)
```

`prep_BLS_data` fills every month between the first and last observation (`bls_api.R:42`), with NA for October 2025, so the lag is a calendar lag. The 3-month CPI change is taken on the monthly series and joined at the ECI quarter-end month (Mar, Jun, Sep, Dec). The 2025 gap is not a quarter-end month and the three months before December 2025 are September to December, so the quarterly chart is unaffected. `draw_real_wage_ribbon` (`:199-226`) draws both lines and shades the gap (`ggh4x::stat_difference`) green where wages exceed CPI and red where CPI exceeds wages. The renderer has `bands` for x ranges but nothing for the area between two lines. My recommendation is two lines and no shading, disclosed; if Mike regards the shaded gap as the point of the chart, hold it instead.

Fixture for the CPI side (computed by me from `collections/cpi/data/runs/run-20261110T133246Z-19a4/cpi_weighted.csv.gz`, series `CUSR0000SA0`; index Sep 2026 336.298, Jun 2026 332.568, Sep 2025 324.245, Oct 2025 missing):

| Quarter-end | 3-month, annualized | 12-month |
|---|---|---|
| 2026-09 | 4.5623% | 3.7173% |
| 2026-06 | 2.7837% | 3.4635% |
| 2026-03 | 5.3324% | 3.2860% |
| 2025-12 | 2.2215% | 2.6533% |
| 2025-09 | 3.5429% | 3.0226% |

The source's title says "Inflation Outran ECI Wages in Q3 2026": that needs private wages (3-month, annualized) below 4.56%. No saved SA value exists to confirm.

### eci-wages-vs-cpi-yoy

```r
# 02_ECI_analysis.R:260-269
cpi <- prep_BLS_data("CUSR0000SA0", start_year = 1999) %>% mutate(cpi = value/lag(value, 12) - 1) %>% select(date, cpi)
eci %>% filter(series_id == "CIS2020000000000I") %>% arrange(date) %>% select(date, wages = value) %>%
  mutate(wages = wages / lag(wages, 4) - 1) %>% left_join(cpi, by = "date")
```

Wages are the 4-quarter change in the SA index (unrounded index), CPI is the 12-month change at the quarter-end month. This chart uses the index; the NSA 12-month series `CIU2020000000000A` (used by the health chart) is BLS's own and differs slightly in revisions and seasonal treatment. Fixtures: CPI as in the table. Private wages 12-month NSA (saved, from `datawrapper/fig1_health_vs_wages_2002.csv`): 2025Q2 3.5, Q3 3.6, Q4 3.3, 2026Q1 3.4, Q2 3.1, Q3 3.1 percent. Q3 2026: CPI 3.72% against wages about 3.1%, consistent with the source title "This is the Story of a Cost-Push Shock Playing Out" only in the sense that wages are below prices; "cost-push shock" is an interpretation the series cannot establish.

### eci-union-yoy

```r
# 02_ECI_analysis.R:284-290
eci %>% filter(series_id %in% c("CIU2020000000510A", "CIU2020000000520A")) %>% mutate(value = value/100) %>%
  ggplot(aes(date, value)) + geom_line(linewidth=1.2, color="#2D779C") + facet_wrap(~subcell_text) + ...
  scale_x_date(date_labels = "%b %y") ... caption=eci_caption("BLS, ECI, not seasonally adjusted")
```

Two line panels, 12-month percent change, NSA, all available history. `subcell_text` is the BLS label from `ci.subcell`; with the API route it must come from `config.yml`. The source title claims "Union Wage Growth Rebounds to 4.3%, Nonunion Slips to 3.0%" for Q3 2026; no saved values, so unconfirmed. Note union and nonunion 12-month changes are volatile for small samples and are labelled NSA.

### eci-health-vs-wages

```r
# 03_healthcare.R:60-72
eci_series <- function(id, name) { eci %>% filter(series_id == id) %>% transmute(date, !!name := value / 100) }
yoy <- reduce(list(eci_series("CIU2010000000000A", "comp"), eci_series("CIU2020000000000A", "wages"),
                   eci_series("CIU2030000000000A", "benefits"), eci_series("CIU2150000000000A", "health")), left_join, by = "date") %>% arrange(date)
# :395-402
draw_health_vs_wages(yoy, 2002, "Health Insurance Costs Are Growing at Twice the Pace of Wages", events = TRUE)
draw_health_vs_wages(yoy, 2018, "Health Insurance Costs Have Pulled Away From Wages Since 2025", every = 1)
```

Two lines (health insurance coral, wages navy), 12-month change, private industry, NSA, with end-of-line labels and a shaded gap (dropped here for the same reason) and two vertical markers (`2025-03-01`, ACA signing `2010-03-23`) in the 2002 version. The ECI is an index of employer cost per hour, so this is cost growth, not dollars; health insurance appears only as a 12-month change.

Fixture (saved in `datawrapper/fig1_health_vs_wages_2002.csv` and `fig1b_health_vs_wages_2018.csv`, percent, one decimal as BLS publishes): health insurance / wages and salaries: 2002Q1 10.5 / 3.5, 2002Q2 11.4 / 3.6; 2025Q2 5.8 / 3.5, 2025Q3 6.1 / 3.6, 2025Q4 6.4 / 3.3, 2026Q1 5.7 / 3.4, 2026Q2 6.0 / 3.1, **2026Q3 6.4 / 3.1**. The same values appear in `data/health_insurance_contributions_20261030.csv` (`health`, `wages` columns) with total compensation (`comp`, `CIU2010000000000A`) 2026Q1 3.4, Q2 3.3, Q3 3.4 and benefits (`CIU2030000000000A`) 3.6, 3.8, 3.9, all as fractions. The blog's "twice the pace" holds only roughly: the ratio of health insurance to wages growth is 2.06 in 2026Q3 and 1.66 to 1.94 in the five quarters before it (5.8/3.5, 6.1/3.6, 6.4/3.3, 5.7/3.4, 6.0/3.1), so a title should say "about twice".

### eci-unrate-cross (held)

```r
# 02_ECI_analysis.R:60-79
eci_full <- eci %>% filter(series_id == "CIS2020000000000I") %>% select(date, value) %>%
  mutate(value = (value/lag(value,quarter_lag)-1)) %>% na.omit() %>% rbind(eci_long) %>% arrange(date)   # eci_long: SIC 12-month, date < "2002-03-01", /100
unrate <- prep_BLS_data("LNS14000000", start_year = 1976) %>% transmute(date, unrate = value/100)
... mutate(eci_wagesP = eci_wages - lag(eci_wages, quarter_lag), unrateP = unrate - lag(unrate, quarter_lag), ...)
lm_model <- lm(eci_wagesP ~ unrate, data = eci_full_graphic)
```

Scatter of the four-quarter change in 12-month wage growth against the unemployment rate in the same quarter-end month, 1976 to 2026, last 12 months highlighted, with an OLS line. Held: no scatter type. Requires stitching the SIC history to the NAICS series without a gap or overlap at 2002Q1 (the join is `rbind` on `date < "2002-03-01"` and `na.omit()`), which I could not verify without the data. `unrateP` is computed and not used by the regression. The source title is "This is clearly not a demand shock, and more like a supply one"; a scatter against the unemployment rate does not distinguish supply from demand.

### Flagged notes (recorded, not changed; these are Mike's calls)

1. **Dating of the SA incentive-pay chart** (above). The most important check on the first refresh.
2. **`eci-four-measures` subtitle** names only private wages. The ECI also publishes more detail; the chart title and caption should describe what is plotted (four measures).
3. **Two frozen history files with different date conventions.** `data/eci_long.csv` stores the month after quarter-end and is shifted back one month in code; `data/sic_eci_yoy_long.csv` already stores quarter-end months and is not shifted. A single date-handling rule would break one of them.
4. **Compounding BLS's one-decimal rates.** Annualizing `v/100` with `^4` on a number rounded to 0.1 means a 0.8 and a 0.9 quarter give 3.2% and 3.6% annualized. The quarter-to-quarter noise in the annualized bars is rounding as well as signal.
5. **Hard-coded baselines**: 2018 to 2019 for the incentive-pay line, `date >= "2019-01-01"` for the four panels, `date >= "2021-09-01"` for labels, `year(date) > 2017` for the wage-CPI charts, ACA and 2025Q1 marker dates in the health chart.
6. **Titles are interpretive and typed per quarter.** "Fed's Favorite Measure Holds at 3.2%" ("Fed's favorite" is not a BLS term and the 3.2 is unverified), "Nominal Wages in Line With Late 1990s Values", "This is clearly not a demand shock, and more like a supply one", "This is the Story of a Cost-Push Shock Playing Out", "Union Wage Growth Rebounds to 4.3%, Nonunion Slips to 3.0%". The collection needs neutral titles.
7. **Real wages here are ECI wages and salaries over CPI-U**, not total compensation, and the CPI is headline. A reader can take "real wages" to mean take-home or average hourly earnings; the ECI holds job mix and hours constant.
8. **`draw_chart` (`:333-385`) builds a table of wage measures including `CES0500000003` and is never called**; leave it out.
9. **Q05 (annual) rows** carry `date = NA`; every figure selects by series ID and a date, so they never plot, but a build that checks "no missing dates" must exclude them.

## 4. Not recurring: kept out of the build

| Source | What it is | Why it stays out |
|---|---|---|
| `scripts/03_healthcare.R` ECEC charts (`health_2_share_vs_growth`, `health_3_levels`, `health_3b_share_only`, `health_3c_share_low_labeled`, `health_extra_four_series`, `health_extra_contribution`, `health_extra_cumulative`) | Health share of compensation and approximate contributions to compensation growth | ECEC is a second survey and lags ECI a quarter; the contribution method is the source's own approximation (header comment `:14-23`) |
| `datawrapper/`, `blog_post.md`, `memo/`, `scripts/build_healthcare_memo.py`, `fact-checked.pdf` | Blog and Datawrapper outputs for the October 30 post | Not charts from this pipeline |
| `eci_versus_cpi.R` | Earlier version of the wages-against-CPI chart (same output filename, `eci_difference.png`) | Superseded; the same chart now comes from `eci_versus_inflation_graph` in `02_ECI_analysis.R` |
| `scripts/toplines.R` | Earlier version of the four-measure panels ("Roosevelt Institute" caption, `toplines.png` Dec 2025) | Superseded by `four_bars` |
| `comparison_2023_2024.R` | Scratch comparing ECI with CPI, with a hard-coded 2025 value (`0.009`) and the `CIS2020000000000Q` API pull | One-off; FRED `CPIAUCSL` |
| `ts_analysis.R`, `notepad.R`, `Old ECI update/` | 2022 to 2025 notepads, older plotting code, older ECI update | Exploratory or superseded; `notepad.R` and `ts_analysis.R` also hard-code `start = c(min(year), 2)` |
| `graphics/pce_compare.png` (Oct 30 09:26) | A PCE comparison image | No script in the repo writes it; origin unknown |
| `scripts/01_load_ECI_data.R` | Hand-rolled loader (hard-coded email) | Replaced by `getBLSFiles` |

## 5. Library sections, order and tier

Proposed `library.sections` (keys quoted):

- `'01'`: Wage growth
- `'02'`: Wages and inflation
- `'03'`: Union and nonunion
- `'04'`: Health insurance
- `'05'`: Wages and unemployment

| seq | Chart | Section | Tier | Status |
|---|---|---|---|---|
| 1 | `eci-four-measures` | '01' | core | migrated |
| 2 | `eci-incentive-sa` | '01' | core | migrated |
| 3 | `eci-long-history` | '01' | core | migrated |
| 4 | `eci-wages-vs-cpi-quarterly` | '02' | core | migrated |
| 5 | `eci-wages-vs-cpi-yoy` | '02' | reserve | migrated |
| 6 | `eci-union-yoy` | '03' | reserve | migrated |
| 7 | `eci-health-vs-wages` | '04' | reserve | migrated |
| 8 | `eci-health-share` | '04' | archive | held |
| 9 | `eci-unrate-cross` | '05' | reserve | held |

Seven charts build now. Renderer fit: four-measures is `column` facets (one series per panel); long history, wage-vs-CPI and health are `line` with `ref_lines` or two series; union is `line` facets; the incentive-pay chart is `column` with one `ref_lines` entry. The shaded gap, the scatter and the ECEC bars with approximate contributions are not available.

## 6. Data gaps, revisions and quarterly dating

**Missing quarters.** I found none: there are no known gaps in the ECI itself (the Q3 2025 release was late, but the data were published; I cannot confirm every quarter is present without the data, so the build must check that each pinned series has consecutive quarters, stepping by three months). **The October 2025 gap does not touch these charts**: CPI and unemployment are used only at Mar, Jun, Sep and Dec, and a 3-month CPI change ending in December 2025 starts in September. `bls_api.R` still fills the missing month with NA so the lags stay calendar lags.

**Revisions.** The NSA ECI series are not revised after publication, as I understand BLS practice, and I did not verify that from BLS documentation. The seasonally adjusted series (`CIS...`) are re-estimated annually, with the usual window of about five years; I recall this happening with the first-quarter release but am not certain of the quarter, so confirm. Our own X-13 adjustment of `CIU2020000000710Q` re-estimates the factors and therefore revises its whole history on every refresh. CPI-U SA is revised each February for five years. History in every chart can therefore change between runs, and `eci-incentive-sa` can change at any quarter.

**Anything in the source that breaks under a quarter-end `YYYY-MM` key:**

1. **The `ts` arithmetic in `seasonal_adjustment`** (above): the one real hazard.
2. **Date-by-month joins.** Wage-CPI charts join a quarterly frame to a monthly CPI on `date`; with quarter-end dating it matches the right month, but any date that is not a quarter-end month (for example a CPI frame built from the first month of the quarter) silently produces NA. The refresh should assert that every ECI date finds a CPI value.
3. **Positional lags** (`lag(value, 4)`, `:263, 268`): need consecutive quarters and a sort by date; the long-history `rbind` of SIC and NAICS must be contiguous.
4. **Labels and tooltips are months.** The renderer prints "Sep 2026" for 2026 Q3 (`renderer.js:38, 89`); every date-bearing ECI chart is affected, as are the source's own `%b\n%Y` axes. Same decision as GDP: add a quarter format to the renderer or state it in the caption.
5. **`%m-% months(1)` shifts** in both history loaders and the SA function assume specific file date conventions; do not generalize them.
6. **Hard-coded dates** (section 3, flag 5) will not roll forward.
7. The ECI has one release per quarter and no later estimates, so unlike GDP there is no key collision between releases.

## 7. Open questions for Mike

1. Real wages: headline CPI-U is the only deflator used. Is that deliberate, or do you want PCE price or average hourly earnings alongside? (A second series would complicate the offline build.)
2. The shaded gap between wages and CPI: drop it (two lines only) or hold both wage-versus-CPI charts until the renderer can draw a band between lines?
3. `eci-incentive-sa`: migrate with the dating check, or hold until you have confirmed the first observation's quarter? And is the X-13 default specification the one you intend?
4. Are the health insurance charts a standing quarterly figure or a one-off for the October 30 post? (I listed `eci-health-vs-wages` as reserve.)
5. May the ECI refresh use the BLS API with `BLS_KEY` instead of the flat files and a contact address?
6. Confirm union (`...510A`) and nonunion (`...520A`) labelling.
7. Do you want the SIC history (1976 to 2005) in the quarterly long-history chart as is, given it is a different industry classification from NAICS, and given it overlaps NAICS between 2002 and 2005?
