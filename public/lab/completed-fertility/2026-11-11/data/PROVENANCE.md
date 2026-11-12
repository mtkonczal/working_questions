# Provenance: completed_fertility.csv

**File:** `completed_fertility.csv` (861 data rows plus a header, no trailing newline).
**SHA-256:** `8cdbdb77ca05044a9413bb079a5f6a31c839f6c1c4e64d3e048cfda3024f4b71`
(`shasum -a 256 completed_fertility.csv`; a test in `editor/tests/test_lab.py` checks it on every run.)

These are the exact bytes of the `CSV_DATA` block embedded in the working version of the visualization (`fertility-visualizer.html`,
`command_line_AI_projects`), copied without edits.

## Source

- **Dataset:** IPUMS CPS, Version 13.0 (Flood, King, Rodgers, Ruggles, Warren, Backman, Breton, Cooper, Rivera Drew, Richards,
  Van Riper, and Williams. Minneapolis, MN: IPUMS, 2025. https://doi.org/10.18128/D030.V13.0).
- **Survey:** Current Population Survey (CPS) Fertility Supplement, fielded by the Census Bureau in June of selected years.
- **Universe:** women (the supplement's fertility questions are asked of women only).
- **Variable:** `FREVER`, children ever born. Rows with `FREVER == 999` (not in universe or no response) are dropped.
- **Weight:** `FRSUPPWT`, the Fertility Supplement person weight.

## Columns

| Column | Meaning |
|---|---|
| `YEAR` | Survey year. The supplement is not fielded every year: 29 years from 1976 to 2024 appear. |
| `AGE` | Age at the survey, 14 to 44. |
| `avg_no_children` | Completed fertility at that age: `sum(FREVER * FRSUPPWT) / sum(FRSUPPWT)` over women with `FREVER != 999`, by `YEAR` and `AGE`. |
| `avg_no_children_3_year` | Centered three-year **age** average of the same quantity: the value for age *a* pools women aged *a*-1, *a* and *a*+1 in that survey year (children and weights summed across the three ages, not an average of three averages). At the youngest and oldest ages only the ages in range are pooled. |

**Birth cohort** is not stored: it is `YEAR - AGE`.

The piece never recomputes the smoothing. The "3-year age average" toggle swaps `avg_no_children_3_year` in for `avg_no_children`.

## What was and was not confirmed (2026-11-11)

- The unsmoothed calculation matches `ipums_dives/fertility.R` ("Graphic 1": `filter(FREVER != 999, AGE < 45)`, grouped by `YEAR, AGE`,
  `sum(FREVER*FRSUPPWT)/sum(FRSUPPWT)`) and the later script in `Good Scripts to Run/full fertility scripts/`.
- The script that writes `avg_no_children_3_year` was not found. The older `fertility_data.csv` in that folder has only `avg_no_children`, and one cell differs
  from this file (2014, age 32: 1.54920 there, 1.54911 here). The smoothing definition above is taken from the "About this data" text in the visualization; the stored
  values are consistent with it (they differ from a simple mean of the three ages).
- Regenerate this file from the IPUMS extract before the next supplement is added, and update the hash above.
