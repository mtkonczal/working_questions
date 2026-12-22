#!/usr/bin/env bash
# Jobs day PASS 2 (slow): everything that needs the CES flat files rather than the BLS API. The download alone can take 5 to 10 minutes.
# Run it after pass 1 (collections/jobs/scripts/release.sh), which is fast and builds the briefing charts. START IT MANUALLY.
#
# Usage (from anywhere):
#   collections/jobs/scripts/release_flatfiles.sh <reference-month YYYY-MM>
# Example:
#   collections/jobs/scripts/release_flatfiles.sh 2026-10
#
# It needs pass 1 to have finished for the same reference month: each step is checked against that jobs run, so a question page can never
# show a different payroll vintage than the jobs briefing. It does not need the briefing text, so it can run while you write.
# Steps are independent: one failing does not stop the next. Never overwrites anything: every step creates a new immutable run/build.
# To add a flat-file step, add one `flat_step` line in the STEPS section below. The step's command receives JOBS_RUN in its environment.

set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"; cd "$ROOT"
REF="${1:-}"
if [[ ! "$REF" =~ ^[0-9]{4}-[0-9]{2}$ ]]; then echo "usage: collections/jobs/scripts/release_flatfiles.sh <reference-month YYYY-MM>"; exit 2; fi
if [[ -z "${BLS_CONTACT_EMAIL:-}" ]] && ! grep -qs "^BLS_CONTACT_EMAIL" "$HOME/.Renviron"; then echo "BLS_CONTACT_EMAIL is not set (environment or ~/.Renviron). Stopping."; exit 2; fi

# Pass 1 must have produced a complete jobs run for this reference month.
JL=collections/jobs/work/latest.txt
if [[ ! -f "$JL" ]] || ! grep -qx "reference_month=$REF" "$JL"; then
  echo "STOP: pass 1 has not run for $REF (collections/jobs/work/latest.txt says: $(sed -n 's/^reference_month=//p' "$JL" 2>/dev/null || echo nothing)). Run collections/jobs/scripts/release.sh $REF first."; exit 2; fi
JOBS_RUN=$(sed -n 's/^run=//p' "$JL"); JOBS_STATUS=$(sed -n 's/^status=//p' "$JL")
if [[ -n "$JOBS_STATUS" && "$JOBS_STATUS" != *complete* ]]; then
  echo "STOP: the pass 1 jobs run $JOBS_RUN is '$JOBS_STATUS', not complete (BLS may still be posting). Re-run pass 1, then this."; exit 2; fi

mkdir -p collections/jobs/work/release_logs; LOG="collections/jobs/work/release_logs/flatfiles_${REF}_$(date -u +%Y%m%dT%H%M%SZ).log"
t0=$(date +%s); FAILED=()
echo "Pass 2 for $REF against jobs run $JOBS_RUN" | tee -a "$LOG"
flat_step() {   # flat_step "<name>" <command...>
  local name="$1"; shift; local s0=$(date +%s)
  printf '\n== %s ==\n' "$name" | tee -a "$LOG"
  JOBS_RUN="$JOBS_RUN" NO_NOTIFY=1 "$@" 2>&1 | tee -a "$LOG"; local rc=${PIPESTATUS[0]}
  echo "== $name: $(( $(date +%s) - s0 ))s (exit $rc)" | tee -a "$LOG"
  [[ $rc -ne 0 ]] && FAILED+=("$name (exit $rc)")
  return 0
}

# ---- STEPS (each needs the CES flat files) ----
# Save a shared 2018+ CES flat-file RDS (under gitignored collections/jobs/scratch/) so downstream flat-file steps reuse the download.
CES_RDS="collections/jobs/scratch/ces_${REF}.rds"

# Immigration and jobs question: flat-file pull, payroll cross-check against the jobs run (exit 3 = mismatch, nothing built), build.
flat_step "Immigration collection" env CES_RDS_OUT="$CES_RDS" collections/immigration/scripts/release.sh "$REF"

# CES Industry Explorer Lab: rebuild ces_explorer.json from the shared CES flat-file RDS (or --refresh fallback) and republish when status is published.
update_ces_industry_lab() {
  if [[ -f "$CES_RDS" ]]; then
    Rscript content/lab/ces-industry-explorer/scripts/build_data.R --ces-rds "$CES_RDS" || return $?
  else
    echo "Shared CES RDS not found at $CES_RDS; falling back to --refresh."
    Rscript content/lab/ces-industry-explorer/scripts/build_data.R --refresh || return $?
  fi
  Rscript content/lab/ces-industry-explorer/tests/run_tests.R --release --expected-headline "$REF" || return $?
  if grep -Eq '^status:[[:space:]]*published' content/lab/ces-industry-explorer/lab.yml; then
    python3 -m editor lab publish ces-industry-explorer
  else
    echo "Skipping lab publish for ces-industry-explorer (status is not 'published' in lab.yml)."
  fi
}
flat_step "CES Industry Explorer Lab" update_ces_industry_lab
# Add further flat-file steps here.
# -----------------------------------------------

echo | tee -a "$LOG"
if [[ ${#FAILED[@]} -gt 0 ]]; then
  echo "PASS 2 FINISHED WITH FAILURES in $(( $(date +%s) - t0 ))s:" | tee -a "$LOG"; printf '  %s\n' "${FAILED[@]}" | tee -a "$LOG"
  echo "Pages that depend on a failed step keep their previous data. Log: $LOG"
else
  echo "PASS 2 DONE in $(( $(date +%s) - t0 ))s. Log: $LOG" | tee -a "$LOG"
  echo "== Refresh stale questions ==" | tee -a "$LOG"
  python3 -m editor questions refresh --all-stale 2>&1 | tee -a "$LOG" || true
fi
[[ ${#FAILED[@]} -eq 0 ]]
