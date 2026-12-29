# CES Industry Explorer (`ces-industry-explorer`)

Working Questions Data Visualization Lab piece comparing seasonally adjusted BLS payroll growth against all-employee hourly wage growth across four non-overlapping private CES industry partitions (`Supersectors`, `3-digit`, `4-digit (BLS diffusion)`, and `Most detailed`), with five AI exposure benchmarks (matching `ai-occupations`), OpenAI transition tier shares, a `Since Nov 2022` cumulative window, and multi-industry highlight export.

## Bundle contents

- `lab.yml` — Lab metadata and static data manifest (`ces_explorer.json`).
- `index.html`, `piece.css`, `piece.js` — Vanilla JS/SVG UI using Working Questions `{{assets}}/theme.css` tokens, `<!--lab-data:ces_explorer.json-->`, URL-shareable highlight state, and PNG/CSV export.
- `data/ces_explorer.json` — Frozen monthly SA levels (`emp`, `ahe`, `pn`) for private CES industries (Jan 2019–Oct 2026) joined with five AI exposure measures and OpenAI transition tier shares.
- `data/ces_ai_exposure.csv` — Frozen five-benchmark AI exposure and OpenAI tier shares weighted to all private CES NAICS industries (levels 2–7) via May 2025 BLS OEWS.
- `scripts/universe.R` — Shared CES industry universe selector and guarded 75%-coverage non-overlapping `Most detailed` NAICS partition (our adaptation of Jason Furman / [Econvitals](https://econvitals.org/posts/2026-12-10-ai-and-jobs-so-far/) to wage-reporting CES series).
- `scripts/build_data.R` — Monthly data builder. Reads `--ces-rds <path>` or pulls fresh BLS CES flat files (`--refresh`, requires `BLS_CONTACT_EMAIL`), joins `data/ces_ai_exposure.csv`, and writes `data/ces_explorer.json`.
- `scripts/build_ai_exposure.R` — Annual crosswalk script to regenerate `data/ces_ai_exposure.csv` from May OEWS and the five benchmark files in `content/lab/ai-occupations/scripts/ref/`. Sources `content/lab/ai-occupations/scripts/occ_crosswalk.R` for the Felten bridge, so both pieces share one mapping.
- `scripts/plot_most_exposed.R` — Companion `ggplot2` script that reads `data/ces_explorer.json` and renders a publication-grade PNG highlighting the most AI-exposed (or custom-selected) 4-digit industries with everything else muted.
- `tests/run_tests.R` — Automated verification for industry universe counts (546 total; 10/70/198/322 structured tabs), guarded 75%-rule non-overlap & Total Private coverage, crosswalk coverage, Nov 2022 / latest time-series completeness, and release-day freshness (`--release --expected-headline YYYY-MM`).

## Monthly update in `working_questions`

```sh
# Rebuild data from CES flat-file RDS (or pass --refresh)
Rscript content/lab/ces-industry-explorer/scripts/build_data.R --ces-rds <path-to-ces-rds>

# Verify universe, leaf partition, and crosswalk assertions
Rscript content/lab/ces-industry-explorer/tests/run_tests.R

# Publish into public/lab/ces-industry-explorer/
python3 -m editor lab publish ces-industry-explorer

# Optional: render the Substack PNG of the top 15 most AI-exposed 4-digit industries
Rscript content/lab/ces-industry-explorer/scripts/plot_most_exposed.R
```
