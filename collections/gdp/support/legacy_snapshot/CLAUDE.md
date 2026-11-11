# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is an R project for GDP and macroeconomic data analysis and visualization, producing publication-ready charts from BEA NIPA and FRED data. Charts are saved as PNG files to `graphics/`.

## Running the Analysis

The main entry point is `00_summary.R`, which loads all shared data and sources the numbered scripts in order:

```r
source("00_summary.R")  # runs the full pipeline
```

Individual scripts can be sourced after `00_summary.R` has populated the `nipa` object in the environment, since all downstream scripts depend on it.

To run a single chart script interactively, first run the setup portion of `00_summary.R` through the `getNIPAFiles()` call, then source the individual file.

## Architecture

**Data loading** (`00_summary.R`): Fetches all BEA NIPA data via `getNIPAFiles()` (from the `tidyusmacro` package) into a single `nipa` dataframe with columns `table_id`, `line_no`, `series_code`, `series_label`, `date`, and `value`. This object is shared across all sourced scripts. Cached versions can be saved/loaded with `saveRDS`/`readRDS` (`nipaQ.rds`, `my_nipaQ.rds`).

**Per-chart scripts** (`01_`–`11_`, `99_`): Each filters `nipa` by `table_id` and `line_no`/`series_code`, transforms the data, builds a ggplot, and calls `ggsave()` to write to `graphics/`. Scripts prefixed `99_` are standalone exploratory scripts.

**FRED data**: Some scripts (`05_`, `11_`) use `getFRED()` from `govMacroTools` to pull monthly labor market series.

**Older scripts** in `GDP r charts/` use the `bea.R` package with a BEA API key and have their own helper functions in `0_helper_functions.R`.

## Key NIPA Table References

| `table_id` | Content |
|---|---|
| `T10401` | Real GDP % change (annualized) |
| `T10102` | Contributions to real GDP growth |
| `T10106` | Real GDP quantity indexes |
| `T10403` | Final sales to private domestic purchasers (indexes) |
| `T11400` | Corporate profits and gross value added |
| `T20303` / `T20304` | PCE quantity / price indexes by type |
| `U90100` | CPI vs PCE reconciliation |

## Shared Objects and Helpers

- `nipa` — the main NIPA dataframe, loaded in `00_summary.R`
- `generate_dates(dates, X)` — generates evenly-spaced date breaks going back X months
- `date_breaks_n()` — from `govMacroTools`, generates n date breaks for axis labels
- `theme_esp()` — custom ggplot theme used throughout
- `esp_navy` — brand color `"#0A2F5A"`, used as the primary line/bar color

## External Data

- `data/job_revisions.csv` — BLS payroll revision data used by `05_compare_2024_2025.R`

## Output

All charts are written to the `graphics/` directory at retina DPI (width=12, height=6.75 inches).
