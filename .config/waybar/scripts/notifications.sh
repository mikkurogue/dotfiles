#!/usr/bin/env bash
# swaync notification counter for waybar.
# Streams live updates from swaync and self-heals if swaync restarts.

BELL_ON='󰂚'
BELL_OFF='󰂛'

emit() {
    # $1 = a JSON status line from `swaync-client -s`
    local count dnd
    count=$(printf '%s' "$1" | jq -r '.count // 0' 2>/dev/null)
    dnd=$(printf '%s' "$1" | jq -r '.dnd // false' 2>/dev/null)
    case "$count" in '' | *[!0-9]*) count=0 ;; esac

    if [ "$dnd" = "true" ]; then
        printf '{"text":"%s","tooltip":"Do Not Disturb","class":"dnd"}\n' "$BELL_OFF"
    elif [ "$count" -gt 0 ]; then
        printf '{"text":"%s %d","tooltip":"%d unread notification(s)","class":"active"}\n' "$BELL_ON" "$count" "$count"
    else
        printf '{"text":"%s","tooltip":"No notifications","class":"empty"}\n' "$BELL_OFF"
    fi
}

while true; do
    swaync-client -sw -s 2>/dev/null | while IFS= read -r line; do
        [ -n "$line" ] && emit "$line"
    done
    # stream ended — swaync probably restarted; pause and reconnect
    sleep 2
done
