# Provenance: completed_fertility.csv

**File:** `completed_fertility.csv` (861 data rows plus a header, trailing newline, no quoting).
**SHA-256:** `fed6203e5330c0c11ad2e9208ddc63d1a17c886b8cd9bd245d5135feaa83e87e`
(`shasum -a 256 completed_fertility.csv`; a test in `editor/tests/test_lab.py` checks it on every run.)

This file is a byte-for-byte copy of `exported_fertility_data.csv`, the canonical output of the script below. It replaces an earlier copy
taken from the embedded `CSV_DATA` block of the old standalone visualization, which had two corrupted cells (see "Corrections").

## Script

- **Script:** `Blog-Posts-Presentations-and-Testimony/blog_posts/2025/2025_12_fertility dive/fertility_investigation.qmd`, chunk `export_data` (about lines 584-620).
  It writes `exported_fertility_data.csv` in the same folder.
- **Input:** the IPUMS CPS extract `cps_00027.xml` (read with `ipumsr::read_ipums_ddi`).

## Source

- **Dataset:** IPUMS CPS, Version 13.0 (Flood, King, Rodgers, Ruggles, Warren, Backman, Breton, Cooper, Rivera Drew, Richards,
  Van Riper, and Williams. Minneapolis, MN: IPUMS, 2025. https://doi.org/10.18128/D030.V13.0).
- **Survey:** Current Population Survey (CPS) Fertility Supplement, fielded by the Census Bureau in June of selected years.
- **Universe:** women (the supplement's fertility questions are asked of women only).
- **Variable:** `FREVER`, children ever born. **Weight:** `FRSUPPWT`, the Fertility Supplement person weight.

## Exact filters and calculation

1. Keep rows with `FREVER != 999` (not in universe or no response) **and** `AGE < 45`. No other filter (no sex filter in the script; the supplement universe is women).
2. By `YEAR` and `AGE`: `sum_children = sum(FREVER * FRSUPPWT)` and `sum_weight = sum(FRSUPPWT)`.
3. `avg_no_children = sum_children / sum_weight`.
4. `avg_no_children_3_year`: within each `YEAR`, sorted by `AGE`, centered rolling 3-age **sums** of `sum_children` and of `sum_weight`
   (`zoo::rollapply(width = 3, align = "center", partial = TRUE)`), then the ratio of the two sums. This pools children and weights across
   ages *a*-1, *a*, *a*+1; it is not an average of three averages. At the edges (ages 14 and 44) the window holds only two ages.

## Columns

| Column | Meaning |
|---|---|
| `YEAR` | Survey year. The supplement is not fielded every year: 29 years from 1976 to 2024 appear. |
| `AGE` | Age at the survey, 14 to 44. |
| `avg_no_children` | Completed fertility at that age (step 3). |
| `avg_no_children_3_year` | Pooled centered three-year age average (step 4). |

**Birth cohort** is not stored: it is `YEAR - AGE`. The piece never recomputes the smoothing; its "3-year age average" toggle swaps `avg_no_children_3_year` in for `avg_no_children`.

## Age range

Recent supplements ask women up to age 50. The series stops at 44 so that it compares back to 1976.

## Corrections (2026-11-11)

The earlier embedded copy differed from the script's output in two cells. This file carries the script's values:

| Cell | Old (embedded copy) | New (this file) |
|---|---|---|
| 1986, age 33, `avg_no_children_3_year` | 1.73237215371332572 (an inserted digit) | 1.7323725371332572 |
| 2014, age 32, `avg_no_children` | 1.5491144758802182 | 1.5491962345477712 |

The other 1,720 values are identical.
