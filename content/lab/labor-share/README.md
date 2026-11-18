# Make your own labor share (Lab piece, draft)

A Data Visualization Lab piece that lets a reader build their own measure of labor's share of income from the national accounts, one
measurement choice at a time: nine dropdowns, each with its case for and against, and a "Mr. Capital Share" walkthrough. The layout is
the approved "One Card" study (study 7 in `docs/mockups/labor-share/`). `lab.yml` says `status: draft`, so `lab publish` refuses it
until that is set to `published`.

Preview without touching public/:

    editor/.venv/bin/python content/lab/labor-share/scripts/preview.py   # then open /tmp/lab-preview/public/lab/labor-share/index.html

Publish (after approval; set status: published first):

    python3 -m editor lab publish labor-share

Method source: Karabarbounis, "Perspectives on the Labor Share," *Journal of Economic Perspectives* 38(2), 2024, sec. 2 (NBER WP 31854).
Causes survey for the text: Grossman and Oberfield, "The Elusive Explanation for the Declining Labor Share," *Annual Review of Economics* 14, 2022.

## Update, from the repository root

    Rscript content/lab/labor-share/scripts/refresh.R            # NETWORK: BEA annual flat files (keyless) + BLS API (BLS_KEY)
    Rscript content/lab/labor-share/scripts/build.R --run-id RUN # OFFLINE: checks, then data/ and tests/fixtures.json
    node content/lab/labor-share/tests/measures.test.cjs         # piece.js engine == R reference for every allowed combination
    python3 docs/mockups/labor-share/build_data.py               # refresh the mockups' data.js

`refresh.R` writes an immutable, hashed run to `runs/<run-id>/` (git-ignored; back it up with the code). `build.R` verifies the
hashes, checks accounting identities, compares four measures with Karabarbounis's Table 3, and stops loudly if any is far off.

## Files

| Path | What it is |
|---|---|
| `R/series.R` | Every BEA and BLS series used, pinned by code, table line and label |
| `R/snapshot.R` | Download (network) and parse (offline) |
| `R/measures.R` | Reference formulas for all 296 allowed choice combinations |
| `R/checks.R` | Identity checks and the Karabarbounis comparison, including one documented known gap |
| `piece.js` | Part 1: the same formulas for the browser (tested against R). Part 2: the page, arguments, Mr. Capital Share, walkthrough |
| `index.html`, `piece.css`, `lab.yml` | The Lab page shell, styles (site theme tokens) and Lab config |
| `data/components.json` | All inputs by year, 1929 to the last BEA year |
| `data/PROVENANCE.md` | Choices, formulas, departures from Karabarbounis (published with the piece) |
