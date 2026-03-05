#!/run/current-system/sw/bin/bash
# Claude Code Stop hook - fires when Claude finishes responding
# Sends a "done talking" notification

# Read JSON from stdin
INPUT=$(/run/current-system/sw/bin/cat)

# Extract fields from JSON using jq
SESSION_ID=$(echo "$INPUT" | /run/current-system/sw/bin/jq -r '.session_id // ""')

# Get the PID of the Alacritty terminal running this Claude Code session
# Walk up the process tree to find the Alacritty ancestor
find_alacritty_pid() {
    local current_pid=$$
    while [ "$current_pid" != "1" ] && [ -n "$current_pid" ]; do
        local cmd=$(/run/current-system/sw/bin/ps -p "$current_pid" -o comm= 2>/dev/null | /run/current-system/sw/bin/tr -d ' ')
        if [ "$cmd" = "alacritty" ]; then
            echo "$current_pid"
            return 0
        fi
        current_pid=$(/run/current-system/sw/bin/ps -p "$current_pid" -o ppid= 2>/dev/null | /run/current-system/sw/bin/tr -d ' ')
    done
    return 1
}
FOCUSED_PID=$(find_alacritty_pid)

# Send notification that Claude is done talking
/run/current-system/sw/bin/notify-send \
    -a "claude-code" \
    -u low \
    "Claude Code" \
    "Response complete"

# Store the session mapping with PID (use PWD since cwd not in Stop hook)
# Format: session_id|pid|cwd|timestamp
CLAUDE_NOTIF_MAP="/tmp/claude-notification-map-$USER"
TIMESTAMP=$(/run/current-system/sw/bin/date +%s)
CWD=$(/run/current-system/sw/bin/pwd)
echo "${SESSION_ID}|${FOCUSED_PID}|${CWD}|${TIMESTAMP}" >> "$CLAUDE_NOTIF_MAP"

# Keep only last 20 mappings
/run/current-system/sw/bin/tail -20 "$CLAUDE_NOTIF_MAP" > "${CLAUDE_NOTIF_MAP}.tmp" && /run/current-system/sw/bin/mv "${CLAUDE_NOTIF_MAP}.tmp" "$CLAUDE_NOTIF_MAP"
