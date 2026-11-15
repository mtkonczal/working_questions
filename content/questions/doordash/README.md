# Are young people spending all their money on DoorDash?

The live question uses the Working Questions editor and shared chart renderer.
Edit the text in `story.md` or in the editor. Chart definitions and the offline
build script live in `collections/cex`. The Quarto file records the original
analysis for comparison.

The historical input is the five items used by the original
`01_cex_food_consumption/food_overview.qmd`, extracted from its
`data/cex_data.csv`. Keep that vintage fixed. The 2025 file contains the
75 new annual means retrieved from the BLS API on November 14, 2026
(Central time). The six age groups shown in the age charts and table
do not overlap. The real-expenditure scatter uses the same wider set
of published group means as the original.

## Refresh and build

From the repository root, with the project's R and Python dependencies installed:

```sh
(cd content/questions/doordash && Rscript refresh.R 2025)
Rscript collections/cex/scripts/build.R content/questions/doordash/data/cex-2025-20261115T035003Z.csv
```

The first command writes a new timestamped vintage. Pass its printed path
to the build command to chart that pull. The second command also works
offline with the saved vintage shown above. It generates a validated build
with eight graphics, including two downloadable tables. For a subsequent
annual release, update the target year in the first command. The refresh
script uses `BLS_KEY` from the R environment when available.

CEX observations here are annual (A01). A rerun next month uses the same
reference year until BLS publishes a new annual release. For the real
expenditure comparison, append the annual-average index from the
[BLS all-items R-CPI-U-RS workbook](https://www.bls.gov/cpi/research-series/r-cpi-u-rs-allitems.xlsx)
when available. The index is expressed on the December 1977 = 100 base.
Update the scatterplot cutoff in the story when adding a deflator year.

Preview in the question editor. Check the headline figures against the age
table after each new vintage, then publish through the editor or run:

```sh
PYTHONPATH=. python3 collections/cex/scripts/publish.py
```

Publishing uses the latest validated local CEX build and freezes it with
the story under the dated question snapshot.
