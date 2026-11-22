# IPUMS script inventory

First pass, November 21, 2026. The tiers rank potential Working Questions coverage. A monthly tracker means an estimate for each available CPS month, refreshed when the IPUMS extract is available. The existing scripts were inspected for this inventory. Their estimates were not rerun.

## Obvious for the website to track monthly

1. **Young college unemployment and employment.** Start with the September 2026 refresh in `command_line_AI_projects/ongoing_young_unrate_college`. Extract 61 supports the graduate comparison, enrollment variants, employment-to-population series and age profiles. Keep the ages 22–25, BA-only, non-enrolled comparison distinct from broader graduate ages, BA+ definitions, twenty-somethings, age residuals and the NY Fed benchmark. The historical new-entrants scripts add college × gender and year-over-year versions, and the EIG code adds age-specific unemployment and ratios to the overall rate.
   - [Refresh extract](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/18_refresh_extract.R>), [collapse](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/20_collapse_refresh.py>), [September tables](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/21_september_tables.R>), [twenty-something graduates](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/15_twenty_something_graduates.R>), [age residuals](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/03_age_residuals.R>), [original college overview](</Users/mtkonczal/Documents/2025_12_new_entrants copy/03_college_overview.R>), [EIG age unemployment](</Users/mtkonczal/Documents/GitHub/EIG-ai-unemp-she-wrote/code/5.ur_by_age.py>).
2. **Mothers with young children in the labor force.** Lead with participation and show employment-to-population alongside it. The September refresh has a broad all-nativity under-six analysis, and the separate replication preserves the native-born ages 25–54 own-child-under-five specification and extends it with September extract 62. Track the denominators, the age and nativity comparison groups, and the rolling windows explicitly. There is also a 2015/2019/2024 childcare comparison in old R Projects.
   - [Broad refresh](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/update_2026_09/22_build_refresh_reports.py>), [replication and September extension](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/mothers_young_children/README.md>), [original parents comparison](</Users/mtkonczal/Documents/GitHub/blogs_2026_09_deportations_any_native_benefit/R/64_parents_childcare.R>), [rolling chart](</Users/mtkonczal/Documents/GitHub/blogs_2026_09_deportations_any_native_benefit/R/75_mothers_rolling_chart.R>), [older childcare script](</Users/mtkonczal/Documents/R Projects/ipums_dives/child_care.R>).
3. **Who is working by age.** There are two useful series. One is the employment-to-population rate at each age. The other is the age distribution *among workers*. The national age/labor-supply work has age profiles and an age-composition counterfactual. The October industry project has weighted age distributions, medians, ages 22–27 shares, and employment levels for all employed workers and BA+ workers. Its existing January–September pooled estimates give a baseline for the first edition. Detailed industry views can retain pooled windows and household-count screens.
   - [National age analysis](</Users/mtkonczal/Documents/GitHub/blogs_2026_04_noncitizens_by_industry/cps_age_labor_supply.qmd>), [national age microdata build](</Users/mtkonczal/Documents/GitHub/blogs_2026_04_noncitizens_by_industry/08_build_cps_age_micro.R>), [industry-age extract and methods](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/industry_age_2026_10_25/README.md>), [industry distributions](</Users/mtkonczal/Documents/command_line_AI_projects/ongoing_young_unrate_college/industry_age_2026_10_25/05_distributions.R>), [old age breakdown](</Users/mtkonczal/Documents/derek_investigation/09_age_breakdown.R>), [old industry/occupation age tabulation](</Users/mtkonczal/Documents/derek_investigation/industry_occ_age.R>).

## Medium

