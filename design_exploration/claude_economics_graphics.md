# Dashboard graphics shortlist (Claude, Sonnet 5.5)

Prepared 2026-11-03. Independent of the Codex list. Nothing in `Documents/GitHub` or `Documents/command_line_AI_projects` was modified.

**What I did and did not verify.** I listed directories, read the README/CLAUDE.md files, and read the headers and series IDs of the key scripts. I did **not** run any script, render anything, or check that any API pull still works today. "Ready" below means the script and output exist and the header describes what I claim. Anything marked *unverified* I inferred from file names only.

Path shorthand:
- `G` = `/Users/mtkonczal/Documents/GitHub`
- `C` = `/Users/mtkonczal/Documents/command_line_AI_projects`

Already on the homepage (excluded, but see overlap notes): unemployment rate to an extra digit, supercore PCE YoY, vacancies per unemployed, total private payroll diffusion index, women's share of job gains, health care share of job gains, nonfarm business labor share, Taylor rule vs fed funds.

---

## A. Master table (ranked by my view of insight per unit of automation effort)

Frequency key: M = monthly, Q = quarterly, A = annual, BW = biweekly. Difficulty: E/M/H. Readiness: **Ready** (script + output exist), **Adapt** (exists but hardcoded dates, one-off, or paths need work), **Idea** (assembled from pieces).

