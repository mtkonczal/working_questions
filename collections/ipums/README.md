# IPUMS briefing pilot

The first IPUMS edition uses September 2026 as its reference month. It has six briefing charts and 25 charts in All IPUMS graphics. The full research inventory remains in [list.md](list.md).

## Rebuild the draft

From the repository root, import the saved tables enumerated in [inputs.yml](inputs.yml) and use the printed run ID for the offline build.

```sh
Rscript collections/ipums/scripts/import.R --source-root "$HOME/Documents"
Rscript collections/ipums/scripts/build.R --run-id RUN_ID
python3 -m editor preview --page ipums --out collections/ipums/work/preview
```

The preview command prints the chosen build ID. It should match the one printed by the build command. Open `work/preview/index.html` in this collection for the briefing or `work/preview/library.html` for All graphics. The IPUMS page in the Working Questions editor uses this collection's newest validated local build.

The imported run stores the aggregate tables, the source filenames and script hashes, and the source and frozen-file SHA-256 checksums. Raw microdata and generated work belong in the existing Git-ignored run and build directories. The import and build run offline. A new extract and recurring refresh are separate from this pilot.

## Read the charts

- **Young college unemployment.** The lead uses pooled weighted unemployed divided by the weighted labor force over January–September each year. The narrow bachelor’s-only sample is compared with an overlapping bachelor’s-or-higher sample at ages 22–27. Both exclude current enrollment. Annual residuals in the library preserve the source benchmark and its 12-observation smoothing. The latest residual ends in September, while prior annual endpoints are December.
- **Young unemployment relative to the overall rate.** Both numerators are weighted unemployment rates for ages 22–27, split at a bachelor’s degree and including enrolled workers. Each monthly rate is divided by the same weighted rate for ages 16 and older in the extract with valid education codes. The chart averages those monthly ratios over the latest 12 observed months. The series uses the post-1991 education coding and retains November 2025.
- **Mothers.** The lead preserves the monthly estimates for women ages 25–54, across nativity and education groups, using youngest own child in the household. Participation divides labor force by the population. The separate native-born under-five chart uses the original pooled 12-calendar-month employment rates, including shorter observed windows around the October 2025 gap. Monthly charts show the missing survey as a gap.
- **Age distribution.** The workforce panels use weighted employment, ages 16 and up, in the same January–September months of 2019 and 2026. Age groups sum to 100% within each panel. The separate employment-rate chart sums the saved single-age and education cells into ages 16–24, 25–54 and 55+, then divides employed by population within age group. This regrouping is specific to that library chart.
- **Employment rate by age.** Earlier years use January–December. The latest year uses a trailing 12-calendar-month window. October 2025 is absent and contributes no observation to either window that includes it. Each point pools weighted employment and civilian population at the labeled age and the ages immediately below and above it, then divides. The plot uses center ages 17–78 to stay below the oldest grouped ages. The comparison defaults to 2019 and 2026. For the briefing’s ages 16–23 and 56+ estimates, use the same calendar windows and sum weighted employment and population within those age groups. Average monthly employment divides the total weighted employed person-months by the number of observed months.
- **Wages.** The original earnings extract ends in August 2026. The lead keeps outgoing-rotation earnings weights and the source's band-smoothed hourly wage cutoffs, with CPI-U NSA (CUUR0000SA0) applied to individual hourly wages before estimating the cutoffs. It compares each trailing six-calendar-month pool against the corresponding pool a year earlier. Windows spanning the missing October 2025 observation can contain fewer observed months. The linked-worker chart instead shows the six-month average of the original unweighted monthly medians of 12-month log pay changes.
- **Other library charts.** Unemployment duration uses the original annual pools, with 2026 through August. Job-finding dates index the originating month for a consecutive-month transition. Construction uses January–August each year. Telework shows paid work from home in the subset of college-educated workers in teleworkable occupations, with valid answers, through the saved 2025 table. Occupation and industry switching preserve the original coding-noise corrections.