| Candidate | What exists and what would need review |
| --- | --- |
| **Young missing workers** | `young_missing_workers` has a downloader, data prep and a report. Compare its employment benchmark with the graduate refresh before putting the two series beside each other. |
| **Employment by nativity/citizenship and industry** | Two GitHub projects cover industry shares, employment and age. The September project extends to hours, flows, states, native construction, education and demographic contrasts. Broad descriptive aggregates could recur. Keep the exposure design and geographic analyses in the research tier. |
| **Wage distribution and real wage growth** | The September project has nominal and real monthly wage percentiles and a linked wage tracker. `AI_occupations_industry` has wages by occupation/industry. The minimum-wage project has CPS ORG median and bite. Review ORG weights, pay universe, deflation, top coding and rolling windows before a port. |
| **Telework and young workers** | `working_from_home_cps` and `young_college_working_from_home` cover telework wages and panels, actual telework, occupation-level remotability, and young workers. A simple descriptive rate by age and education is the strongest recurring candidate. Verify coverage and the valid-response denominator. The Tedeschi payroll-FTE comparison is a separate research result. |
| **Unemployment duration, hires and worker flows** | Old R Projects and the Derek investigations cover duration, hires, occupation switches, and subgroup unemployment. `u_e_transition.R` and the manufacturing scripts add matched transitions. Duration is the easiest recurring chart. Linked flows need an audit of matching, rotation groups and longitudinal weights. |
| **Women’s employment and participation more broadly** | The Girlboss and First Things copies contain a CPS downloader, figures and exploration. Reuse distinct historical or demographic breakdowns after checking overlap with the mothers tracker. |
| **Employment and switching by occupation, industry and AI exposure** | EIG replication, `AI_occupations_industry`, `explore_AI_impact`, and the old Derek work have panels, occupation/industry transitions and age bands. A small set of broad descriptive comparisons could recur. Keep detailed switching, exposure regressions and attribution claims with their research designs. |

## Suggested passover

| Project | Reason to keep it in the inventory |
| --- | --- |
| **Fertility and completed family size** | Several versions survive in old R Projects, Good Scripts, the blog archive, the personal site and `fertility_tracker`. `fertility_occupational` and `top1_fertility_ipums` add occupation, income, CPS June, ACS, Census and replicate-weight work. Strong candidates for occasional features tied to the underlying supplement or annual microdata. |
| **Time use, childcare, commuting, remote work and well-being** | The ATUS/AHTUS project has replication, many custom pulls, hypothesis-test rounds and a backup with its own WFH-commute pull. Revisit when the relevant surveys/modules refresh. Read the per-round results before treating an exploratory hypothesis as an established finding. |
| **One-off regressions and replications** | Retain the Tedeschi replication, Fairlie–Wu comparison, EIG regressions, AI occupational-exposure tests, and deportation/state exposure analysis with their original sample and identification choices. The recurring descriptive series above can be built from related inputs. |
| **Older single-use graphics and external replications** | Government remote work from the blog archive, the `Downloads/AI-Effects-main` replication and `Downloads/HOZ_Code` lottery replication are useful historical reference points. Authorship of downloaded projects was not established. |
| **Duplicate, partial and session-only work** | Keep the new-entrants backups, ATUS backup, Derek copies, generated loader and code found only in Git history in view. See the file index for exact locations. Start from the newest documented pipeline when several copies do the same job. |

## Extract storage and source

Future extract payloads, DDIs and retrieval manifests go in `collections/ipums/data/runs/<run-id>/`, covered by the repository's existing `/collections/*/data/runs/` ignore rule. Preserve the extract ID, sample months, variables and retrieval timestamp with the local vintage. For CPS charts, credit the CPS survey and IPUMS as the microdata distributor. No extract was submitted or downloaded for the blank edition.

## File index

Paths below are relative to the home directory. **Extract** indicates an acquisition entry point or helper. **Analysis** includes local readers, processing, charts, verification and source-linked notebooks. A downloader match can include a dry-run or a wrapper. Saved extracts and reports document past work but were not used to create site estimates.

The index contains **296 current script and notebook paths**, including **46 acquisition entry points or helpers** and intentional backup copies. It also records **17 paths that survive in Git history**. Downloaded third-party code is listed under Downloads.

### `Documents`

- **Analysis**
  `u_e_transition.R`

### `Documents/2025_12_new_entrants`

- **Analysis**
  `01_big_graphic_YoY.R`, `college_unrate_correlations.qmd`

### `Documents/2025_12_new_entrants copy`

- **Analysis**
  `01_create_unrate_files.R`, `01a_working_backup_create_unrate_files copy.R`, `02_big_graphic_YoY.R`, `03_college_overview.R`, `04_check_testing.R`,
  `99_create_unrate_files_backup.R`, `college_unrate_correlations.qmd`, `unrate_college_gender copy.R`

### `Documents/2025_12_new_entrants_backup`

- **Analysis**
  `01_create_unrate_files.R`, `01a_working_backup_create_unrate_files copy.R`, `02_big_graphic.R`, `02_big_graphic_YoY.R`, `99_create_unrate_files_backup.R`,
  `unrate_college_gender copy.R`

### `Documents/GitHub/Blog-Posts-Presentations-and-Testimony`

- **Analysis** in `blog_posts/2025/2025_05_government_remote_work/`
  `01_overall_graphic.R`
