# Optional shell aliases for manual zombie inspection / cleanup.
# Source from your ~/.zshrc or ~/.bashrc:
#     source /path/to/claude-zombie-killer/shell-aliases.sh

# Show all running claude processes with runtime + CPU.
alias claude-ps='ps -axo pid,ppid,etime,pcpu,pmem,comm | awk "NR==1 || /claude/" | grep -v awk'

# Manually kill orphaned (PPID=1) claude processes.
claude-cleanup() {
    local pids
    pids=$(ps -axo pid=,ppid=,comm= | awk '$2==1 && $3=="claude" {print $1}')
    if [ -z "$pids" ]; then
        echo "No orphaned claude processes found."
        return 0
    fi
    echo "Killing orphaned claude PIDs: $pids"
    echo "$pids" | xargs kill -TERM 2>/dev/null
    sleep 3
    echo "$pids" | xargs -I{} sh -c 'kill -0 {} 2>/dev/null && kill -KILL {}' 2>/dev/null
    echo "Done."
}
