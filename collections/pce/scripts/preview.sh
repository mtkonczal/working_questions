#!/bin/bash
# OFFLINE. Writes the draft PCE briefing and the full "All PCE graphics" page from the saved story and the newest eligible build.
# Usage: collections/pce/scripts/preview.sh [--open]        (run from anywhere; the story is content/releases/pce/story.md)
cd "$(dirname "$0")/../../.." || exit 1
python3 -m editor preview --page pce --out collections/pce/work/preview || exit 1
echo "Briefing:         collections/pce/work/preview/index.html"
echo "All PCE graphics: collections/pce/work/preview/library.html"
[ "${1:-}" = "--open" ] && open collections/pce/work/preview/index.html
exit 0
