#!/usr/bin/env bash

# Toggle Hyprzoom between a configured factor and off.
set -euo pipefail

factor="${1:-3}"

# Hyprzoom stores the live zoom factor under cursor:zoom_factor.
current=$(hyprctl -j getoption cursor:zoom_factor 2>/dev/null | jq -r '.float // .int // .str // empty' || true)
current=${current:-0}

# Treat anything above 1 as "zoomed".
if printf '%s\n' "$current" | awk '{exit !($1 > 1.0001)}'; then
    hyprzoom zoom 0
else
    hyprzoom zoom "$factor"
fi