| # | Graphic | What it shows and why it is interesting | Source | Freq / timing | Where it lives | Diff. | Readiness |
|---|---|---|---|---|---|---|---|
| 1 | Young college-grad unemployment gap vs. prediction | Log-log fit of the NY Fed college/non-college rate on overall unemployment (trained to 2019), projected forward; the gap is the "AI-era" excess. Not on any statistical site. | NY Fed college labor market series plus IPUMS CPS basic monthly | M (CPS), NY Fed lags (data ended June 2026 as of the Oct 23 refresh) | `C/ongoing_young_unrate_college/blog_post/graphics/Graphic_3a..3c_*.png`; code `C/ongoing_young_unrate_college/update_2026_09/01_recent_grads_vs_predicted.R`, `18_refresh_extract.R`, `24_run_september_refresh.py` | M | Ready (refresh runner exists) |
| 2 | Age x year heatmap of unemployment vs. trend | Deviation of unemployment by single age from the 1992-2019 relationship; zoom on ages 20-40, 2015 on. Shows where in the age distribution the pain is. | IPUMS CPS basic monthly | M | `C/ongoing_young_unrate_college/blog_post/graphics/Graphic_5_*.png`, `Graphic_6_*.png`; `update_2026_09/03_age_residuals.R`; `01_big_graphic_YoY.R` | M | Ready |
| 3 | Labor market Markov matrix, today vs. 2019 | The nine transition probabilities (E/U/N) from published gross flows. Shows hiring and exit probabilities directly, not stocks. | BLS CPS gross flows `LNS17100000, LNS17400000, LNS17600000, LNS17900000` and related, via BLS API | M, jobs day | `G/BLS-CPS-Jobs-Numbers/10e_markov_matrix.R`; graphics `10e_1_matrix_heatmap.png`, `10e_2_matrix_history.png` | E | Ready |
| 4 | Hire/fire counterfactual: what unemployment would be at 2019 flow rates | Decomposes the unemployment rate change into inflow (job loss, entry) vs. outflow (job finding) changes. | Same CPS flows | M | `G/BLS-CPS-Jobs-Numbers/10b_flows_deep_dive.R`, `10c_flows_bathtub.R`; `10b_6_counterfactual.png`, `10b_5_hire_fire.png` | E | Ready |
| 5 | Industry job-growth deceleration | 3-month annualized growth now minus a baseline, for 30 CES industries; flags industries shedding jobs over the quarter. Shows breadth of a slowdown. | BLS CES (flat files / API) | M, jobs day | `C/ces_and_ai/02_build_industry_slowdowns.R`; `data/industry_slowdown_metrics_2026-09-20.csv`; report `03_report_industry_slowdowns.qmd` | E | Adapt (baseline fixed at Dec 2025 in code; make it rolling or a user choice) |
| 6 | Cyclical industries vs. diffusion | Which of the ~250 CES diffusion-index industries co-move with the unemployment rate, and whether those are the ones now slowing. | CES diffusion industries (`tidyusmacro` data `cesDiffusionIndex`), CES | M | `G/BLS-CPS-Jobs-Numbers/13_cyclical_industries.R`; `13_cyclical_industries.png`; `G/tidyusmacro/R/data-cesDiffusionIndex.R` | M | Ready |
| 7 | Wage-growth dispersion across industries | Spread of average hourly earnings growth across ~250 detailed industries: compressing or pulling apart. | CES AHE (data_type 3), SA | M | `G/BLS-CPS-Jobs-Numbers/14_wage_dispersion.R`; `14_wage_dispersion.png` | E | Ready |
| 8 | Unemployment duration, median and mean weeks, long-term share | Stress signal that moves before the headline rate in some cycles. | CPS `LNS13008276, LNS13008275, LNS13025703, LNS13008636` | M | `G/BLS-CPS-Jobs-Numbers/11_unemployment_durations.R`; `scripts/labor_factoid_screen.R`; `11_durations.png` | E | Ready |
| 9 | Where the unemployment increase sits | Contribution to the change in the rate by age, education, race, gender groups. Avoids the headline. | CPS `LNS14000xxx` family | M | `G/BLS-CPS-Jobs-Numbers/12_where_unrate_increased.R`; `12_where_unrate_increased.png` | E | Ready |
| 10 | Share of CPI categories above 3% annualized, plus ridgeline of the distribution | Breadth of inflation, trimmed distribution. Counts categories, not an aggregate. | BLS CPI flat files (`getBLSFiles("cpi")`) plus weights in `G/BLS-CPI-Inflation-Analysis/weights/` | M, CPI day | `G/BLS-CPI-Inflation-Analysis/5_percent_3p_growth.R`, `distribution_trimmed.R`; `three_percent_growth_*.png`, `g5_ridgeline.png`; Shiny version `G/inflation_distribution/` | M | Ready |
| 11 | PCE inflation by category: 1/3/6/12-month heat table | The README calls it the most useful output of the PCE repo. Decomposes core into goods, housing, supercore pieces. | BEA NIPA flat files (no key) | M, PCE day | `G/BEA-PCE-Inflation-Analysis/4_inflation_chart.R`; `graphics/inflation_chart.png` | E | Ready |
| 12 | Market-based vs. imputed PCE services | Strips imputed prices (financial services, nonprofits) that the Fed cannot influence; shows the "real" services signal. | BEA NIPA | M | `G/BEA-PCE-Inflation-Analysis/7_market_based_services.R`, `99_market_versus_imputed.R`, `3_nhs_supercore.R` | E | Ready |
| 13 | Cyclical vs. acyclical PCE categories | Splits PCE into demand-sensitive categories (Shapiro-style) and others; tracks demand-driven inflation. | BEA NIPA | M | `G/BEA-PCE-Inflation-Analysis/6_shapiro_cyclical.R`; `graphics/cyclical_inflation.png` | M | Ready (category list is hardcoded in script) |
| 14 | Supply vs. demand decomposition of PCE inflation | Classifies categories by joint price and quantity moves, shows share of inflation from each. | BEA NIPA price and quantity tables | M | `G/BEA-PCE-Inflation-Analysis/22_supply_demand_changes.R`, `5_supply_demand_charts.R`, `supply_demand.R` | M | Adapt (several standalone variants; pick one, *method details unverified*) |
| 15 | Trimmed-mean/median PCE and CPI gap | Distance between headline and trimmed measures; shows whether tails or the middle drive inflation. | Dallas Fed trimmed PCE, Cleveland Fed median/trimmed CPI, plus BEA/BLS | M | `C/median_pce_inflation/monthly_trim_gap.qmd`, `getClevelandMedianCPI.R`, `G/tidyusmacro/R/getDallasTrimPCE.R` | M | Adapt (Dallas and Cleveland publish the base series themselves, so the value is in the gap and component view) |
| 16 | CPI vs. PCE housing and goods gap | Decomposes why CPI and PCE diverge (weights vs. measurement). | BLS CPI, BEA NIPA | M | `G/BLS-CPI-Inflation-Analysis/04_cpi_pce.R`; `cpi_versus_pce_housing.png`; `C/pce_cpi/`; `G/blogs_2026_08_pce_cpi/` | M | Ready |
| 17 | Tariff-exposed goods prices vs. other core goods | Index of categories most exposed to tariffs against the rest of core goods. | BLS CPI | M | `G/BLS-CPI-Inflation-Analysis/3_trump_tariffs.R`; `t1_trump_tariff_targets.png`, `core_goods_breakdown` (`g3_core_goods_breakdown.png`) | M | Adapt (category list defined at one date; document it) |
| 18 | ECI wages excluding incentive pay, SA, with union and non-union split | Cleaner wage signal than AHE; union split from ECI. | BLS ECI flat files via `getBLSFiles("eci")` | Q (end of month after quarter) | `G/BLS_ECI_Monthly_Numbers/0_ECI_monthly_analysis.R`; `ECI_incentive_SA.png`, `ECI_union_YoY_and_SA.png`, `Eci_real_SA.png` | M | Ready (folder name says "Monthly", series is quarterly) |
| 19 | ECI vs. unemployment rate and vs. 1990s nominal wage growth | Where nominal wage growth sits relative to slack and history. | BLS ECI long file `data/eci_long.csv` | Q | `G/BLS_ECI_Monthly_Numbers/` (`unrate_versus_eci.png`, `ECI_long.png`) | M | Ready |
| 20 | Health benefits share of ECI compensation growth | How much of compensation growth is employer health costs. | BLS ECI | Q | `G/BLS_ECI_Monthly_Numbers/health_*.png` and `0_ECI_monthly_analysis.R` | M | Ready |
| 21 | JOLTS quits and hires by industry, change from baseline | Industry detail on turnover; quits lead wage growth. | BLS JOLTS (`JTS...` series) | M | `G/BLS-JOLTS-Analysis/by_industry.R`; `graphics/jolts2_*_industry.png` | E | Ready |
| 22 | Quits rate vs. wage growth (wage Phillips curve with JOLTS) | Tests whether quits still predict ECI/AHE; has loess/nonlinear versions. | JOLTS plus ECI | M and Q | `G/BLS-JOLTS-Analysis/5_JOLTS_eci_analysis.R`, `2_v_wages.R`, `standalone_nonlinear_BCPC_openings_quits.R`; `jolts_PC_quits.png` | M | Adapt (several overlapping scripts; one hardcoded `setwd`) |
| 23 | Beveridge curve by state | State-level openings vs. unemployment with change since a base year. The national curve overlaps with the homepage V/U cell; the state version does not. | JOLTS state series plus LAUS | M | `G/BLS-JOLTS-Analysis/graphics/beveridge_by_state.png`, `beveridge_by_state_diff.png` (producing script not located; *unverified*) | M | Idea/Adapt |
| 24 | State Sahm-rule map or ranking | Number of states tripping the Sahm rule. | BLS LAUS state unemployment | M | `G/State-and-Local-Employment-Data/2_state_level_Sahm_Rule.R`; `graphics/sahm_state.png` | M | Adapt (header last updated 2023, reads old CPS site files) |
| 25 | Payroll revisions tracker | Cumulative first-print-to-latest revisions by vintage, plus benchmark. | BLS CES vintages | M | `G/BLS-CPS-Jobs-Numbers/98_revisions_estimate.R`, `99_download_jobs_revisions.py`, `G/tidyusmacro/R/getCESRevisions.R`; data `data/bls_ces_monthly_revisions.csv` | M | Ready |
| 26 | Tech and information sector employment vs. trend | Software, computing infrastructure, telecom employment against pre-2022 trend. | CES industries | M | `G/BLS-CPS-Jobs-Numbers/99_supply_demand_workers.R`, `information_sector_deep_dive.qmd`; `C/ces_and_ai/04_level_facet_infra_telecom.R` | E | Ready |
| 27 | Goods and blue-collar employment vs. log-linear projection | Departure of manufacturing and goods employment from its prior trend. | CES | M | `G/BLS-CPS-Jobs-Numbers/05_goods_loglines.R`; `G/tidyusmacro/R/logLinearProjection.R` | E | Ready |
| 28 | Share of firms using AI, by sector (BTOS) | Census firm survey, biweekly. Not on BLS or BEA. | Census BTOS public API (no key) | BW, roll up to M | `C/explore_AI_impact/btos/01_fetch_btos.R`, `02_build_btos.R`, `run_btos.R` | M | Ready (**question wording changed in Oct 2025; the series breaks, code quarantines it**) |
| 29 | BTOS AI use joined to JOLTS and QWI job flows by industry | Do AI-adopting industries show lower hires? | BTOS plus JOLTS plus QWI | M / Q | `C/explore_AI_impact/btos/03_jobs_join.R`, `run_jobs.R`, `crosswalk_btos_jolts.csv` | H | Adapt |
| 30 | Industry workforce age: young share and median age by industry | Share of workers ages 22-27 in selected career-entry industries, BA+ split. | IPUMS CPS basic monthly | M (pooled Jan-latest) | `C/ongoing_young_unrate_college/industry_age_2026_10_25/` (`03_analyze.R`, `05_distributions.R`) | M | Adapt (first-pass results, Oct 25) |
| 31 | Mothers of young children: employment and participation | Native-born women 25-54 with a child under 5. Childcare and labor supply signal. | IPUMS CPS | M | `C/ongoing_young_unrate_college/mothers_young_children/` (copied scripts reference `G/blogs_2026_09_deportations_any_native_benefit/R/`) | M | Adapt (copied scripts have path dependencies; small sample means noisy monthly) |
| 32 | Native-born vs. foreign-born employment and unemployment | Built from LNU levels, rates computed manually. | BLS CPS `LNU01073413, LNU03073413, LNU01073395, LNU03073395` | M | `G/BLS-CPS-Jobs-Numbers/08_immigration_unrate.R` | E | Ready |
| 33 | Non-citizen share of industry vs. 2025 job slowdown | 249 CES industries, ACS non-citizen worker share (static), job growth by quintile. | ACS PUMS (annual) plus CES (monthly) | M for CES, ACS static | `G/blogs_2026_04_noncitizens_by_industry/` (`01_read_acs_pums.R`, `02_crosswalk_acs_ces.R`, `03_update_ces_data.R`) and `G/blogs_2026_05_tracking_noncitizen_jobs/` | M | Ready (CES step reruns; ACS fixed) |
| 34 | Occupation vs. industry switching (matched CPS months) | Is switching rising, especially in LLM-exposed occupations. | IPUMS CPS basic monthly, matched panel | M | `C/AI_occupations_industry/` (`run_analysis.R`, `occupation_vs_industry_switching.qmd`) | H | Ready but heavy (matching and exposure crosswalk) |
| 35 | Unit labor costs vs. price deflator (profit vs. labor contribution to prices) | Quarterly decomposition from Productivity and Costs. | BLS Productivity and Costs (`getBLSFiles("productivity")`) | Q | `C/productivity_prices_labor_share/00_download_data.R`, `04_labor_share_drivers.R` (*contents beyond download script unverified*) | M | Adapt |
| 36 | Net labor share with proprietors' income allocated, sector shift-share | Alternative to the homepage nonfarm business labor share; 79-year history, within vs. between sector. | BEA NIPA flat files | Q | `C/labor_share/R/01_download_nipa.R` ... `05_figures.R`; `output/figures` | M | Ready |

