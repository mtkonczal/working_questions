#!/bin/bash
# OFFLINE. Writes the draft CPI briefing and the full "All CPI graphics" page from the saved story and the newest eligible build.
# Usage: collections/cpi/scripts/preview.sh [--open]        (run from anywhere; the story is content/releases/cpi/story.md)
cd "$(dirname "$0")/../../.." || exit 1
python3 -m editor preview --page cpi --out collections/cpi/work/preview || exit 1
echo "Briefing:        collections/cpi/work/preview/index.html"
echo "All CPI graphics: collections/cpi/work/preview/library.html"
[ "$1" = "--open" ] && open collections/cpi/work/preview/index.html
exit 0
