# CES Industry Explorer (`ces-industry-explorer`)

Working Questions Data Visualization Lab piece comparing seasonally adjusted BLS payroll growth against trailing 3-month average hourly earnings across four CES industry levels (`Supersectors`, `3-digit`, `4-digit / Diffusion`, `5-digit`), with an optional **Anthropic Economic Index (AEI) Observed Exposure** overlay and threshold filter.

## Bundle contents

- `lab.yml` — Lab metadata and static data manifest (`ces_explorer.json`).
- `index.html`, `piece.css`, `piece.js` — Self-contained vanilla JS/SVG UI using Working Questions `{{assets}}/theme.css` tokens, `<!--lab-data:ces_explorer.json-->`, and `.title-dialog` PNG/CSV export. Zero external JS dependencies.
- `data/ces_explorer.json` — Frozen monthly SA levels (`emp`, `ahe`, `pn`) for 340 private CES industries (Jan 2019–Oct 2026) joined with AEI Observed Exposure.
- `data/ces_ai_exposure.csv` — Frozen AEI Observed Exposure (`Anthropic/EconomicIndex`, `labor_market_impacts/job_exposure.csv`) weighted to CES NAICS industries via May 2025 BLS OEWS (`OWN_CODE = 5`).
- `scripts/build_data.R` — Monthly data builder. Reads a saved CES RDS (`--ces-rds <path>`) or pulls fresh BLS CES flat files (`--refresh`, requires `BLS_CONTACT_EMAIL`), joins `data/ces_ai_exposure.csv`, and writes `data/ces_explorer.json`.
- `scripts/build_ai_exposure.R` — Annual crosswalk script to regenerate `data/ces_ai_exposure.csv` when May OEWS or AEI updates.

## Monthly update in `working_questions`

```sh
# Option A: reuse the CES flat-file snapshot pulled by collections/jobs/scripts/release_flatfiles.sh
Rscript content/lab/ces-industry-explorer/scripts/build_data.R --ces-rds <path-to-ces-rds>

# Option B: pull fresh CES flat files directly via tidyusmacro::getBLSFiles("ces")
Rscript content/lab/ces-industry-explorer/scripts/build_data.R --refresh

# Publish into public/lab/ces-industry-explorer/
python3 -m editor lab publish ces-industry-explorer
```