### Annual or irregular series that shine (not monthly or quarterly)

| # | Graphic | Source | Freq | Where | Note |
|---|---|---|---|---|---|
| A1 | Completed fertility by age and birth cohort, 1976-2024 | CPS June Fertility Supplement via IPUMS | Biennial supplement | `C/fertility_tracker/` (React app, `update_data.R`); `G/mtkonczal.github.io/fertility-visualizer.html`, `completed_fertility.qmd` already published | Already on the site; keep as is. |
| A2 | Partial TFR by household income group (top 1% result) | ACS via IPUMS API (`IPUMS_API_KEY`) | Annual (ACS 1-year, September) | `C/top1_fertility_ipums/` (`R/04_acs_cells.R`, `10_charts.R`) | Strong. Microdata cannot be redistributed; ship the aggregate cells only. |
| A3 | Time use: dads' childcare, in-person socializing | ATUS | Annual (June) | `C/american_time_use_survey/replication/`, `build/make_data.py` | Good Derek Thompson-style graphics. |
| A4 | Wealth by race and age, long-run median real wages | SCF | Triennial (2025 wave replicated Oct 2026) | `C/scf/`, `C/scf_historical_analysis_prompt/`, `G/blogs_2026_10_three_kids_SCF/` | Next wave 2028; not for a live dashboard. |
| A5 | ACS rent burden and 20/80 income | Census ACS | Annual | `G/affordability_dashboard/` (`fetch_data.R`, `scripts/convert_annual.py`) | Already built for the affordability tracker. |

