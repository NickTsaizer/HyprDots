#!/bin/sh

# Emit a short layout code (e.g., EN, RU) for the active Hyprland keyboard.
# Uses jq for faster parsing; falls back to the first two letters of the keymap.

# Ensure hyprctl can find the running instance when Waybar launches it
if [ -z "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
  if [ -n "$XDG_RUNTIME_DIR" ] && [ -d "$XDG_RUNTIME_DIR/hypr" ]; then
    export HYPRLAND_INSTANCE_SIGNATURE="$(ls -1 "$XDG_RUNTIME_DIR/hypr" 2>/dev/null | head -n 1)"
  elif [ -d /tmp/hypr ]; then
    export HYPRLAND_INSTANCE_SIGNATURE="$(ls -1 /tmp/hypr 2>/dev/null | head -n 1)"
  fi
fi

raw=$(hyprctl -j devices 2>/dev/null || true)
keymap=$(printf '%s' "$raw" \
  | jq -r '((.keyboards[] | select(.main==true) | .active_keymap) // (.keyboards[0].active_keymap) // empty)' 2>/dev/null)

[ -n "$keymap" ] || { printf '{"text":"--"}\n'; exit 0; }

case "$keymap" in
  "English (US)"|"English (UK)"|"English (intl., with AltGr dead keys)") code="EN" ;;
  "Russian") code="RU" ;;
  "Ukrainian") code="UK" ;;
  "German") code="DE" ;;
  "French") code="FR" ;;
  "Spanish") code="ES" ;;
  *) code=$(printf '%s' "$keymap" | sed 's/_/ /g' | awk '{print toupper(substr($1,1,2))}') ;;
esac

printf '{"text":"%s"}\n' "$code"