- **Analysis** in `blog_posts/2025/2025_12_fertility dive/`
  `fertility_investigation.qmd`
- **Analysis** in `blogs_2026/01_education_young_unrate/`
  `01_big_graphic_YoY.R`

### `Documents/GitHub/EIG-ai-unemp-she-wrote`

- **Extract** in `code/`
  `1.download_data.py`
- **Analysis** in `code/`
  `2.ai_emp.do`, `3.analysis_python.py`, `4.graphics.py`, `5.ur_by_age.py`, `6.ur_by_age_ratio_long.py`,
  `7.ur_young_regressions.R`

### `Documents/GitHub/blog_2026_04_girlboss_data`

- **Extract**
  `02_pull_cps_data.py`
- **Analysis**
  `03_figures.qmd`, `05_cps_exploration.qmd`

### `Documents/GitHub/blogs_2026_04_noncitizens_by_industry`

- **Extract**
  `00_pull_cps.R`
- **Analysis**
  `01_cps_setup.R`, `07_fetch_cps_age_bls.R`, `08_build_cps_age_micro.R`, `cps_age_labor_supply.qmd`

### `Documents/GitHub/blogs_2026_09_deportations_any_native_benefit`

- **Extract** in `R/`
  `00_submit_extract.R`, `00b_wait_download.R`, `00c_submit_earnings.R`, `00d_wait_earn.R`
- **Analysis** in `R/`
  `01_load_cps_micro.R`, `02_build_exposure.R`, `04_dose_response.R`, `04b_rolling_dose.R`, `05_wages.R`,
  `05b_load_earnings.R`, `06_flows.R`, `07_hours.R`, `08_geography.R`, `09_citizens.R`,
  `21_charts_micro.R`, `30_build_report.R`, `40_batch2_micro.R`, `41_batch2_wages.R`, `43_batch2_men_citizens.R`,
  `47_charts_batch2.R`, `48_build_report_batch2.R`, `53_build_report_state.R`, `55_state_cps_panel.R`, `56_state_hypothesis_scan.R`,
  `57_state_hypothesis_chart.R`, `57b_state_construction_chart.R`, `57c_state_hypothesis_chart_p05.R`, `57d_state_trend_break.R`, `57e_state_wage_trend_break.R`,
  `58_blog_post_charts.R`, `59_monthly_yoy_charts.R`, `60_bls_official_monthly.R`, `61_naturalized_caveat_chart.R`, `62_industry_wage_exposure.R`,
  `63_women_childcare.R`, `64_parents_childcare.R`, `65_education_monthly.R`, `66_nominal_wage_percentiles.R`, `67_nominal_wage_percentiles_monthly.R`,
  `67b_real_wage_percentiles_monthly.R`, `68_construction_native_emp.R`, `69_state_first_stage.R`, `70_state_arrests_native_emp.R`, `71_state_exposure_native_design.R`,
  `72_linked_wage_tracker.R`, `73_men_age_adjusted.R`, `74_mothers_chart.R`, `75_mothers_rolling_chart.R`, `90_fact_check_audit.R`,
  `99_measurement.R`

### `Documents/GitHub/mtkonczal.github.io`

- **Analysis**
  `completed_fertility.qmd`

### `Documents/Good Scripts to Run/full fertility scripts`

- **Analysis**
  `00_start_g1_g3.R`, `distribution.R`, `fertility.R`, `generational_graphic.R`, `regressions.R`,
  `unrate_duration_overall.R`

### `Documents/Good Scripts to Run/manufacturing_quits`

- **Analysis** in `ipums/`
  `college_edu.R`, `cps_00001.R`, `manufacturing_transitions.R`

### `Documents/R Projects`

- **Analysis**
  `college_edu.R`

### `Documents/R Projects/derek dive`

- **Analysis**
  `college_edu.R`

### `Documents/R Projects/fertility dive`

- **Analysis**
  `fertility_investigation.qmd`

### `Documents/R Projects/ipums_dives`

- **Analysis**
  `child_care.R`, `fertility.R`, `unrate_duration_overall.R`

### `Documents/command_line_AI_projects/AI_occupations_industry`

- **Extract**
  `1.download_data.py`, `4.download_extracts.py`, `download_supplements.py`
- **Extract** in `blog/`
  `1_download_cps.R`
- **Extract** in `review/original/`
  `1.download_data.py`
