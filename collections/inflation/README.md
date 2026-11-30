# Inflation question draft

From the repo root, rebuild with `Rscript collections/inflation/scripts/build.R`, then run
`editor/.venv/bin/python -m editor preview --page inflation-control --out .editor-work/inflation-review`.

The offline inputs are a November 18, 2026 FRED graph download (series IDs, frequencies and units in the ZIP README), a second FRED download for MEDCPIM158SFRBCLE and TRMMEANCPIM158SFRBCLE (one-month annualized rates), and the PCE collection's contribution_table.csv from build-20261111T054722Z-9c1f. The comparison compounds twelve Cleveland monthly readings. The May distribution PNG is graphics/03_distribution_latest.png from the median_pce_inflation project. The accompanying CSV is dist_df from the latest-cut chunk of monthly_trim_gap.qmd, using the May 2026 nipa.RDS. Rebuilds hash all inputs. To update the vintage, save new dated inputs and update their references, observation dates and the dated story together.

The interactive measures table adds six more measures from the thirteen in "Cherry-picking the wrong inflation" (Datawrapper aLaNO), saved November 30, 2026: FRED GDPDEF, IA001260M (non-housing core PCE services), STICKCPIM159SFRBATL and CORESTICKM159SFRBATL (`fred-extra-20261130-*.csv`), the SF Fed cyclical core PCE chart 1 CSV (`sffed-cyclical-core-pce-20261130.csv`) and the NY Fed MCT chart data (`nyfed-mct-20261130.csv`, point estimate in the fourth column).

To update those six, run `Rscript collections/inflation/scripts/refresh_extra.R` (the only network step for them; no credentials) and then `Rscript collections/inflation/scripts/build.R`. The refresh downloads all six, checks each file's shape and recency, and saves them under new dated names only if every check passes. `build.R` reads the newest file of each kind and trims every measure to the reference month of the FRED zip, so newer months in the downloads appear only after the zip is updated.
