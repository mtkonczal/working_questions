#!/bin/bash
# OFFLINE. Writes the draft ECI briefing and the full "All ECI graphics" page from the saved story and the newest eligible build.
# Usage: collections/eci/scripts/preview.sh [--open]        (run from anywhere; the story is content/releases/pce/story.md)
cd "$(dirname "$0")/../../.." || exit 1
python3 -m editor preview --page eci --out collections/eci/work/preview || exit 1
echo "Briefing:         collections/eci/work/preview/index.html"
echo "All ECI graphics: collections/eci/work/preview/library.html"
[ "${1:-}" = "--open" ] && open collections/eci/work/preview/index.html
exit 0
