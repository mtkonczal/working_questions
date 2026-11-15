# Jobs module provenance

One-time migration from the legacy jobs repository, 2026-11-05. After this migration nothing in the module reads that folder
(verified: see "Portability" below). Per-group detail: `jobs/provenance/g1.md` ... `g5.md`.

## Legacy source
- Repo: `Documents/GitHub/BLS-CPS-Jobs-Numbers/`, HEAD `8f48c2aaa3d8a2ecb5a3e671ae7be90671b78b7f` (2026-08-08).
- Working tree was DIRTY (modified `00_run_monthly.R`, `04_health_care_gender.R`, `scripts/graphic_scripts.R`, revisions CSV, many PNGs).
  The working-tree copies are what was snapshotted, not HEAD. State at copy time: `jobs/support/legacy_snapshot/ORIGINAL_GIT_STATUS_at_copy.txt`;
  the uncommitted part of `04_health_care_gender.R`: `04_health_care_gender.R.uncommitted.diff`.
- Verbatim snapshots and sha256 sums: `jobs/support/legacy_snapshot/` (`SHA256SUMS`, `SHA256SUMS_g1..g5.txt`).
- Scraped revisions CSV retained as dated, hashed historical evidence: `bls_ces_monthly_revisions_scraped_2026-10-02.csv` (not proof of current freshness).
- Static input: `jobs/support/recession_dates.csv` (copied verbatim, hash in `SHA256SUMS_g5.txt`).

## Dependencies
- R packages: `renv.lock` (R 4.4.2, 71 packages, CRAN except tidyusmacro). Generated with `renv::snapshot(packages=...)` without activating a project library.
- `tidyusmacro` 0.3.0: retained tarball `jobs/support/vendor/tidyusmacro_0.3.0.tar.gz` (+ `PROVENANCE_tidyusmacro.md`).
- Python (revisions scraper): `jobs/python/requirements.txt` and `requirements.lock.txt`. The `.venv` is not portable; recreate it per `jobs/decisions/g1.md`.
- Browser libraries vendored in `site/vendor/` (d3 7.9.0, Observable Plot 0.6.16; sha256 in `site/vendor/SHA256SUMS`). `site/renderer.js` is project code.
- `shared/R/theme_esp.R`: legacy ESP palette/theme copied verbatim (reference only; charts are drawn in JS).

## Data runs retained (all REHEARSAL, none is a release vintage)
- `run-20261105T221217Z-f090`: all active charts, reference month 2026-09, captured 2026-11-05 before the October release.
- `revrun-20261105T221234Z-8473`: BLS revisions page scrape, same day.
- Earlier prime-age and per-group dev runs remain under `jobs/data/runs/` and are not pruned.
- BLS credentials are never recorded in any run (tested).

## Verification performed 2026-11-05
- Original repo unchanged: git status identical to the copy-time snapshot, no files modified, snapshot hashes match.
- Portability: project copied to a clean directory and run under `sandbox-exec` with all network denied and the old GitHub folder unreadable:
  86 tests, 0 failed (1 skipped: scraper replay needs the Python venv); build 22/22 charts; preview assembled; outputs byte-identical to the original build.
  Not tested from a clean copy: `refresh.R` (needs network) and venv creation.
