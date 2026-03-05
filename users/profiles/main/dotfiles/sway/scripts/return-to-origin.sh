#!/run/current-system/sw/bin/bash
# Return to saved origin workspace

ORIGIN_FILE="/tmp/sway-workspace-origin-$USER"

if [ ! -f "$ORIGIN_FILE" ] || [ ! -s "$ORIGIN_FILE" ]; then
    /run/current-system/sw/bin/notify-send "Workspace Breadcrumb" "No origin workspace saved" -u low
    exit 0
fi

ORIGIN_WS=$(/run/current-system/sw/bin/cat "$ORIGIN_FILE")
CURRENT_WS=$(/run/current-system/sw/bin/swaymsg -t get_workspaces | \
  /run/current-system/sw/bin/jq -r '.[] | select(.focused==true) | .name')

# Only switch if not already there
if [ "$CURRENT_WS" != "$ORIGIN_WS" ]; then
    /run/current-system/sw/bin/swaymsg "workspace $ORIGIN_WS"
fi
