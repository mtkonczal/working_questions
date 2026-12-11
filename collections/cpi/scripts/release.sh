#!/bin/bash
# DEPRECATED: use the single release entry point, scripts/release.sh cpi <period> (collections/dependencies.yml lists its steps),
# which also rebuilds downstream collections, publishes, writes the handoff for the text pass, and commits. This script still
# works but is no longer maintained.
# One command for CPI release day. START IT MANUALLY: there is no scheduled job.
#   collections/cpi/scripts/release.sh 2026-10                 # October data, release day
#   collections/cpi/scripts/release.sh 2026-09 --rehearsal     # practice pull: never a release vintage, cannot be published
# Needs BLS_CONTACT_EMAIL in the environment (BLS rejects downloads without a contact address). Reference month = the DATA month.
set -u
echo "NOTE: deprecated; the maintained entry point is scripts/release.sh cpi <period>." >&2
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/cpi/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
LOG="collections/cpi/work/release_logs/cpi-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")" collections/cpi/work
: "${BLS_CONTACT_EMAIL:?BLS_CONTACT_EMAIL is not set}"
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/cpi/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
# Bind this release to the ID emitted by its refresh, never another concurrent run.
RUN=$(sed -n 's/^Run: *\(run-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$RUN" ] || { echo "REFRESH FAILED: refresh did not identify its saved run." | tee -a "$LOG"; exit 1; }
step build Rscript collections/cpi/scripts/build.R --run-id "$RUN" || exit 1
# Separate offline Lab export: failure never replaces last-good artifacts or hides
# the successful collection build. Continue the briefing workflow; return failure
# at the end so automation can detect and retry the Lab step explicitly.
LAB_RC=0
step lab-artifact Rscript content/lab/inflation-distribution/scripts/update.R --collection cpi --run-id "$RUN" || LAB_RC=$?
if [ "$LAB_RC" -ne 0 ]; then
  echo "COLLECTION BUILD SUCCEEDED; LAB UPDATE FAILED (exit $LAB_RC). Last-good Lab data retained; no website published." | tee -a "$LOG"
else
  echo "LAB ARTIFACT UPDATED offline. Review and publish separately: python3 -m editor lab publish inflation-distribution" | tee -a "$LOG"
fi
BUILD=$(sed -n 's/^Build: *\(build-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$BUILD" ] || { echo "BUILD FAILED: build did not identify its output." | tee -a "$LOG"; exit 1; }
echo "run=$RUN build=$BUILD ref=$REF" > collections/cpi/work/latest.txt
step rollover python3 -m editor rollover --page cpi || exit 1
step preview collections/cpi/scripts/preview.sh || exit 1
echo; echo "Review (private):  collections/cpi/work/builds/$BUILD/review.html"; echo "Briefing preview:  collections/cpi/work/preview/index.html"; echo "Log: $LOG"
open "collections/cpi/work/builds/$BUILD/review.html" 2>/dev/null || true
if [[ "$EXTRA" != *--rehearsal* ]]; then
  step wage-price-question python3 collections/wageprices/scripts/build.py --refresh || exit 1
fi
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing

if [ "$LAB_RC" -ne 0 ]; then echo "Release analysis ready; Lab artifact update requires attention (see $LOG)."; exit "$LAB_RC"; fi
