#!/bin/bash
# Release-day graphics pipeline. One command at 8:30 ET; no LLM step (prose is a separate pass that reads the handoff file).
#   scripts/release.sh cpi 2026-11                                  # real release: wait for BLS, build, publish, commit, push
#   scripts/release.sh cpi 2026-11 --rehearsal --no-wait --no-push  # practice: never publishes, writes latest.txt, commits or pushes
#   scripts/release.sh month-end 2026-12                            # month-end sweep of third-party inputs (after PCE)
# Flags: --rehearsal --no-wait --wait-timeout SEC --no-push --no-questions --dry-run. The dependency graph is collections/dependencies.yml;
# the steps are documented at the top of scripts/release.py. Handoff: work/release_handoff/<collection>-<period>.md
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
PY=editor/.venv/bin/python
[ -x "$PY" ] || { echo "Missing editor/.venv. One-time setup: python3 -m venv editor/.venv && editor/.venv/bin/pip install -r editor/requirements.txt" >&2; exit 2; }
# Hold off sleep for the whole release: -i blocks idle sleep, -s blocks system sleep on AC power. A closed lid on battery still sleeps the
# Mac (that is what stretched the December 10 question step to 17 minutes), so keep the lid open or the machine on power.
if command -v caffeinate >/dev/null 2>&1; then
  exec caffeinate -is "$PY" scripts/release.py "$@"
fi
exec "$PY" scripts/release.py "$@"
