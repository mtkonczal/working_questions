#!/bin/bash
# OFFLINE. Writes the draft GDP briefing and the full "All GDP graphics" page from the saved story and the newest eligible build.
# Usage: collections/gdp/scripts/preview.sh [--open]        (run from anywhere; the story is content/releases/gdp/story.md)
cd "$(dirname "$0")/../../.." || exit 1
python3 -m editor preview --page gdp --out collections/gdp/work/preview || exit 1
echo "Briefing:         collections/gdp/work/preview/index.html"
echo "All GDP graphics: collections/gdp/work/preview/library.html"
[ "${1:-}" = "--open" ] && open collections/gdp/work/preview/index.html
exit 0