---

## B. Proposed dashboard sections

1. **Labor market flows and slack:** 3, 4, 8, 9, 24, 25
2. **Breadth and industry detail:** 5, 6, 7, 21, 26, 27
3. **Young workers and AI exposure (IPUMS CPS):** 1, 2, 30, 31, 34, 28, 29
4. **Immigration and labor supply:** 32, 33, 31
5. **Inflation breadth and composition:** 10, 11, 12, 13, 14, 15, 16, 17
6. **Wages and compensation:** 18, 19, 20, 22, 35
7. **Distribution of income and production:** 36, 35
8. **Annual extras:** A1 to A5

If forced to a first release of about 24, I would take: 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 15, 16, 18, 19, 21, 22, 25, 26, 28, 32, 36.

---

## C. Data pipeline view

| Source | Method | Key / credential | Graphics that share the pull |
|---|---|---|---|
| BLS CES (`ces.rds`, `getBLSFiles("ces")`) | Flat files via `tidyusmacro` | BLS contact email (name only) | 5, 6, 7, 26, 27, 33 (one pull, many graphics) |
| BLS CPS published (LNS/LNU series) | BLS API via `blsR` | `BLS_KEY` | 3, 4, 8, 9, 32 |
| BLS JOLTS | Flat files or API (`JTS...`) | `BLS_KEY` if API | 21, 22, 23 |
| BLS CPI | Flat files via `getBLSFiles("cpi")` | email | 10, 16, 17 |
| BLS ECI | Flat files | email | 18, 19, 20, 22 |
| BLS Productivity and Costs | Flat files | email | 35 |
| BEA NIPA | Public flat files, no key (`getNIPAFiles`) | none | 11, 12, 13, 14, 16, 36 |
| BLS LAUS state | Flat files or API | `BLS_KEY` | 23, 24 |
| Dallas / Cleveland Fed | Spreadsheets via `getDallasTrimPCE.R`, `getClevelandMedianCPI.R` | none | 15 |
| Census BTOS | Public API | none | 28, 29 |
| NY Fed college labor market | Downloaded file, saved JSON metadata in `update_2026_09/data/raw/` | none | 1 |
| IPUMS CPS basic monthly | IPUMS API, then local `.dta`/`.dat.gz` | `IPUMS_API_KEY` | 1, 2, 30, 31, 34 (one standing extract could feed all) |
| IPUMS ACS | IPUMS API | `IPUMS_API_KEY` | A2, 33 (static shares) |

