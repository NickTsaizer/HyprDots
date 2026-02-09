#!/usr/bin/env bash

# Move AmneziaVPN to the corner after a short delay so it doesn't grab the layout immediately.

move_target="80% 6%"

hyprctl -q subscribe openwindow openwindowv2 | while read -r line; do
    addr=$(jq -r 'select((.[0]=="openwindow" or .[0]=="openwindowv2") and .[1].class=="AmneziaVPN") | .[1].address' <<< "$line")
    [ -z "$addr" ] && continue

    (
        sleep 1
        current=$(hyprctl -j activewindow 2>/dev/null | jq -r '.address // empty')
        hyprctl --batch "dispatch focuswindow address:$addr; dispatch movewindowpixel exact ${move_target}" >/dev/null
        if [ -n "$current" ]; then
            hyprctl dispatch focuswindow address:"$current" >/dev/null
        fi
    ) &
done