- **Analysis**
  `2.build_panel.R`, `5.build_supplements.R`, `6.build_wages.R`, `8.build_exposure.R`, `january_switchers.R`,
  `occ_ind_fresh.R`, `occupation_vs_industry_switching.qmd`, `supplement_only.R`, `validate_supplements.R`
- **Analysis** in `R/`
  `common.R`
- **Analysis** in `blog/`
  `3_build_links.R`, `4_noise_calibration.R`, `5_switching_analysis.R`, `6_within_between.R`, `7_computer_exits.R`
- **Analysis** in `review/`
  `audit.R`
- **Analysis** in `review/original/`
  `2.build_panel.R`, `3.compute_stats.R`, `5.build_supplements.R`, `occupation_vs_industry_switching.qmd`

### `Documents/command_line_AI_projects/american_time_use_survey`

- **Extract** in `hypothesis_testing/`
  `download_atus_hypotheses.R`, `download_atus_round2.R`, `download_atus_round3.R`, `download_atus_round4.R`, `download_atus_round5.R`,
  `download_atus_round7.R`, `download_atus_round7_eh.R`, `download_atus_round_extra.R`
- **Extract** in `replication/`
  `download_atus_ahtus.R`
- **Analysis** in `hypothesis_testing/`
  `build_round4_personday.R`, `hypothesis_analysis.qmd`, `hypothesis_analysis_round2.qmd`, `hypothesis_analysis_round3.qmd`, `hypothesis_analysis_round4.qmd`,
  `hypothesis_analysis_round5.qmd`, `hypothesis_analysis_round7.qmd`, `hypothesis_analysis_round_extra.qmd`
- **Analysis** in `replication/`
  `atus_replication.qmd`

### `Documents/command_line_AI_projects/american_time_use_survey backup`

- **Extract**
  `download_atus_ahtus.R`
- **Extract** in `hypothesis_testing/`
  `download_atus_hypotheses.R`, `download_atus_round2.R`, `download_atus_round3.R`, `download_atus_round4.R`, `download_atus_round5.R`,
  `download_atus_round_extra.R`
- **Extract** in `hypothesis_testing/wfh_commute/`
  `download_wfh_commute.R`
- **Analysis**
  `atus_replication.qmd`
- **Analysis** in `hypothesis_testing/`
  `build_round4_personday.R`, `hypothesis_analysis.qmd`, `hypothesis_analysis_round2.qmd`, `hypothesis_analysis_round3.qmd`, `hypothesis_analysis_round4.qmd`,
  `hypothesis_analysis_round5.qmd`, `hypothesis_analysis_round_extra.qmd`
- **Analysis** in `hypothesis_testing/wfh_commute/`
  `wfh_commute.qmd`

### `Documents/command_line_AI_projects/explore_AI_impact`

- **Extract**
  `99.download_IPUMS_data.py`
- **Analysis** in `.claude/worktrees/laughing-clarke-d6d969/data_analysis/scripts/`
  `02_age_bands.R`
- **Analysis** in `data_analysis/scripts/`
  `02_age_bands.R`
- **Analysis** in `exposure/`
  `02_build_exposure.R`
- **Analysis** in `micro/`
  `01_build_cps_panel.R`, `02_sdid_replicate.R`, `04_sdid_extensions.R`, `05_goldman_cps.R`, `sdid_core.R`
- **Analysis** in `occupation_switching/`
  `01_build_switching_panel.R`, `02_analysis.R`, `03_report.R`

### `Documents/command_line_AI_projects/fertility_occupational`

- **Extract**
  `02_pull_cps_data.py`, `03_pull_fertility_supplement.py`
- **Analysis**
  `04_fertility_analysis.qmd`

### `Documents/command_line_AI_projects/fertility_tracker`

- **Analysis**
  `fertility.qmd`

### `Documents/command_line_AI_projects/first_things_women_jobs`

- **Extract**
  `02_pull_cps_data.py`
- **Analysis**
  `03_figures.qmd`, `05_cps_exploration.qmd`

### `Documents/command_line_AI_projects/minimum_wage`

- **Analysis** in `R/`
  `05_export_chart_data.R`, `06_cps_org_median_and_bite.R`

### `Documents/command_line_AI_projects/newest_education_young_unrate`

- **Analysis**
  `01_big_graphic_YoY.R`

### `Documents/command_line_AI_projects/ongoing_young_unrate_college`

- **Extract** in `blog_post/replication/scripts/`
  `02_ipums_extract.R`
- **Extract** in `industry_age_2026_10_25/`
  `01_extract.R`
- **Extract** in `mothers_young_children/R/`
  `76_september_extract.R`
