#!/usr/bin/env bash
# RAM usage for waybar as "used/total" with auto K/M/G units.

fmt() {
    # $1 = size in KiB
    awk -v k="$1" 'BEGIN {
        if (k >= 1048576)   printf "%.1fG", k / 1048576
        else if (k >= 1024) printf "%.0fM", k / 1024
        else                printf "%dK", k
    }'
}

read -r total avail < <(awk '/^MemTotal:/ {t=$2} /^MemAvailable:/ {a=$2} END {print t, a}' /proc/meminfo)
used=$((total - avail))
pct=$((used * 100 / total))

class=normal
[ "$pct" -ge 75 ] && class=warning
[ "$pct" -ge 90 ] && class=critical

printf '{"text":"󰍛 %s/%s","tooltip":"RAM: %s / %s (%d%%)","class":"%s","percentage":%d}\n' \
    "$(fmt "$used")" "$(fmt "$total")" "$(fmt "$used")" "$(fmt "$total")" "$pct" "$class" "$pct"
