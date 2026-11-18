# Interest rates

Edit the prose in the Working Questions editor or in `story.md`. Chart definitions and the offline build are in `collections/rates`. The dated edition freezes the story and validated chart data together.

To rebuild the November 18 vintage and preview from the repository root:

```sh
Rscript collections/rates/scripts/build.R content/questions/interest-rates/data/fred-20261118T1918Z.zip
python3 -m editor preview --page interest-rates
```

To retrieve a later vintage, save the mixed-frequency FRED download as a new timestamped ZIP, then pass that path to the same build script:

```sh
stamp=$(date -u +%Y%m%dT%H%MZ)
curl --fail --location 'https://fred.stlouisfed.org/graph/fredgraph.csv?id=DGS3MO,DGS1,DGS2,DGS5,DGS10,DGS30,DFII10,MORTGAGE30US' -o "content/questions/interest-rates/data/fred-${stamp}.zip"
```

Use the editor to publish revised text and graphics. To update only the graphics from a newer validated build, run `python3 -m editor questions refresh interest-rates`.

The mortgage decomposition table uses Fannie Mae’s published October 2023 example and the latest PMMS survey week. To populate the weekly components, pass a second, dated CSV to the build with columns `date,current_coupon` (daily conventional 30-year agency current-coupon yield in percentage units, e.g. 6.10). Keep its source, yield convention and retrieval timestamp alongside the file. The build hashes both inputs and requires a yield for every Treasury observation in the survey window. Without that input, the latest row reports the total spread only.

The expanded November 18 edition also reads `data/macro-20261118.zip`, containing a mixed-frequency FRED download, Treasury Fiscal Data's monthly Total Marketable interest rate and five CBOT fed funds contracts. To retrieve another vintage, run `python3 collections/rates/scripts/fetch-macro.py content/questions/interest-rates/data` and pass its printed path through the `RATES_MACRO_BUNDLE` environment variable when building. The primary archive date is the observation cutoff. Futures use completed quote days strictly before that date. The meeting strip is specific to the December 2026–April 2027 calendar; update the contract map and meeting-day weights before rolling the strip. Weekly market panels use the last common observation of each completed Friday-ending week. Fiscal quarters end at the last published nominal GDP observation with a complete year of Treasury rates.