- **Extract** in `tedeschi_replication/`
  `01_extract.R`
- **Extract** in `update_2026_09/`
  `02_ipums_extract.R`, `16_student_exclusion_extract.R`, `18_refresh_extract.R`
- **Analysis**
  `01_big_graphic_YoY.R`
- **Analysis** in `blog_post/replication/scripts/`
  `03_age_residuals.R`, `04_verify_results.R`, `09_youth_unemployment_slide.R`, `graphic6_heatmap_zoom.R`
- **Analysis** in `industry_age_2026_10_25/`
  `02_crosswalk.R`, `03_analyze.R`, `04_verify.py`, `05_distributions.R`, `06_report.py`
- **Analysis** in `mothers_young_children/R/`
  `63_women_childcare.R`, `64_parents_childcare.R`, `74_mothers_chart.R`, `75_mothers_rolling_chart.R`, `77_build_reference_data.py`,
  `78_independent_mothers_analysis.R`, `79_build_report_extension.py`
- **Analysis** in `tedeschi_replication/`
  `02_download_census.R`, `03_benchmark.R`, `04_cps.R`, `05_analyze.R`
- **Analysis** in `update_2026_09/`
  `01_recent_grads_vs_predicted.R`, `03_age_residuals.R`, `04_verify_results.R`, `05_verify_microdata.py`, `09_youth_unemployment_slide.R`,
  `10_great_recession_comparison.R`, `11a_collapse_epop.py`, `11b_recent_trends_epop.R`, `13_build_comparison_html.py`, `14_compare_fairlie_wu.R`,
  `15_twenty_something_graduates.R`, `17_collapse_student_exclusion.py`, `19_refresh_public.R`, `20_collapse_refresh.py`, `21_september_tables.R`,
  `22_build_refresh_reports.py`, `24_run_september_refresh.py`, `25_install_shared_extract.py`, `26_verify_reports.py`

### `Documents/command_line_AI_projects/top1_fertility_ipums`

- **Extract**
  `01_pull_extracts.py`
- **Analysis**
  `claude_results.qmd`
- **Analysis** in `R/`
  `02_build_acs.R`, `03_cps_june.R`, `04_acs_cells.R`, `06_census.R`, `07_acs_reps.R`,
  `09_trends.R`, `10_charts.R`, `11_topcode_check.R`, `functions.R`
- **Analysis** in `independent/`
  `analyze.R`, `build_reports.py`, `replicate_original_se.R`

### `Documents/command_line_AI_projects/working_from_home_cps`

- **Extract**
  `pull_cps.R`
- **Analysis**
  `00_build_remotable.R`, `01_cps_setup.R`, `02_wfh_wages.qmd`, `03_wfh_panel.qmd`, `04_remote_work_youth_unemployment.qmd`,
  `04_youth_unemployment_analysis.R`, `05_remotability_sensitivity.R`, `06_occupations_not_industries.R`, `06_occupations_not_industries.qmd`, `scratch_validate.R`

### `Documents/command_line_AI_projects/young_college_working_from_home`

- **Extract**
  `1.download_data.py`, `2.download_data.py`
- **Analysis**
  `00_build_remotable.R`, `01_analysis.R`, `remote_work_young_workers.qmd`

### `Documents/command_line_AI_projects/young_missing_workers`

- **Extract**
  `1.download_data.py`
- **Analysis**
  `2.prep_data.R`, `3.summary_stats.R`, `4.report.qmd`, `5.ai_hypothesis_tests.R`

### `Documents/derek_investigation`

- **Analysis**
  `01_unrate_high_level.R`, `01a_unrate_high_level_multiple.R`, `02_unrate_by_gender.R`, `03_duration_overall.R`, `04_occ_compare.R`,
  `05_switch_compare.R`, `06_total_CS.R`, `07_unrate_young.R`, `08_hires.R`, `09_age_breakdown.R`,
  `99_breakdowns_subgroups.R`, `99_confirm.R`, `aces_dive latest.R`, `aces_dive.R`, `ai_exposed copy.R`,
  `ai_exposed.R`, `college_edu.R`, `corr_unrate_occ_ind.R`, `derek_dive.qmd`, `difficulty.R`,
  `foreign_born_citizen.R`, `immigrant_check.R`, `industry_occ_age.R`, `regression.R`

### `Downloads`

- **Analysis**
  `remote_test.R`

### `Downloads/AI-Effects-main`

- **Extract**
  `pull_cps.R`
