#!/run/current-system/sw/bin/bash
# Focus the window that sent the most recent unfocused notification
# This script reads the queue stored by notification-handler.sh

NOTIF_QUEUE="/tmp/notification-queue-$USER"

# Check if we have any notifications in the queue
if [ ! -f "$NOTIF_QUEUE" ] || [ ! -s "$NOTIF_QUEUE" ]; then
    /run/current-system/sw/bin/notify-send "Focus Notification" "No unfocused notifications" -u low
    exit 0
fi

# Function to try focusing a window with given app info
try_focus() {
    local DESKTOP_ENTRY="$1"
    local APP_NAME="$2"

    # Strategy 1: Try app_id match (most reliable for Wayland apps)
    if [ -n "$DESKTOP_ENTRY" ]; then
        # Try exact match first
        if /run/current-system/sw/bin/swaymsg "[app_id=\"^${DESKTOP_ENTRY}$\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi

        # Try without anchors (partial match)
        if /run/current-system/sw/bin/swaymsg "[app_id=\"${DESKTOP_ENTRY}\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi

        # Some apps use lowercase in app_id but uppercase in desktop entry
        DESKTOP_LOWER=$(echo "$DESKTOP_ENTRY" | /run/current-system/sw/bin/tr '[:upper:]' '[:lower:]')
        if /run/current-system/sw/bin/swaymsg "[app_id=\"${DESKTOP_LOWER}\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi
    fi

    # Strategy 2: Try class match (for X11/XWayland apps)
    if [ -n "$DESKTOP_ENTRY" ]; then
        if /run/current-system/sw/bin/swaymsg "[class=\"${DESKTOP_ENTRY}\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi
    fi

    # Strategy 3: Try matching by title with app name
    if [ -n "$APP_NAME" ]; then
        if /run/current-system/sw/bin/swaymsg "[title=\".*${APP_NAME}.*\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi
    fi

    # Strategy 4: Try matching app_id with app name
    if [ -n "$APP_NAME" ]; then
        if /run/current-system/sw/bin/swaymsg "[app_id=\".*${APP_NAME}.*\"]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
            return 0
        fi
    fi

    return 1
}

# Process queue from newest to oldest (reverse order)
TEMP_QUEUE="${NOTIF_QUEUE}.processing"
/run/current-system/sw/bin/cp "$NOTIF_QUEUE" "$TEMP_QUEUE"

# Read queue in reverse (newest first) - using process substitution to avoid subshell
while IFS='|' read -r NOTIF_ID DESKTOP_ENTRY APP_NAME SUMMARY BODY URGENCY TIMESTAMP; do
    # Special handling for Claude Code notifications
    if [ "$APP_NAME" = "claude-code" ]; then
        # Look up the PID from the mapping file using the most recent entry
        CLAUDE_NOTIF_MAP="/tmp/claude-notification-map-$USER"
        if [ -f "$CLAUDE_NOTIF_MAP" ]; then
            # Get the PID from the most recent entry
            # Format: session_id|pid|cwd|timestamp
            TERMINAL_PID=$(/run/current-system/sw/bin/tail -1 "$CLAUDE_NOTIF_MAP" | /run/current-system/sw/bin/cut -d'|' -f2)

            if [ -n "$TERMINAL_PID" ]; then
                # Try to focus Alacritty window by PID
                if /run/current-system/sw/bin/swaymsg "[app_id=\"Alacritty\" pid=${TERMINAL_PID}]" focus 2>/dev/null | /run/current-system/sw/bin/grep -q '"success": true'; then
                    /run/current-system/sw/bin/grep -v "^${NOTIF_ID}|" "$TEMP_QUEUE" > "${TEMP_QUEUE}.new" || true
                    /run/current-system/sw/bin/mv "${TEMP_QUEUE}.new" "$NOTIF_QUEUE"
                    /run/current-system/sw/bin/rm -f "$TEMP_QUEUE"
                    exit 0
                fi
            fi
        fi
    fi

    # Normal notification handling (non-Claude Code)
    if try_focus "$DESKTOP_ENTRY" "$APP_NAME"; then
        # Success! Remove this notification from the queue
        /run/current-system/sw/bin/grep -v "^${NOTIF_ID}|" "$TEMP_QUEUE" > "${TEMP_QUEUE}.new" || true
        /run/current-system/sw/bin/mv "${TEMP_QUEUE}.new" "$NOTIF_QUEUE"
        /run/current-system/sw/bin/rm -f "$TEMP_QUEUE"
        exit 0
    fi
done < <(/run/current-system/sw/bin/tac "$NOTIF_QUEUE")

# If we got here, we couldn't focus any window
# Clean up temp file
/run/current-system/sw/bin/rm -f "$TEMP_QUEUE"
/run/current-system/sw/bin/notify-send "Focus Notification" "No matching windows found" -u low
