# Porting contract (how a legacy chart becomes a registered jobs chart)

Template: `jobs/charts/jobs-prime-age.yml`, `jobs/R/calculations/prime_age.R`, `jobs/tests/test_core.R`.

1. Copy the legacy script(s) VERBATIM into `jobs/support/legacy_snapshot/` and record hashes
   (working-tree copy, not HEAD) in `jobs/provenance/<group>.md`.
2. Registry fragment `jobs/charts/<id>.yml` (id prefix `jobs-`, series with start_year = full history the
   calculation needs, topics, tier, status `migrated` | `held` + hold_reason).
3. `jobs/R/calculations/<file>.R` defines `build_chart(long, chart, cfg, run)` -> list(spec, csv, summary).
   Pure: no network, no files, no globals. Series come from `long` (see `to_wide_calendar`).
4. Spec is schema 1 (see `site/renderer.js` header): types line | column | stacked_column.
5. Tests in `jobs/tests/test_<group>.R`: parity against the ORIGINAL statements on a frozen run, freshness,
   gap handling, economic invariants.
6. Empirical definitions are not changed. Proposed changes go in `jobs/decisions/<group>.md`.
