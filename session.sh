#!/usr/bin/env bash
set -eu
base=/usr/share/autism-wm
cfg=${XDG_CONFIG_HOME:-$HOME/.config}/autism-wm
mkdir -p "$cfg"
[[ -f "$cfg/autism.conf" ]] || cp "$base/autism.conf" "$cfg/autism.conf"
[[ -f "$cfg/picom.conf" ]] || cp "$base/picom.conf" "$cfg/picom.conf"
wallpaper="$base/wallpapers/serenity.png"
[[ ! -f "$cfg/wallpaper" ]] || IFS= read -r wallpaper < "$cfg/wallpaper" || true
if [[ ! -f "$wallpaper" || "$wallpaper" == "$base/wallpapers/midnight.png" ]]; then wallpaper="$base/wallpapers/serenity.png"; fi
/usr/bin/autism-atmosphere "$wallpaper" --prepare || true
# The WM sets its root background at startup, so apply wallpaper after startup.
/usr/bin/picom --config "$cfg/picom.conf" &
compositor=$!
trap 'kill "$compositor" 2>/dev/null || true' EXIT
cd "$cfg"
/usr/bin/autism-wm &
wm=$!
(sleep 1; if [[ -f "$wallpaper" ]]; then feh --no-fehbg --bg-fill "$wallpaper"; fi) &
trap 'kill "$wm" 2>/dev/null || true' TERM INT
wait "$wm"
