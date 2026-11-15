# Inflation across price categories

A static Lab piece with local data and no Shiny runtime. The approved baskets are 140 uniquely matched CPI SA series and 126 uniquely matched PCE price series, equally weighted. Membership inputs and stable mappings are frozen under `support/`; identifiers or membership changes stop the exporter.

Run from the repository root:

    Rscript content/lab/inflation-distribution/scripts/update.R --cpi-run run-20261110T000531Z-b23d --pce-run run-20261111T052234Z-b2e7
    python3 -m editor lab publish inflation-distribution
    python3 -m http.server 8766 --bind 127.0.0.1 --directory public

Open `http://127.0.0.1:8766/lab/inflation-distribution/`. Existing CPI/PCE release scripts automatically update the offline artifact after their successful build; publication stays separate. For one measure, pass `--collection cpi|pce --run-id RUN`; the other run is retained from the last-good metadata, never implicitly selected from directory order. All saved-source hashes and source verification flags are checked. Do not use rehearsal runs.

`data` is an atomic symlink to a content-addressed, immutable directory under `artifacts/`. A failed export leaves it unchanged. Keep these artifacts and the local dated `public/lab` publication with the repository. `metadata.json` records independent source vintages, input/support/output/code hashes, versions, structural exclusions and decisions. There is no scheduler, new downloader, generic Lab tracking mode or external deployment.

CPI published `value` only; no interpolation. Exact missing calendar endpoints make a full slice unavailable, even if other category rates are known. The UI preserves unavailable selected months, labels them and offers a named supported date. The initial CPI September 2026 snapshot is unavailable with the strict fixed basket: Legal services and Services by other medical professionals lack endpoints. The latest complete one-month CPI slice in this vintage is January 2023; that is a disclosed coverage limitation, not an automatically substituted default. PCE September 2026 is complete. A future active-basket policy would require an explicit economic decision; this implementation does not infer one.

See `support/PROVENANCE.md` for formulas, exclusions and bug corrections. Full precision is retained in JSON; selected CSV exports identify missing and trimmed observations separately. Seven kernels and all integer tail settings 0–50 remain available. Browser KDE is checked against intended R 4.4+ density behavior, not erroneous legacy outputs. The estimation range is the pooled retained range of active valid, nonduplicate groups, matching ggplot's `trim=FALSE`; no group gets its own incompatible axis. Display adds padding and zero without changing the estimator. Selected palettes affect appearance only.

Focused verification:

    Rscript content/lab/inflation-distribution/tests/export.test.R
    Rscript content/lab/inflation-distribution/tests/density-fixtures.R /tmp/inflation-density-fixtures.json
    node content/lab/inflation-distribution/tests/density.test.cjs /tmp/inflation-density-fixtures.json
    python3 content/lab/inflation-distribution/tests/browser.test.py
    python3 -m unittest editor.tests.test_lab.LabPublishTests editor.tests.test_lab.CompletedFertilityContentTests
    bash -n collections/cpi/scripts/release.sh
    bash -n collections/pce/scripts/release.sh

The browser checks require Python Playwright and installed Chrome (or `CHROME_BIN`); they stage a temporary publication, open it from disk and exercise real controls and exports. The source-transform checks intentionally require the named locally saved runs, perform no downloads and fail loudly if absent. For a new machine, restore those immutable source runs from backup before these integration checks.