Recommended architecture: one scheduled R job per source writes a small, datestamped CSV (the `macro_strip.csv` pattern already used on the site, with a `vintage` column). The dashboard page reads only those CSVs. IPUMS graphics are precomputed aggregates, never microdata.

---

## D. Caveats

- **IPUMS lag and extract management.** The Oct 23 refresh used extract 61 through September 2026, so CPS microdata lags the BLS release by a few weeks. Extract numbers are hardcoded across several scripts (`cps_00057` compatibility aliases). A standing extract and a single runner would be needed.
- **NY Fed college series ends June 2026** as of the last check, which limits graphic 1 unless rebuilt from IPUMS directly. The NY Fed series is already SA and 3-month smoothed; the SA re-run on the ratio is a design choice flagged in the project README.
- **Microdata cannot go on a public site.** Only aggregates. `cps.dat.gz` and `.dta` files are large (up to about 1 GB) and live outside the website repo.
- **Hardcoded dates and categories.** Graphic 5 baseline (Dec 2025), 13 (Shapiro list), 17 (tariff list). Each is an empirical definition, so changes must be flagged in the dashboard notes.
- **Stale or messy scripts.** `G/State-and-Local-Employment-Data` Sahm script dates from 2023. `G/BLS-JOLTS-Analysis/pc_jolts_analysis.R` has a hardcoded `setwd` to a different username path. PCE repo README itself calls the folder "a bit of a mess" with several overlapping supply-demand variants.
- **Series breaks.** BTOS AI question wording changed in Oct 2025; do not splice. CPS population controls are updated each January, which can shift levels (I did not check how the flows scripts handle this).
- **Overlap with the homepage.** Beveridge curve (national) and the headline diffusion index overlap with the existing strip cells; I have included only the state and industry versions.
- **Several graphics reproduce published series.** Dallas trimmed PCE, Cleveland median CPI, ECI components are on the source sites. The value added is the combination, so the dashboard labels should say what is calculated.
- **Small-sample noise.** Mothers of young children, young-worker industry shares, and narrow age cells are noisy monthly; use 3-month or 12-month pooling and show the uncertainty.
- **Dashboard runtime.** Several scripts source `scripts/graphic_scripts.R` and `tidyusmacro` from a local checkout; the website build would need either the package installed in CI or precomputed CSVs.

