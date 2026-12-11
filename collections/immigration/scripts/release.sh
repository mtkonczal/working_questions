#!/bin/bash
# DEPRECATED: use the single release entry point, scripts/release.sh immigration <period> (collections/dependencies.yml lists its steps),
# which also rebuilds downstream collections, publishes, writes the handoff for the text pass, and commits. Jobs Pass 2 (release_flatfiles.sh) still calls this script for immigration. This script still
# works but is no longer maintained.
# Runs on jobs day, after the jobs collection. Jobs day pass 2 (collections/jobs/scripts/release_flatfiles.sh) calls it; it can also be run by hand:
#   collections/immigration/scripts/release.sh 2026-11                 # reference month = the jobs-report month
#   collections/immigration/scripts/release.sh 2026-10 --rehearsal     # practice pull: previewable, never publishable
# Needs BLS_CONTACT_EMAIL (environment or ~/.Renviron). This is not a briefing page: no rollover, no edition. It produces a validated build that question pages and Lab pieces use.
set -u
echo "NOTE: deprecated; the maintained entry point is scripts/release.sh immigration <period>." >&2
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/immigration/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
if [[ -z "${BLS_CONTACT_EMAIL:-}" ]] && ! grep -qs "^BLS_CONTACT_EMAIL" "$HOME/.Renviron"; then echo "BLS_CONTACT_EMAIL is not set (environment or ~/.Renviron). Stopping."; exit 2; fi
LOG="collections/immigration/work/release_logs/immigration-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")"
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/immigration/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(ls -1d collections/immigration/data/runs/run-* | sort | tail -1 | xargs basename)
# Payroll cross-check against the jobs collection's run for the same reference month, so the question and the jobs briefing cannot show different vintages.
# The jobs run is JOBS_RUN (set by collections/jobs/scripts/release_flatfiles.sh) or the one in collections/jobs/work/latest.txt when its reference month is $REF.
# A mismatch stops here, before the build: the saved run stays, the previous build stays the newest, and nothing reaches a question page.
JOBS_RUN="${JOBS_RUN:-}"; JL=collections/jobs/work/latest.txt
if [[ -z "$JOBS_RUN" && -f "$JL" ]] && grep -qx "reference_month=$REF" "$JL"; then JOBS_RUN=$(sed -n 's/^run=//p' "$JL"); fi
if [[ -n "$JOBS_RUN" ]]; then
  step crosscheck Rscript collections/immigration/scripts/crosscheck_jobs.R --run-id "$RUN" --jobs-run "$JOBS_RUN" || { echo "PAYROLL CROSS-CHECK FAILED: immigration run $RUN does not match jobs run $JOBS_RUN. Nothing was built. Usual cause: one pull is older than the other; re-run both releases." | tee -a "$LOG"; exit 3; }
else echo "== crosscheck: SKIPPED, no jobs run for $REF (run collections/jobs/scripts/release.sh $REF first to have the payroll vintage checked)" | tee -a "$LOG"; fi
step build Rscript collections/immigration/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(ls -1d collections/immigration/work/builds/build-* | sort | tail -1 | xargs basename)
echo "run=$RUN build=$BUILD ref=$REF" > collections/immigration/work/latest.txt
echo; echo "Build report: collections/immigration/work/builds/$BUILD/report.md"; echo "Question pages that use it show 'newer data available' in the editor until republished."; echo "Log: $LOG"
[[ -n "${NO_NOTIFY:-}" ]] || (python3 -m editor questions notify) 2>/dev/null || true  # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
