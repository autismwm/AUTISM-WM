#!/usr/bin/env bash
set -Eeuo pipefail
cd -- "$(dirname -- "$0")"
[[ -x zig-out/bin/autism-wm && -f VERSION ]] || { echo 'Build first'; exit 1; }
for f in /usr/bin/autism-wm /usr/local/bin/autism-wm "$HOME/.local/bin/autism-wm"; do
 if [[ -e "$f" ]]; then printf 'Existing executable: %s\n' "$f"; fi
done
if [[ -f /usr/share/autism-wm/VERSION ]]; then cat /usr/share/autism-wm/VERSION; fi
if [[ -e /usr/bin/autism-wm ]] && pacman -Qo /usr/bin/autism-wm >/dev/null 2>&1; then echo 'Existing binary is package-managed; remove or upgrade through its package manager first.'; exit 1; fi
sudo bash -s -- "$PWD" <<'ROOT'
set -Eeuo pipefail
src=$1
install -d -m 755 /var/backups
backup=$(mktemp -d /var/backups/autism-wm.XXXXXXXX)
for f in /usr/bin/autism-ai /usr/bin/autism-atmosphere /usr/bin/autism-search /usr/bin/autism-control /usr/bin/autism-wm /usr/bin/autism-wm-session /usr/share/autism-wm /usr/share/xsessions/autism-wm.desktop; do
 if [[ -e "$f" ]]; then cp -a --parents "$f" "$backup/"; fi
done
install -d /usr/share/autism-wm/wallpapers /usr/share/xsessions
atomic() { local tmp; tmp=$(mktemp "$(dirname "$2")/.autism-wm.XXXXXXXX"); install -m "$3" "$1" "$tmp"; mv -fT "$tmp" "$2"; }
atomic "$src/zig-out/bin/autism-wm" /usr/bin/autism-wm 755
atomic "$src/zig-out/bin/autism-search" /usr/bin/autism-search 755
atomic "$src/autism-control" /usr/bin/autism-control 755
atomic "$src/zig-out/bin/autism-ai" /usr/bin/autism-ai 755
atomic "$src/autism-atmosphere" /usr/bin/autism-atmosphere 755
atomic "$src/session.sh" /usr/bin/autism-wm-session 755
for f in VERSION autism.conf picom.conf; do atomic "$src/$f" "/usr/share/autism-wm/$f" 644; done
for f in "$src"/wallpapers/*.png; do atomic "$f" "/usr/share/autism-wm/wallpapers/${f##*/}" 644; done
printf '[Desktop Entry]\nName=Autism WM\nComment=Sensory-configurable X11 window manager\nExec=/usr/bin/autism-wm-session\nTryExec=/usr/bin/autism-wm-session\nType=Application\n' > "$backup/session.desktop"
atomic "$backup/session.desktop" /usr/share/xsessions/autism-wm.desktop 644
echo "System backup: $backup"
ROOT
cfg=${XDG_CONFIG_HOME:-$HOME/.config}/autism-wm
mkdir -p "$cfg"
for f in autism.conf picom.conf; do [[ -e "$cfg/$f" ]] || cp "$f" "$cfg/$f"; done
echo 'Installed. Existing user configuration preserved.'
echo 'Use exec /usr/bin/autism-wm-session in ~/.xinitrc after backing it up.'
echo 'Other detected binaries and source trees are not deleted.'
