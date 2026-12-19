#!/usr/bin/env bash
set -Eeuo pipefail
cd -- "$(dirname -- "$0")"
cfg=${XDG_CONFIG_HOME:-$HOME/.config}/autism-wm
mkdir -p "$cfg"
if [[ -f "$cfg/picom.conf" ]]; then
    cp -a "$cfg/picom.conf" "$cfg/picom.conf.pre-1.2.0.$(date +%s)"
fi
cp picom.conf "$cfg/picom.conf"
echo 'Compositor configuration updated. Restart your X session.'