---

## E. What I searched and what I skipped

Searched: top-level listings of all 43 folders in `G` and all 63 in `C`; READMEs or CLAUDE.md for roughly 25 of them; script headers and series IDs for CPS, JOLTS, CPI, PCE, ECI, state data, `ces_and_ai`, young unemployment, BTOS, labor share, productivity, fertility, ATUS and SCF projects; the homepage `scripts/build_macro.R` header to identify the existing 8 measures.

Skipped or only skimmed: `G/stash` and `G/Python-Survey-of-Consumer-Finance` (thousands of code files, mostly vendored or archival), `G/Blog-Posts-Presentations-and-Testimony`, `G/cool_tiktok_graphics` (video production), `G/konczal_sister_games`, `G/weight_training`, `C/archive`, the `C/data` extract store, `C/frbus_python` (model code, not a monthly series), `C/tank_ai`, `C/NK_3eq_script`, `G/nk_model`, `C/powells_record_sacrifice_ratio` (static historical), event-prep and writing folders, `C/family_inflation_index` (complete, answer is "no measurable gap"; poor dashboard candidate), `C/missing_housing` (vacancy gap, not examined in detail), `C/LTC_affordability_data` (annual state data), `C/egg prices` and `C/chicken_egg` (one-off), `C/daily briefings`, `/Users/mtkonczal/sipp_raw` (not opened).
