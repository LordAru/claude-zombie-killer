# claude-zombie-killer

A small macOS watchdog that kills orphaned `claude` CLI processes after they get stuck spinning a CPU core at 100%, draining your battery.

If you've ever closed a terminal window with [Claude Code](https://github.com/anthropics/claude-code) running inside, opened your laptop hours later, and noticed the fan blowing or the battery shockingly low — this is for you.

## The problem

Claude Code's CLI sometimes does not exit when its terminal disappears. Instead, the Node.js process is reparented to `launchd` (PPID becomes 1) and busy-waits at 100% CPU forever.

In one observed case the orphan ran for **7 days, 13 hours**, continuously burning a full performance core. On battery, that turns a 16-hour MacBook Pro into a 1-hour MacBook Pro.

### Symptoms

- Battery drains rapidly even when "nothing is running"
- Fan running on a quiet desktop
- `top` / Activity Monitor shows a `claude` process at ~99% CPU with a long elapsed time
- The process has `PPID=1` and is not attached to any visible terminal

You can confirm with:

```sh
ps -axo pid,ppid,etime,pcpu,comm | awk '$2==1 && $5=="claude"'
```

If that prints anything, you have a zombie.

### Root cause

When the controlling TTY is revoked (terminal closed, system slept, app crashed) the kernel begins returning `EBADF` / `EPIPE` on every read or write to stdin/stdout. Claude Code does not handle this case: the Node event loop keeps re-scheduling read attempts via `setImmediate`, which never yields, which never sleeps. The process is technically alive and "doing work" — it is just doing the same broken read in a tight loop, forever.

This is a known upstream bug:

- [anthropics/claude-code#22313 — 100% CPU spin after terminal disconnect (stdio revocation not handled)](https://github.com/anthropics/claude-code/issues/22313)
- [anthropics/claude-code#17522 — Process spins at 100% CPU after terminal disconnect (macOS)](https://github.com/anthropics/claude-code/issues/17522)
- [anthropics/claude-code#51860 — Orphaned claude-code CLI from ccd_session pegs CPU](https://github.com/anthropics/claude-code/issues/51860)
- [anthropics/claude-code#40706 — Desktop app leaves orphaned child processes at 100% CPU](https://github.com/anthropics/claude-code/issues/40706)

## What this repo does

A simple, conservative `launchd` watchdog. Every 10 minutes it scans for `claude` processes that satisfy **all three** conditions:

1. `PPID == 1` — orphaned to launchd (no live shell parent)
2. Elapsed time `>= 30 minutes` — long enough that it isn't a freshly started session
3. CPU usage `>= 50%` — actually burning, not idle

Anything matching all three gets `SIGTERM`, then `SIGKILL` after 5 seconds if it didn't budge. Everything is logged.

A normal Claude Code session attached to your shell has `PPID = your shell PID`, not 1, so it is **never** touched.

## Requirements

- macOS (uses `launchd`; no Linux/Windows support)
- A POSIX shell (the install script uses bash)

## Install

```sh
git clone https://github.com/LordAru/claude-zombie-killer.git
cd claude-zombie-killer
./install.sh
```

The installer:

- Copies `claude-zombie-killer.sh` to `~/.local/bin/`
- Renders `claude-zombie-killer.plist` to `~/Library/LaunchAgents/com.claude-zombie-killer.plist`
- Loads it with `launchctl load -w` so it starts at every login

The agent runs at low I/O priority and `nice 10`, so it won't compete with your actual work.

### Optional: shell aliases

For manual checks, source the alias file from your shell rc:

```sh
echo "source $(pwd)/shell-aliases.sh" >> ~/.zshrc
```

This adds:

- `claude-ps` — list every running `claude` process with runtime and CPU
- `claude-cleanup` — manually kill orphaned `claude` processes (same PPID=1 filter, no age/CPU thresholds — for when you want to clean up immediately)

## Verify it's running

```sh
launchctl list | grep claude-zombie
```

You should see:

```
<pid>   0       com.claude-zombie-killer
```

The first column is the last PID, second is the last exit status (0 means success). When the watchdog is idle between runs, the first column shows `-`.

The log lives at `~/Library/Logs/claude-zombie-killer.log` and gets entries only when something is actually killed.

## Uninstall

```sh
./uninstall.sh
```

Removes the LaunchAgent and the script. Old log files are left behind in `~/Library/Logs/`.

## Caveats and design choices

- **It does not fix the upstream bug.** It only mitigates the worst symptom (sustained CPU drain on battery). Report the bug upstream when you can.
- **A zombie can still burn ~50% of one core for up to 10 minutes** before the next watchdog tick catches it. On a 12-core M-series machine that is well under 5% of total CPU; battery impact is roughly 2–3% versus the 70%+ a multi-day zombie would cost.
- **Conservative on purpose.** The kill criteria are deliberately strict so that the watchdog never interferes with a working session. If you find yourself with a zombie that doesn't meet all three (e.g. a stuck process at 20% CPU), use `claude-cleanup` from the shell aliases.
- **No auto-update.** This is ~50 lines of shell. Pull updates manually with `git pull && ./install.sh`.

## Contributing

Issues and PRs welcome. Especially interesting:

- A version that tails the launchd log instead of polling
- Linux equivalent using systemd user units
- Tighter detection that catches stuck-but-not-orphaned cases without false positives

## License

MIT — see [LICENSE](LICENSE).
