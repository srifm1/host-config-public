#!/run/current-system/sw/bin/bash
# Execute navigation command, then save DESTINATION workspace as origin
# Usage: navigate-and-save-origin.sh <command> [args...]

ORIGIN_FILE="/tmp/sway-workspace-origin-$USER"

# Execute the navigation command first
"$@"

# Now get the NEW (destination) workspace and save as origin
DEST_WS=$(/run/current-system/sw/bin/swaymsg -t get_workspaces | \
  /run/current-system/sw/bin/jq -r '.[] | select(.focused==true) | .name')

if [ -n "$DEST_WS" ]; then
    echo "$DEST_WS" > "${ORIGIN_FILE}.tmp"
    /run/current-system/sw/bin/mv "${ORIGIN_FILE}.tmp" "$ORIGIN_FILE"
fi
