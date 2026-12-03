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
