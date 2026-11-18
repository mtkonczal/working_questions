# Inflation question draft

From the repo root, rebuild with `Rscript collections/inflation/scripts/build.R`, then run
`editor/.venv/bin/python -m editor preview --page inflation-control --out .editor-work/inflation-review`.

The offline inputs are a November 18, 2026 FRED graph download (series IDs, frequencies and units in the ZIP README), a second FRED download for MEDCPIM158SFRBCLE and TRMMEANCPIM158SFRBCLE (one-month annualized rates), and the PCE collection's contribution_table.csv from build-20261111T054722Z-9c1f. The comparison compounds twelve Cleveland monthly readings. The May distribution PNG is graphics/03_distribution_latest.png from the median_pce_inflation project. The accompanying CSV is dist_df from the latest-cut chunk of monthly_trim_gap.qmd, using the May 2026 nipa.RDS. Rebuilds hash all inputs. To update the vintage, save new dated inputs and update their references, observation dates and the dated story together.
