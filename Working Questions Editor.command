#!/bin/bash
# Double-click (or run) to start the Working Questions editor and open it in your browser.
# If it is already running, this just opens the existing one. Close the Terminal window (or press Ctrl-C) to stop it.
cd "$(dirname "$0")" || exit 1
exec python3 -m editor --page jobs --open
