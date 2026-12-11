#!/usr/bin/env bash
# DEPRECATED: use the single release entry point, scripts/release.sh jobs <period> (collections/dependencies.yml lists its steps),
# which also rebuilds downstream collections, publishes, writes the handoff for the text pass, and commits. This script still
# works but is no longer maintained.
# Release-day PASS 1 (fast, BLS API only): runs refresh -> revisions scrape -> build -> preview in order,
# then stops. PASS 2 (slow, CES flat files: the immigration collection and later ones) is collections/jobs/scripts/release_flatfiles.sh.
# passes the run IDs between steps, times each step, and writes a log. It adds no logic of its own;
# each step is the same R script documented in collections/jobs/README.md and can still be run separately.
#
# Usage (from anywhere):
#   collections/jobs/scripts/release.sh <reference-month YYYY-MM> [release-date YYYY-MM-DD] [note]
# Example, October jobs report published November 6, 2026:
#   collections/jobs/scripts/release.sh 2026-10 2026-11-06
#
# Never overwrites anything: every step creates a new immutable run/build. Safe to re-run.
# If the revisions scrape fails, the build still runs and the revisions chart shows as PENDING.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"; cd "$ROOT"
REF="${1:-}"; REL="${2:-}"; NOTE="${3:-}"
if [[ ! "$REF" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then echo "usage: collections/jobs/scripts/release.sh <reference-month YYYY-MM> [release-date YYYY-MM-DD] [note]"; exit 2; fi
if [[ -z "${BLS_KEY:-}" ]] && ! grep -qs "^BLS_KEY" "$HOME/.Renviron"; then echo "BLS_KEY is not set (environment or ~/.Renviron). Stopping."; exit 2; fi

mkdir -p collections/jobs/work/release_logs; STAMP="$(date -u +%Y%m%dT%H%M%SZ)"; LOG="collections/jobs/work/release_logs/release_${REF}_${STAMP}.log"
step() { printf '\n== %s ==\n' "$1" | tee -a "$LOG"; }
clean() { grep -v "built under\|^Warning message\|^In addition" ; }
t0=$(date +%s); tick() { local n=$(date +%s); echo "   [$(( n - t0 ))s elapsed]" | tee -a "$LOG"; }

REFARGS=(--reference-month "$REF"); [[ -n "$REL" ]] && REFARGS+=(--release-date "$REL")
NOTEARG=(); [[ -n "$NOTE" ]] && NOTEARG=(--note "$NOTE")

step "1/4 Fetch jobs data (BLS API)"
OUT=$(Rscript collections/jobs/scripts/refresh.R "${REFARGS[@]}" ${NOTEARG[@]+"${NOTEARG[@]}"} 2>&1 | clean); echo "$OUT" | tee -a "$LOG"
RUN=$(echo "$OUT" | grep -oE 'run-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}' | head -1); tick
if [[ -z "$RUN" || ! -f "collections/jobs/data/runs/$RUN/series_long.csv" ]]; then echo "STOP: no usable data run was created. Nothing was built. See $LOG"; exit 1; fi
STATUS=$(echo "$OUT" | grep -E "^Run .* status:" | sed 's/.*status: //')
echo "   run $RUN status: $STATUS  (current: $(echo "$OUT" | grep -cE ' current$'), pending: $(echo "$OUT" | grep -cE ' pending$'))" | tee -a "$LOG"

step "2/4 Fetch CES revisions page (bls.gov scrape)"
OUT2=$(Rscript collections/jobs/scripts/refresh_revisions.R --reference-month "$REF" ${NOTEARG[@]+"${NOTEARG[@]}"} 2>&1 | clean); echo "$OUT2" | tee -a "$LOG"
REV=$(echo "$OUT2" | grep -oE 'revrun-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}' | head -1); tick
AUX=(); if [[ -n "$REV" ]] && echo "$OUT2" | grep -Eq "status: (complete|stale)"; then AUX=(--aux-run "$REV"); else echo "   WARNING: revisions run not complete. The revisions chart will be PENDING. Re-run this step later:  Rscript collections/jobs/scripts/refresh_revisions.R --reference-month $REF" | tee -a "$LOG"; fi

step "3/4 Build charts (offline)"
OUT3=$(Rscript collections/jobs/scripts/build.R --run-id "$RUN" ${AUX[@]+"${AUX[@]}"} 2>&1 | clean); echo "$OUT3" | tee -a "$LOG"
BUILD=$(echo "$OUT3" | grep -oE 'build-[0-9]{8}T[0-9]{6}Z-[0-9a-f]{4}' | tail -1); tick
if [[ -z "$BUILD" ]]; then echo "STOP: build failed. See $LOG"; exit 1; fi

step "4/4 Assemble preview (offline)"
OUT4=$(Rscript collections/jobs/scripts/preview.R --build-id "$BUILD" 2>&1); preview_status=$?; echo "$OUT4" | tee -a "$LOG"; tick
if [[ $preview_status -ne 0 ]]; then echo "STOP: chartbook preview failed. See $LOG"; exit 1; fi
EDITION=$(echo "$OUT4" | grep -oE '/[^ ]+/jobs/work/editions/[^ ]+\.yml' | head -1)

# Validated release pointer for the editor: written only for a complete, non-rehearsal run whose build manifest and hashes verify.
if [[ "${STATUS:-}" == *complete* ]]; then
  python3 -m editor pointer --build "$BUILD" 2>&1 | tee -a "$LOG" | sed 's/^/   /' | tail -2 || {
    echo "STOP: could not register build $BUILD with the editor. See $LOG" | tee -a "$LOG"
    exit 1
  }
  # No draft step: the validated build goes straight to public/releases/jobs/ (briefing, All graphics, homepage date).
  # A new month publishes charts only, under no text; the briefing text written in the editor later replaces it.
  if ! python3 -m editor publish-graphics --page jobs 2>&1 | tee -a "$LOG" | sed 's/^/   /'; then
    echo "   WARNING: graphics were NOT published (see above). Fix, then: python3 -m editor publish-graphics --page jobs" | tee -a "$LOG"
  fi
  # The labor-market Lab piece (Data Viz) follows the same run.
  if Rscript content/lab/labor-market/scripts/update.R --collection jobs --run-id "$RUN" 2>&1 | grep -v "built under\|^Warning message\|^In addition" | tee -a "$LOG" | sed 's/^/   /' \
     && python3 -m editor lab publish labor-market 2>&1 | tee -a "$LOG" | sed 's/^/   /'; then :
  else echo "   WARNING: the labor-market Lab piece was NOT updated (last good data kept). Retry: Rscript content/lab/labor-market/scripts/update.R --collection jobs --run-id $RUN && python3 -m editor lab publish labor-market" | tee -a "$LOG"; fi
else echo "   NOTE: run status is '${STATUS:-unknown}', so collections/jobs/work/released.json was NOT updated (editor keeps the last complete release)." | tee -a "$LOG"; fi

printf 'run=%s\nrevisions_run=%s\nbuild=%s\nedition=%s\nreference_month=%s\nlog=%s\nstatus=%s\n' "$RUN" "${REV:-none}" "$BUILD" "${EDITION:-none}" "$REF" "$LOG" "${STATUS:-unknown}" > collections/jobs/work/latest.txt
echo; echo "DONE in $(( $(date +%s) - t0 ))s. Built: $(echo "$OUT3" | grep -c ': built'), pending/held: $(echo "$OUT3" | grep -cE ': (PENDING|HELD)')."
echo "Change report: collections/jobs/work/builds/$BUILD/report.md"
echo "Chartbook:     $ROOT/collections/jobs/work/preview/library.html   (set NO_OPEN=1 to skip auto-open)"
echo "IDs saved to:  collections/jobs/work/latest.txt   Log: $LOG"
[[ -z "${NO_OPEN:-}" ]] && command -v open >/dev/null && open "$ROOT/collections/jobs/work/preview/library.html"

# PASS 1 ENDS HERE. This script only does the fast work (BLS API, seconds). The slow work that needs the CES flat files (a 5 to 10 minute download)
# is pass 2, a separate command, so the briefing charts are never held up by it. Between the two sits the intermediate step: today that is writing
# the briefing in the editor by hand; later it may be an automated script. Pass 2 does not depend on it, so pass 2 can run in a second terminal meanwhile.
echo; echo "PASS 1 DONE (API data and charts). Next:" | tee -a "$LOG"
echo "  Intermediate step (by hand for now): python3 -m editor --open jobs" | tee -a "$LOG"
echo "  Pass 2 (flat files, slow; safe to start now in another terminal): collections/jobs/scripts/release_flatfiles.sh $REF" | tee -a "$LOG"
(python3 -m editor questions notify) 2>/dev/null || true  # prints "N question(s) now have newer data: run ... refresh --all-stale"; runs nothing
exit 0
