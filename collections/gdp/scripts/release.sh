#!/bin/bash
# DEPRECATED: use the single release entry point, scripts/release.sh gdp <period> (collections/dependencies.yml lists its steps),
# which also rebuilds downstream collections, publishes, writes the handoff for the text pass, and commits. This script still
# works but is no longer maintained.
# One command for GDP release day. START IT MANUALLY: there is no scheduled job.
#   collections/gdp/scripts/release.sh 2026-09 advance                # 2026 Q3, advance estimate (published late October)
#   collections/gdp/scripts/release.sh 2026-09 second                 # the second estimate republishes the SAME 2026-09 edition
#   collections/gdp/scripts/release.sh 2026-09 advance --rehearsal    # practice pull: can be previewed, never published
# No credentials needed (public BEA flat files). Reference month = the LAST month of the quarter (2026 Q3 = 2026-09).
# The estimate (advance | second | third) is required: the BEA flat file does not say which one it holds.
set -u
echo "NOTE: deprecated; the maintained entry point is scripts/release.sh gdp <period>." >&2
cd "$(dirname "$0")/../../.." || exit 1
REF="${1:?usage: collections/gdp/scripts/release.sh YYYY-MM advance|second|third [--rehearsal]}"; EST="${2:?usage: collections/gdp/scripts/release.sh YYYY-MM advance|second|third [--rehearsal]}"; shift 2
EXTRA="$*"
LOG="collections/gdp/work/release_logs/gdp-$REF-$EST-$(date -u +%Y%m%dT%H%M%SZ).log"; mkdir -p "$(dirname "$LOG")" collections/gdp/work
step() { local name="$1"; shift; local t0=$(date +%s); echo "== $name" | tee -a "$LOG"; "$@" 2>&1 | grep -v "built under R\|^Warning message" | tee -a "$LOG"; local rc=${PIPESTATUS[0]}; echo "== $name: $(( $(date +%s) - t0 ))s (exit $rc)" | tee -a "$LOG"; return $rc; }
step refresh Rscript collections/gdp/scripts/refresh.R --reference-month "$REF" --estimate "$EST" $EXTRA || { echo "REFRESH FAILED: no new run was saved; the previous snapshot is untouched." | tee -a "$LOG"; exit 1; }
RUN=$(sed -n 's/^Run: *\(run-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$RUN" ] || { echo "REFRESH FAILED: refresh did not identify its saved run." | tee -a "$LOG"; exit 1; }
step build Rscript collections/gdp/scripts/build.R --run-id "$RUN" || exit 1
BUILD=$(sed -n 's/^Build: *\(build-[^ ]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$BUILD" ] || { echo "BUILD FAILED: build did not identify its output." | tee -a "$LOG"; exit 1; }
echo "run=$RUN build=$BUILD ref=$REF estimate=$EST" > collections/gdp/work/latest.txt
step rollover python3 -m editor rollover --page gdp || exit 1
step preview collections/gdp/scripts/preview.sh || exit 1
echo; echo "Build report:      collections/gdp/work/builds/$BUILD/report.md"; echo "Table numbers:     collections/gdp/work/builds/$BUILD/contribution_table.csv"
echo "Briefing preview:  collections/gdp/work/preview/index.html"; echo "Log: $LOG"
(cd "$(dirname "$0")/../../.." && python3 -m editor questions notify) 2>/dev/null || true   # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
