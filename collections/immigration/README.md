# immigration

Frozen charts for the immigration-and-jobs question: CES industry employment, wages and hours against the 2024 ACS non-citizen share of workers
(the April and May 2026 posts). Not a briefing release (no rollover, no edition): it produces builds that question pages and Lab pieces use.

- `support/acs_noncitizen_shares_2024.csv` + `support/PROVENANCE.md`: the frozen shares; the build checks the SHA-256.
- `scripts/refresh.R` (network, `BLS_CONTACT_EMAIL`) saves a run; `scripts/build.R --run-id <run>` builds offline; `scripts/release.sh YYYY-MM` does both on jobs day.
- `R/calc.R` pure calculations; `R/charts.R` renderer specs; `DECISIONS.md` the choices that change meaning.
- Tests, offline: `Rscript collections/immigration/tests/run_tests.R`. The header of that file says exactly what is checked against published numbers and what is not.
