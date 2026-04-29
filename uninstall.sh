#!/bin/bash
# Remove the Claude Code zombie-killer watchdog.
set -euo pipefail

LABEL="com.claude-zombie-killer"
SCRIPT_DST="$HOME/.local/bin/claude-zombie-killer.sh"
PLIST_DST="$HOME/Library/LaunchAgents/$LABEL.plist"

if [ -f "$PLIST_DST" ]; then
    echo "Unloading LaunchAgent"
    launchctl unload "$PLIST_DST" 2>/dev/null || true
    rm -f "$PLIST_DST"
fi

if [ -f "$SCRIPT_DST" ]; then
    echo "Removing script"
    rm -f "$SCRIPT_DST"
fi

echo "Done. Logs in ~/Library/Logs/claude-zombie-killer*.log were left in place."
