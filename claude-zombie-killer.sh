#!/bin/bash
# claude-zombie-killer
#
# Detects and kills orphaned `claude` CLI processes that spin at 100% CPU
# after their parent terminal disappears.
#
# Background: when the controlling TTY is revoked (terminal closed, sleep,
# crash), Claude Code does not handle the EBADF/EPIPE returned by reads on
# the dead stdio file descriptors. The Node.js event loop ends up in a
# tight busy-wait, pegging one P-core at ~100% indefinitely. The process is
# reparented to launchd (PPID=1).
#
# This script identifies that exact pattern and terminates only those
# orphaned processes — never an active Claude session attached to a real
# shell.
#
# Upstream issues:
#   https://github.com/anthropics/claude-code/issues/22313
#   https://github.com/anthropics/claude-code/issues/17522
#   https://github.com/anthropics/claude-code/issues/51860

set -u

LOG="$HOME/Library/Logs/claude-zombie-killer.log"
MIN_AGE_SEC=1800   # 30 minutes
MIN_CPU=50         # percent of one core

ts() { date "+%Y-%m-%d %H:%M:%S"; }

etime_to_sec() {
    awk -v t="$1" 'BEGIN {
        d=0; h=0; m=0; s=0
        n=split(t, p1, "-")
        if (n == 2) { d=p1[1]; rest=p1[2] } else { rest=p1[1] }
        n=split(rest, p2, ":")
        if (n == 3) { h=p2[1]; m=p2[2]; s=p2[3] }
        else if (n == 2) { m=p2[1]; s=p2[2] }
        else { s=p2[1] }
        print d*86400 + h*3600 + m*60 + s
    }'
}

candidates=$(ps -axo pid=,ppid=,etime=,pcpu=,comm= | awk '$2 == 1 && $5 == "claude" { print $1, $3, $4 }')
[ -z "$candidates" ] && exit 0

while read -r pid etime cpu; do
    [ -z "$pid" ] && continue
    age=$(etime_to_sec "$etime")
    cpu_high=$(awk -v c="$cpu" -v m="$MIN_CPU" 'BEGIN { print (c+0 >= m) ? 1 : 0 }')

    if [ "$age" -ge "$MIN_AGE_SEC" ] && [ "$cpu_high" = "1" ]; then
        echo "$(ts) [WARN] zombie pid=$pid age=${age}s cpu=${cpu}% — SIGTERM" >> "$LOG"
        kill -TERM "$pid" 2>/dev/null
        sleep 5
        if kill -0 "$pid" 2>/dev/null; then
            echo "$(ts) [WARN] pid=$pid survived SIGTERM — SIGKILL" >> "$LOG"
            kill -KILL "$pid" 2>/dev/null
        else
            echo "$(ts) [INFO] pid=$pid exited cleanly" >> "$LOG"
        fi
    fi
done <<< "$candidates"

exit 0