- **Analysis**
  `main.R`, `sdid.R`

### `Downloads/HOZ_Code`

- **Analysis**
  `reg_lottery_acs.do`, `reg_lottery_cps.do`, `reg_lottery_hoz.do`

### Files found in Git history

Use `git log --all --full-history -- <path>` in the indicated repository to find a revision containing the file. In the AI research repo, the two former acquisition entry points are `cps_ipums.py` and `99_download_ipums.py`.

- `Documents/GitHub/Blog-Posts-Presentations-and-Testimony`
  - `blog_posts/2025/2025_05_potential_derek_dive/college_edu.R`
  - `blog_posts/2025/2025_05_potential_derek_dive/unrate_college.R`
  - `blog_posts/2025/2025_05_potential_derek_dive/unrate_college_gender.R`

- `Documents/GitHub/ai-tech-markets-research`
  - `analysis/src/clean/cps_age_education.R`
  - `analysis/src/clean/cps_industry_weights.R`
  - `analysis/src/clean/exposure.R`
  - `analysis/src/exhibits/jobs_02_age_bands.R`
  - `analysis/src/fetch/cps_ipums.py`
  - `analysis/src/publish/btos_exposure.R`
  - `data_analysis/_paths.R`
  - `data_analysis/exposure/02_build_exposure.R`
  - `data_analysis/micro/01_build_cps_panel.R`
  - `data_analysis/micro/07_age_bands_cps.R`
  - `data_analysis/micro/99_download_ipums.py`
  - `data_analysis/micro/run_exposure.R`
  - `data_analysis/micro/run_micro.R`
  - `data_analysis/scripts/02_age_bands.R`

### Older work and archive leads

- **R session histories.** IPUMS references survive in 13 `.Rhistory` files across Documents, the new-entrants copies and backup, old Derek and fertility dives, manufacturing quits, the government remote-work post, the broader `ipums_dives` folder, the WFH project and a tidyusmacro worktree. The older fertility histories reference extract 27, and the Derek history references extracts 1 and 3. These are transcripts of interactive work. Some analyses may exist only there.
- **Saved extracts with no separate downloader identified.** Shared DDIs include CPS 41 in `Documents/GitHub/data`, CPS 40 in `Documents/command_line_AI_projects/archive`, and CPS 43, 49, 51 and 52 in `Documents/command_line_AI_projects/data`. The Documents root also contains CPS 45. A DDI establishes that an extract was saved. It does not establish which chart used it.
- **Earlier Working Questions graphics research.** The attic inventory identifies real wage growth at the bottom and middle, mothers' employment, linked job-finding and exit hazards, same-worker wage growth, age-standardized native-born men's employment, the young-worker remotability gap, occupation versus industry switching and the reallocation of commuting time. These are covered by the projects above. The attic also has old exported charts and design artifacts. [Codex graphics inventory](</Users/mtkonczal/Documents/GitHub/working_questions_attic/dashboard_graphics_research/codex_economics_researcher_graphics.md>), [Claude graphics inventory](</Users/mtkonczal/Documents/GitHub/working_questions_attic/dashboard_graphics_research/claude_economics_graphics.md>).
- **Downloaded archives.** `Downloads/AI-Effects-main.zip` contains `main.R`, `pull_cps.R` and `sdid.R`. `Downloads/HOZ_Code.zip` contains `reg_lottery_acs.do`, `reg_lottery_cps.do` and `reg_lottery_hoz.do`. Both have unpacked copies in the file index.
- **Notes without a pull.** `Documents/julia_test`, `Documents/remotion-tiktok`, `Documents/GitHub/cool_tiktok_graphics`, and `Documents/command_line_AI_projects/missing_housing` have IPUMS mentions in notes or plans. The code scan did not identify a corresponding IPUMS acquisition script in those projects.

### Search coverage

Searched readable local source under Documents, including GitHub, command-line AI projects, Codex, Claude, R Projects, Good Scripts to Run and the Working Questions attic. Also checked Desktop, Downloads, graphics, VideoWork, PyCharmMiscProject, the local My Drive path, Public and sipp_raw. Used IPUMS API and reader names, extract filenames, CPS weight and linkage variables, and study filenames. Checked R session histories by keyword, searched local Git histories across 50 repositories and worktrees, and checked script members of 194 ZIP/TAR candidates. Git history was unavailable in two nested worktrees/checkouts. No separately named older art-project folder turned up in the local project folders searched. Cloud-only files, raw data archives without code and unindexed editor/session state are outside this first pass.
