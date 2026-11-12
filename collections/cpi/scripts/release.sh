#!/bin/bash
# One command for CPI release day. START IT MANUALLY: there is no scheduled job.
#   collections/cpi/scripts/release.sh 2026-10                 # October data, release day
#   collections/cpi/scripts/release.sh 2026-09 --rehearsal     # practice pull: never a release vintage, cannot be published
# Needs BLS_CONTACT_EMAIL in the environment (BLS rejects downloads without a contact address). Reference month = the DATA month.
set -u
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/cpi/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
LOG="collections/cpi/work/release_logs/cpi-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")" collections/cpi/work
: "${BLS_CONTACT_EMAIL:?BLS_CONTACT_EMAIL is not set}"
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/cpi/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(ls -1d collections/cpi/data/runs/run-* | sort | tail -1 | xargs basename)
step build Rscript collections/cpi/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(ls -1d collections/cpi/work/builds/build-* | sort | tail -1 | xargs basename)
echo "run=$RUN build=$BUILD ref=$REF" > collections/cpi/work/latest.txt
step rollover python3 -m editor rollover --page cpi || exit 1
step preview collections/cpi/scripts/preview.sh || exit 1
echo; echo "Review (private):  collections/cpi/work/builds/$BUILD/review.html"; echo "Briefing preview:  collections/cpi/work/preview/index.html"; echo "Log: $LOG"
open "collections/cpi/work/builds/$BUILD/review.html" 2>/dev/null || true
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
