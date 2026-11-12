#!/bin/bash
# Run on jobs day, after the jobs collection. START IT MANUALLY: there is no scheduled job.
#   collections/immigration/scripts/release.sh 2026-11                 # reference month = the jobs-report month
#   collections/immigration/scripts/release.sh 2026-10 --rehearsal     # practice pull: previewable, never publishable
# Needs BLS_CONTACT_EMAIL (environment or ~/.Renviron). This is not a briefing page: no rollover, no edition. It produces a validated build that question pages and Lab pieces use.
set -u
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/immigration/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
if [[ -z "${BLS_CONTACT_EMAIL:-}" ]] && ! grep -qs "^BLS_CONTACT_EMAIL" "$HOME/.Renviron"; then echo "BLS_CONTACT_EMAIL is not set (environment or ~/.Renviron). Stopping."; exit 2; fi
LOG="collections/immigration/work/release_logs/immigration-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")"
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/immigration/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(ls -1d collections/immigration/data/runs/run-* | sort | tail -1 | xargs basename)
step build Rscript collections/immigration/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(ls -1d collections/immigration/work/builds/build-* | sort | tail -1 | xargs basename)
echo "run=$RUN build=$BUILD ref=$REF" > collections/immigration/work/latest.txt
echo; echo "Build report: collections/immigration/work/builds/$BUILD/report.md"; echo "Question pages that use it show 'newer data available' in the editor until republished."; echo "Log: $LOG"
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
