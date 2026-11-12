#!/bin/bash
# One command for PCE release day. START IT MANUALLY: there is no scheduled job.
#   collections/pce/scripts/release.sh 2026-10                 # October data, release day
#   collections/pce/scripts/release.sh 2026-09 --rehearsal     # practice pull: never a release vintage, cannot be published
# No credentials needed (public BEA flat files). Reference month = the DATA month.
set -u
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/pce/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
LOG="collections/pce/work/release_logs/pce-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")" collections/pce/work
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/pce/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(ls -1d collections/pce/data/runs/run-* | sort | tail -1 | xargs basename)
step build Rscript collections/pce/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(ls -1d collections/pce/work/builds/build-* | sort | tail -1 | xargs basename)
echo "run=$RUN build=$BUILD ref=$REF" > collections/pce/work/latest.txt
step rollover python3 -m editor rollover --page pce || exit 1
step preview collections/pce/scripts/preview.sh || exit 1
echo; echo "Build report:      collections/pce/work/builds/$BUILD/report.md"; echo "Table numbers:     collections/pce/work/builds/$BUILD/contribution_table.csv"
echo "Briefing preview:  collections/pce/work/preview/index.html"; echo "Log: $LOG"
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
