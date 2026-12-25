#!/bin/bash
# Every data release runs through this one command, in three stages. The release skill (.claude/skills/release/SKILL.md) is the runbook.
#   scripts/release.sh jobs 2026-12 --wait-timeout 600     # 1. wait for the agency, build, show the charts on this Mac (nothing pushed)
#   scripts/release.sh fallback                            #    in the background: charts go out alone after 20 minutes if the text is stuck
#   scripts/release.sh check jobs                          # 2. test the updated story.md against the new data
#   scripts/release.sh finish jobs                         #    publish the text, commit, push (or stop and say why)
#   scripts/release.sh museum jobs                         # 3. museum.workingmacro.org
#   scripts/release.sh jobs 2026-11 --rehearsal --no-wait  # practice pull: never publishes, writes latest.txt, commits or pushes
#   scripts/release.sh month-end 2026-12                   # third-party inputs: no writeup, so it builds and pushes in one step
# Stage 1 is scripts/release.py (graph: collections/dependencies.yml); stages 2 and 3 are scripts/release_stages.py; the text rules are scripts/text_check.py.
set -euo pipefail
cd "$(dirname "$0")/.." || exit 1
PY=editor/.venv/bin/python
[ -x "$PY" ] || { echo "Missing editor/.venv. One-time setup: python3 -m venv editor/.venv && editor/.venv/bin/pip install -r editor/requirements.txt" >&2; exit 2; }
SCRIPT=scripts/release.py
case "${1:-}" in check|finish|fallback|museum) SCRIPT=scripts/release_stages.py ;; esac
# Hold off sleep for the whole release: -i blocks idle sleep, -s blocks system sleep on AC power. A closed lid on battery still sleeps the
# Mac (that is what stretched the December 10 question step to 17 minutes), so keep the lid open or the machine on power.
if command -v caffeinate >/dev/null 2>&1; then
  exec caffeinate -is "$PY" "$SCRIPT" "$@"
fi
exec "$PY" "$SCRIPT" "$@"
