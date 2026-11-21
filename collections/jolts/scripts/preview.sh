#!/bin/bash
# OFFLINE. Writes the draft JOLTS briefing and the full "All JOLTS graphics" page from the saved story and the newest eligible build.
# Usage: collections/jolts/scripts/preview.sh [--open]        (run from anywhere; the story is content/releases/jolts/story.md)
cd "$(dirname "$0")/../../.." || exit 1
python3 -m editor preview --page jolts --out collections/jolts/work/preview || exit 1
echo "Briefing:         collections/jolts/work/preview/index.html"
echo "All JOLTS graphics: collections/jolts/work/preview/library.html"
[ "${1:-}" = "--open" ] && open collections/jolts/work/preview/index.html
exit 0
