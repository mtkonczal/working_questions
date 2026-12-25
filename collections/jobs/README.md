# Jobs release runbook

Run everything from the `working_questions` root. `BLS_KEY` must be in the environment for refresh only.

The pinned Python environment for the revisions scrape lives in `collections/jobs/python/.venv`. A virtualenv records absolute paths, so the
one that existed before the November 2026 move into `collections/` does not work. Recreate it before the next `refresh_revisions.R`:
`python3 -m venv collections/jobs/python/.venv && collections/jobs/python/.venv/bin/pip install -r collections/jobs/python/requirements.txt`.

## Release day (two passes)

```sh
# From the working_questions folder. The period is the DATA month; --release-date is the day BLS publishes it.
scripts/release.sh jobs 2026-12 --release-date YYYY-MM-DD --wait-timeout 600   # pass 1: BLS API, fast. Builds the charts and opens the briefing page.
collections/jobs/scripts/release_flatfiles.sh 2026-12                         # pass 2: CES flat files, slow (5 to 10 minutes). Immigration collection today.
```

Pass 1 never waits on the flat files. The release skill (`.claude/skills/release/SKILL.md`) is the runbook for updating the
briefing text and publishing it (`scripts/release.sh check jobs`, then `finish jobs`). Pass 2 needs pass 1's run but not the briefing text, so it can run in a
second terminal while you write. Pass 2 refuses to start unless pass 1 finished with a complete run for the same month, checks each step's payrolls
against that run, and keeps going if one step fails. New flat-file work is one `flat_step` line in `scripts/release_flatfiles.sh`.

Pass 1 in detail:

It runs fetch, revisions scrape and build in order, publishes the charts to `public/releases/jobs/` locally (nothing is pushed yet) and saves
the IDs to `collections/jobs/work/latest.txt`. The full chartbook is the **All graphics** page, `public/releases/jobs/library.html`. The change
report is at `collections/jobs/work/builds/<build-id>/report.md`. Each step is still an ordinary script and can be run alone (below).

**What success looks like:** `run ... status: complete`, `Built: 21` (or however many are registered and not held),
`pending/held: 13` (the held charts), and every built chart's `latest_observation` equals the reference month.

**If a chart is PENDING:** its input was missing or stale (usually the data for that month was not yet in the API).
It is shown as pending, never as current. Wait a few minutes and run the script again; each run is a new, separate run.
**If the revisions chart is PENDING:** the BLS revisions page may lag the 8:30 release. Re-run just that step later,
then rebuild with it: `Rscript collections/jobs/scripts/refresh_revisions.R --reference-month 2026-10`, then
`Rscript collections/jobs/scripts/build.R --run-id <run-id> --aux-run <revrun-id>` (IDs are in `collections/jobs/work/latest.txt`).
**Before trusting anything:** compare the headline numbers (payroll change, unemployment rate, revisions) with the BLS release.

### The same steps, separately

```sh
Rscript collections/jobs/scripts/refresh.R --reference-month 2026-10 --release-date 2026-11-06   # network; new run
Rscript collections/jobs/scripts/refresh_revisions.R --reference-month 2026-10                  # network; new revisions run
Rscript collections/jobs/scripts/build.R --run-id <run-id> --aux-run <revrun-id>                # offline; new build
```

## Curate and publish

Read the chartbook, then open `Working Questions Editor.command` to edit the Jobs briefing.
Choose its figures and revise the analysis. Publishing the briefing also publishes the full
chartbook from the same build. The briefing links to **All graphics** at the bottom.

## Pull or build a subset

`--charts id1,id2` on `refresh.R` and `build.R` limits the work to those chart IDs.

## Rules that never bend

- Runs (`collections/jobs/data/runs/`) and builds (`collections/jobs/work/builds/`) are immutable and hash-verified. A retry gets a new ID.
- Build never touches the network. A chart with stale or missing inputs is PENDING, not current.
- A rehearsal run is never a release vintage; do not backdate a run.
- `collections/jobs/data/runs/` is gitignored but is **not disposable**: back it up with the code.

## Tests

```sh
Rscript collections/jobs/tests/run_tests.R
```

See `collections/jobs/PORTING.md` for adding a chart, `collections/jobs/DECISIONS.md` for choices and open questions.
