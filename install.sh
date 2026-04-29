#!/bin/bash
# Install the Claude Code zombie-killer watchdog.
set -euo pipefail

if [ "$(uname)" != "Darwin" ]; then
    echo "Error: this watchdog is macOS-only (uses launchd)." >&2
    exit 1
fi

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
BIN_DIR="$HOME/.local/bin"
LAUNCH_DIR="$HOME/Library/LaunchAgents"
LOG_DIR="$HOME/Library/Logs"
LABEL="com.claude-zombie-killer"
SCRIPT_DST="$BIN_DIR/claude-zombie-killer.sh"
PLIST_DST="$LAUNCH_DIR/$LABEL.plist"

mkdir -p "$BIN_DIR" "$LAUNCH_DIR" "$LOG_DIR"

echo "Installing script to $SCRIPT_DST"
install -m 0755 "$REPO_DIR/claude-zombie-killer.sh" "$SCRIPT_DST"

echo "Rendering LaunchAgent to $PLIST_DST"
sed "s|__HOME__|$HOME|g" "$REPO_DIR/claude-zombie-killer.plist" > "$PLIST_DST"

if launchctl list | grep -q "$LABEL"; then
    echo "Reloading existing LaunchAgent"
    launchctl unload "$PLIST_DST" 2>/dev/null || true
fi

echo "Loading LaunchAgent"
launchctl load -w "$PLIST_DST"

echo
echo "Installed. The watchdog now runs every 10 minutes."
echo "  Script:      $SCRIPT_DST"
echo "  LaunchAgent: $PLIST_DST"
echo "  Log:         $LOG_DIR/claude-zombie-killer.log"
echo
echo "To uninstall: $REPO_DIR/uninstall.sh"
echo "Optional shell aliases: source $REPO_DIR/shell-aliases.sh in your .zshrc/.bashrc"
