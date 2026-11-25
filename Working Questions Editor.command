#!/bin/bash
# Double-click to start the Working Questions editor and open it in your browser (the main page: every release and question).
# From a terminal:  "./Working Questions Editor.command" jobs   opens the Jobs page directly.
# If it is already running this just opens the existing one. Close the window or press Ctrl-C to stop.
cd "$(dirname "$0")" || exit 1
exec python3 -m editor --open "$@"
