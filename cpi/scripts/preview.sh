#!/bin/bash
# OFFLINE. Writes the draft CPI briefing and the full "All CPI graphics" page from the saved story and the newest eligible build.
# Usage: cpi/scripts/preview.sh [--open]        (run from anywhere; the story is content/updates/cpi/story.md)
cd "$(dirname "$0")/../.." || exit 1
python3 -m editor preview --page cpi --out cpi/work/preview || exit 1
echo "Briefing:        cpi/work/preview/index.html"
echo "All CPI graphics: cpi/work/preview/library.html"
[ "$1" = "--open" ] && open cpi/work/preview/index.html
exit 0
