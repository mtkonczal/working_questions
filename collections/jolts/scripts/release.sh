#!/bin/bash
# DEPRECATED: use the single release entry point, scripts/release.sh jolts <period> (collections/dependencies.yml lists its steps),
# which also rebuilds downstream collections, publishes, writes the handoff for the text pass, and commits. This script still
# works but is no longer maintained.
# One command for JOLTS release day. START IT MANUALLY: there is no scheduled job.
#   collections/jolts/scripts/release.sh 2026-10                 # October data, release day
#   collections/jolts/scripts/release.sh 2026-09 --rehearsal     # practice pull: never a release vintage, cannot be published
# Needs BLS_KEY (environment or ~/.Renviron). Reference month = the DATA month.
set -u
echo "NOTE: deprecated; the maintained entry point is scripts/release.sh jolts <period>." >&2
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/jolts/scripts/release.sh YYYY-MM [--rehearsal]}"; shift
EXTRA="$*"
if [[ -z "${BLS_KEY:-}" ]] && ! grep -qs "^BLS_KEY" "$HOME/.Renviron"; then echo "BLS_KEY is not set (environment or ~/.Renviron). Stopping."; exit 2; fi
LOG="collections/jolts/work/release_logs/jolts-$REF-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")" collections/jolts/work
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/jolts/scripts/refresh.R --reference-month "$REF" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(sed -n 's/^Run: *\(run-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$RUN" ] || { echo "REFRESH FAILED: refresh did not identify its saved run." | tee -a "$LOG"; exit 1; }
step build Rscript collections/jolts/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(sed -n 's/^Build: *\(build-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$BUILD" ] || { echo "BUILD FAILED: build did not identify its output." | tee -a "$LOG"; exit 1; }
echo "run=$RUN build=$BUILD ref=$REF" > collections/jolts/work/latest.txt
step rollover python3 -m editor rollover --page jolts || exit 1
step preview collections/jolts/scripts/preview.sh || exit 1
echo; echo "Build report:      collections/jolts/work/builds/$BUILD/report.md"; echo "Briefing preview:  collections/jolts/work/preview/index.html"; echo "Log: $LOG"
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
