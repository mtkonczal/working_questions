# Inflation

The month-end sweep refreshes and rebuilds this collection: `scripts/release.sh month-end YYYY-MM`, run on PCE afternoon or a few days after. CPI, PCE and ECI releases also rebuild it as a downstream collection, splicing their own runs in.

By hand, from the repo root:

1. `Rscript collections/inflation/scripts/refresh.R` downloads every third-party input (network, no credentials). It saves a new dated file only when a source's data changed, and saves nothing unless every source passes its shape and recency checks.
2. `Rscript collections/inflation/scripts/build.R` builds offline from the newest file of each kind.

Inputs (`inputs/`, newest dated file of each kind):

- `fred-<stamp>.zip`: FRED series joined into `monthly.csv` and `quarterly.csv`, with a README listing them. The canonical CPI, PCE and ECI runs replace the CPI, PCE and ECI columns wherever they cover a period. FEDFUNDS, UNRATE, NROU, OPHNFB and the Dallas Fed trimmed mean (PCETRIM12M159SFRBDAL) come only from here.
- `cleveland-<date>.csv`: Cleveland Fed median and 16% trimmed-mean CPI (MEDCPIM158SFRBCLE, TRMMEANCPIM158SFRBCLE), one-month annualized. The comparison compounds twelve monthly readings.
- `fred-extra-<date>-<id>.csv`: GDPDEF, IA001260M (non-housing core PCE services), STICKCPIM159SFRBATL, CORESTICKM159SFRBATL.
- `sffed-cyclical-core-pce-<date>.csv` (SF Fed chart 1) and `nyfed-mct-<date>.csv` (NY Fed MCT; the point estimate is in the fourth column).

The extra measures in the interactive table follow "Cherry-picking the wrong inflation" (Datawrapper aLaNO).

The PCE contribution table comes from `contribution_table.csv` in the canonical PCE build (`--pce-build-id`, else `collections/pce/work/latest.txt`). `inflation-breadth` reads the inflation-distribution Lab artifact. `inflation-distribution` is held: the old PNG copy is retired, and question pages embed the live Lab piece.
