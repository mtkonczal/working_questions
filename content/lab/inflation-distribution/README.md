# Inflation across price categories

A single-version Lab piece (`versions: single` in `lab.yml`): published to `public/lab/inflation-distribution/index.html`, no date folder. It shows how many CPI or PCE items, and how much of the spending basket, rose by more than a chosen rate over 1, 3, 6 or 12 months, with switchable histogram/density views, a same-chart date overlay, and threshold shares. Everything is computed in the browser from the inlined `data/distribution.json`; the method is in `support/PROVENANCE.md` and the project spec is `distribution.md` at the repository root.

Update and publish, from the repository root:

    Rscript content/lab/inflation-distribution/scripts/update.R --cpi-run RUN --pce-run RUN
    python3 -m editor lab publish inflation-distribution

`update.R` reads two saved, hash-verified runs offline and writes a content-addressed schema 2 artifact under `artifacts/`; `data` is an atomic symlink to the newest. A failed export leaves it unchanged. For one measure pass `--collection cpi|pce --run-id RUN`; the other run is taken from the last-good metadata. The CPI and PCE release scripts call this after a successful build; publishing stays a separate step. `support/` holds the provenance note and the retired v1 membership lists (`support/legacy/`), all hash-checked by the exporter through `support/SHA256SUMS`.

Tests, from the repository root:

    Rscript content/lab/inflation-distribution/tests/export.test.R
    Rscript content/lab/inflation-distribution/tests/piece-fixtures.R && node content/lab/inflation-distribution/tests/piece.test.cjs
    Rscript content/lab/inflation-distribution/tests/density-fixtures.R /tmp/inflation-density-fixtures.json && node content/lab/inflation-distribution/tests/density.test.cjs /tmp/inflation-density-fixtures.json
    python3 content/lab/inflation-distribution/tests/browser.test.py
    Rscript content/lab/inflation-distribution/tests/distribution.checks.R CPI_RUN PCE_RUN [--fred]
    python3 -m unittest editor.tests.test_lab

`distribution.checks.R` runs the method checks (weight coverage, weight dating, headline reproduction, PCE gap, trimmed mean against the Dallas Fed series with `--fred`); it takes a few minutes. The browser test needs Python Playwright and Chrome and opens the published page from disk.

The approved Chart Desk layout uses display-only item-percentile tail cropping, 1 percentage point histogram bins, and PNG export with source, coverage and crop disclosure. The mathematical module is unchanged. Item drilldown and the separate threshold history chart are removed. Browser tests exercise the current published page at desktop and phone widths.
