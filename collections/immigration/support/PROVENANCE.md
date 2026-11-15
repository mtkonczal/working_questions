# acs_noncitizen_shares_2024.csv

A frozen copy of `data/ces_with_immigration.csv` from the blog repos. It holds 249 rows, one per CES diffusion-index industry that matched an
ACS industry code. **The build checks the file's SHA-256 on every run** (`R/shares.R`), so a changed file stops the build.

| | |
|---|---|
| SHA-256 | `b13245ddcc0261553a97a6059076737fd901541e185fc4d9512748598c47175d` |
| Source repo | `blogs_2026_04_noncitizens_by_industry` (local clone, `/Users/mtkonczal/Documents/GitHub/`) |
| Last commit touching the file | `92a72f8b51ea054854a7123b75e9e6f1f210967d` (2026-04-07, "Additional initial"); the file was clean in the working tree when copied (2026-11-11) |
| Repo HEAD when copied | `7e6f2a1553077e089e965794caa0f5e9a810bcb4` |
| Script that wrote it | `02_crosswalk_acs_ces.R` (git blob `c8e286f12221d88bacc28c043191633c4ff2f074`, same commit) |
| Upstream script | `01_read_acs_pums.R` (writes `data/acs_immigration_by_naics_2024.csv`) |
| Also byte-identical in | `blogs_2026_05_tracking_noncitizen_jobs/data/` and `blogs_2026_09_deportations_any_native_benefit/data/` |

## Where the numbers come from

2024 ACS 1-Year PUMS (Census, `psam_pusa.csv` + `psam_pusb.csv`). Workers are persons with `ESR` in (1, 2) (employed, at work or with a job but
absent), a non-missing `NAICSP`, excluding `NAICSP` starting `9920`. Person weights are `PWGTP`. `acs_pct_noncitizen` is the weighted share with
`CIT == 5` ("not a citizen"); `acs_pct_foreign_born` is the weighted share with `NATIVITY == 2`. Both are in percent (0 to 100).
ACS industry codes (`NAICSP`) are matched to each CES industry's NAICS code by the longest numeric prefix that has exactly one ACS aggregate
(`match_level` 4, 3 or 2 digits; `matched_prefix` is the prefix used). The file reports 136 matches at 4 digits, 98 at 3 and 15 at 2. Construction's
ten sub-industries share one value (matched at 2 digits). One CES industry (Religious organizations) did not match and is not in the file.

## Columns

`industry_name`, `supersector_name`, `naics_code`, `industry_code` (CES 8-digit, read as text), `industry_display_level`, `value` (see below),
`naics_primary`, `matched_prefix`, `match_level`, `acs_total_workers`, `acs_foreign_born`, `acs_noncitizen` (weighted counts),
`acs_pct_foreign_born`, `acs_pct_noncitizen`, `n_acs_codes` (ACS codes pooled into the prefix).

## Two known gaps (documented, not fixed)

1. **The crosswalk cannot be regenerated from what is on disk.** `02_crosswalk_acs_ces.R` reads `data/industry_lists.csv`, which is in neither repo.
   This collection therefore freezes the output and does not re-run the crosswalk. Changing the shares means a new file, a new hash and a new decision.
2. **The `value` column is a stale CES employment level** (thousands) from whenever `industry_lists.csv` was written. It is not a share and is
   **never used in any computation here**: no weights, no sorting, no filtering. `R/shares.R::load_shares()` selects columns explicitly and returns only
   `industry_code`, `industry_name`, `supersector_name`, `acs_pct_noncitizen`; a test fails if any other column (`value`, the foreign-born share) reaches the calculations.
   Employment weights always come from the current CES pull.

## What this collection uses

Non-citizen share only, as in both posts. The foreign-born columns stay in the frozen file but are not loaded.
