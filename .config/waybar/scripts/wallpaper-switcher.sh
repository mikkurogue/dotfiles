#!/usr/bin/env bash
# Cycles wallpapers in ~/Pictures/wps using awww.

WP_DIR="$HOME/Pictures/wps"
STATE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/waybar-current-wallpaper"

mapfile -t wps < <(find -L "$WP_DIR" -maxdepth 1 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \) | sort)

if [[ ${#wps[@]} -eq 0 ]]; then
    echo '{"text": "󰸉", "tooltip": "No wallpapers in '"$WP_DIR"'"}'
    exit 0
fi

current=""
[[ -f "$STATE_FILE" ]] && current=$(cat "$STATE_FILE")

current_idx=-1
for i in "${!wps[@]}"; do
    [[ "${wps[$i]}" == "$current" ]] && { current_idx=$i; break; }
done

case "${1:-}" in
    --next)
        next="${wps[$(( (current_idx + 1) % ${#wps[@]} ))]}"
        awww img "$next" --transition-type grow
        mkdir -p "$(dirname "$STATE_FILE")"
        echo "$next" > "$STATE_FILE"
        ;;
    *)
        name="unknown"
        [[ -n "$current" ]] && name=$(basename "$current")
        echo "{\"text\": \"󰸉\", \"tooltip\": \"Wallpaper: $name\nClick to switch\", \"class\": \"theme-switcher\"}"
        ;;
esac
