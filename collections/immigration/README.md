# immigration

Frozen charts for the immigration-and-jobs question: CES industry employment, wages and hours against the 2024 ACS non-citizen share of workers
(the April and May 2026 posts). Not a briefing release (no rollover, no edition): it produces builds that question pages and Lab pieces use.

- `support/acs_noncitizen_shares_2024.csv` + `support/PROVENANCE.md`: the frozen shares; the build checks the SHA-256.
- `scripts/refresh.R` (network, `BLS_CONTACT_EMAIL`) saves a run; `scripts/build.R --run-id <run>` builds offline; `scripts/release.sh YYYY-MM` does both on jobs day. Jobs day pass 2 (`collections/jobs/scripts/release_flatfiles.sh YYYY-MM`) calls it, so it rarely needs running by hand.
- `scripts/crosscheck_jobs.R` (offline) compares the run's total nonfarm payrolls, month by month, with the jobs collection's run for the same reference month. `release.sh` runs it between refresh and build; a mismatch stops before the build (exit 3), so a question never shows a different payroll vintage than the jobs briefing.
- `R/calc.R` pure calculations; `R/charts.R` renderer specs; `DECISIONS.md` the choices that change meaning.
- Tests, offline: `Rscript collections/immigration/tests/run_tests.R`. The header of that file says exactly what is checked against published numbers and what is not.
