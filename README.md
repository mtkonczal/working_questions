# Dashboard_project

Self-contained economics release dashboard. See `Jobs Day implementation.md` for the
specification and `jobs/README.md` for the release-day runbook.

Entry points (run from this directory):

    Rscript jobs/scripts/refresh.R --reference-month 2026-10 --release-date 2026-11-06
    Rscript jobs/scripts/build.R   --run-id <run-id>
    Rscript jobs/scripts/preview.R --edition jobs/work/editions/<release-id>.yml

Requires `BLS_KEY` in the environment (refresh only). Build and preview never touch the network.
