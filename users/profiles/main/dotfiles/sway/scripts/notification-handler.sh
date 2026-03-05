#!/run/current-system/sw/bin/bash
# SwayNC notification handler script
# Plays notification sounds and stores app info for focus-on-notification feature

# Play notification sound using PipeWire
# Try to use the freedesktop sound theme, fallback to system bell
SOUND_FILE="/run/current-system/sw/share/sounds/freedesktop/stereo/message.oga"

if [ -f "$SOUND_FILE" ]; then
    /run/current-system/sw/bin/pw-play "$SOUND_FILE" 2>/dev/null &
else
    # Fallback: try other common notification sound locations
    for sound in \
        "/run/current-system/sw/share/sounds/freedesktop/stereo/dialog-information.oga" \
        "/run/current-system/sw/share/sounds/freedesktop/stereo/bell.oga"; do
        if [ -f "$sound" ]; then
            /run/current-system/sw/bin/pw-play "$sound" 2>/dev/null &
            break
        fi
    done
fi

# Store notification metadata for focus-notification script
# SwayNC provides these environment variables:
# - SWAYNC_APP_NAME: Application name from notification
# - SWAYNC_DESKTOP_ENTRY: Desktop entry name (e.g., "firefox")
# - SWAYNC_ID: Notification ID
# - SWAYNC_URGENCY: Urgency level (low, normal, critical)

NOTIF_QUEUE="/tmp/notification-queue-$USER"

# Debug: log all notification details to see what we can work with
echo "$(/run/current-system/sw/bin/date): ID=$SWAYNC_ID | Desktop=$SWAYNC_DESKTOP_ENTRY | App=$SWAYNC_APP_NAME | Summary=$SWAYNC_SUMMARY | Body=$SWAYNC_BODY | Urgency=$SWAYNC_URGENCY" >> /tmp/swaync-debug.log

# Append notification to queue with format: id|desktop_entry|app_name|summary|body|urgency|timestamp
# Skip if no useful app information
if [ -n "$SWAYNC_DESKTOP_ENTRY" ] || [ -n "$SWAYNC_APP_NAME" ]; then
    TIMESTAMP=$(/run/current-system/sw/bin/date +%s)
    # Escape pipe characters in summary/body
    SUMMARY_CLEAN=$(echo "$SWAYNC_SUMMARY" | /run/current-system/sw/bin/tr '|' '/')
    BODY_CLEAN=$(echo "$SWAYNC_BODY" | /run/current-system/sw/bin/tr '|' '/' | /run/current-system/sw/bin/head -c 200)
    echo "${SWAYNC_ID}|${SWAYNC_DESKTOP_ENTRY}|${SWAYNC_APP_NAME}|${SUMMARY_CLEAN}|${BODY_CLEAN}|${SWAYNC_URGENCY}|${TIMESTAMP}" >> "$NOTIF_QUEUE"

    # Keep queue size reasonable - keep only last 20 notifications
    /run/current-system/sw/bin/tail -20 "$NOTIF_QUEUE" > "${NOTIF_QUEUE}.tmp" && /run/current-system/sw/bin/mv "${NOTIF_QUEUE}.tmp" "$NOTIF_QUEUE"
fi
