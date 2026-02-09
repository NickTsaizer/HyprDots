#!/usr/bin/env bash
set -euo pipefail

CONF="${1:-$HOME/.config/hypr/hyprpaper.conf}"

if [[ ! -f "$CONF" ]]; then
  echo "hyprpaper config not found: $CONF" >&2
  exit 1
fi

cmd=(swaybg)
while IFS= read -r line; do
  # Expect lines like: wallpaper = DP-1,/path/to/image.png
  if [[ "$line" =~ ^[[:space:]]*wallpaper[[:space:]]*=[[:space:]]*([^,]*),(.*)$ ]]; then
    monitor="${BASH_REMATCH[1]}"
    image="${BASH_REMATCH[2]}"

    # Skip description-based entries; swaybg needs output names (e.g., DP-1)
    [[ -z "$monitor" || "$monitor" =~ ^desc: ]] && continue
    [[ ! -f "$image" ]] && continue

    cmd+=(-o "$monitor" -i "$image" -m fill)
  fi
done < "$CONF"

# Nothing to do if no valid entries were parsed
if (( ${#cmd[@]} == 1 )); then
  echo "No wallpapers parsed from $CONF" >&2
  exit 0
fi

# Replace any existing swaybg to avoid multiple instances
pkill -x swaybg >/dev/null 2>&1 || true

exec "${cmd[@]}"
