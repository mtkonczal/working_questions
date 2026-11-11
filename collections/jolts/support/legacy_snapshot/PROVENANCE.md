# JOLTS legacy snapshot

Source repo: sibling `BLS-JOLTS-Analysis`, HEAD `973ef2f` ("Rerun JOLTS graphics in ESP theme; add 2017 and 4.1% unemployment baselines"), tracked files clean at copy time (2026-11-11).

- `02_jolts_scripts.R`: verbatim copy of `scripts/02_jolts_scripts.R` (the chart functions). sha256 in `SHA256SUMS`. The tests evaluate
  `draw_three_headlines`, `job_openings_by_industry` and `draw_efficiency_curve` from this copy. Do not source the file: its top level
  downloads from FRED and writes a PNG (INVENTORY.md flag 8).
- `01_monthly_analysis.R` (the monthly entry point) is NOT copied, because it hard-codes a personal contact address in its
  `getBLSFiles()` call and that address is kept out of this repository. Its sha256 at HEAD `973ef2f` is
  `0228ee521fc2f8ef66c2f87e621f7f2748bb1c5c8788abf9be719f52413643de`. The statements the port depends on are quoted in `../../INVENTORY.md`.
- Openings against unemployed comes from the jobs repo script, already preserved verbatim at
  `collections/jobs/support/legacy_snapshot/15_openings_vs_unemployed.R`.
