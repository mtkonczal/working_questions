# Interest rates

Edit the prose in the Working Questions editor or in `story.md`. Chart definitions and the offline build are in `collections/rates`.

To fetch a fresh live bundle (FRED H.15, TIPS, breakevens, Kim-Wright, IG/HY OAS, S&P 500, Broad Dollar, SEP longer-run median, NY Fed ACM daily, Fed Board DKW, and CBOT fed funds futures):

```sh
python3 collections/rates/scripts/fetch-rates.py content/questions/interest-rates/data
```

Pass the printed ZIP path to the offline R build, then preview or refresh:

```sh
Rscript collections/rates/scripts/build.R content/questions/interest-rates/data/rates-YYYYMMDDTHHMMSSZ.zip
python3 -m editor preview --page interest-rates
```

To update only the graphics from a newer validated build, run `python3 -m editor questions refresh interest-rates`.

The bundle also includes the OECD monthly ten-year benchmark government yields for the US, UK, Germany and Japan (FRED series IRLTLT01USM156N, IRLTLT01GBM156N, IRLTLT01DEM156N and IRLTLT01JPM156N). The chart uses the latest complete common month before the daily endpoint and the same month one year earlier. To reproduce the December 8 rewrite using the original US vintage and separately retrieved OECD file:

```sh
Rscript collections/rates/scripts/build.R content/questions/interest-rates/data/rates-20261203T043145Z.zip content/questions/interest-rates/data/oecd-10y-20261208.csv
```
