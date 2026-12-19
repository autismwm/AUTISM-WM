#!/usr/bin/env bash
set -euo pipefail
out=$1; src=$2; prefix=$3
cd "$src"
for b in autism-wm autism-search autism-ai; do
  test -s "zig-out/bin/$b"
  install -Dm755 "zig-out/bin/$b" "$out/bin/$b"
done
for b in autism-control autism-atmosphere; do
  install -Dm755 "$b" "$out/bin/$b"
done
install -Dm755 session.sh "$out/bin/autism-wm-session"
for f in VERSION autism.conf picom.conf; do install -Dm644 "$f" "$out/share/autism-wm/$f"; done
install -d "$out/share/autism-wm/wallpapers" "$out/share/xsessions"
install -m644 wallpapers/*.png "$out/share/autism-wm/wallpapers/"
for f in "$out/bin/autism-wm-session" "$out/bin/autism-atmosphere" "$out/bin/autism-control"; do
  sed -i "s|/usr/share/autism-wm|$prefix/share/autism-wm|g; s|/usr/bin/autism-|$prefix/bin/autism-|g; s|/usr/bin/picom|picom|g" "$f"
done
printf '[Desktop Entry]\nName=Autism WM\nExec=%s/bin/autism-wm-session\nTryExec=%s/bin/autism-wm-session\nType=Application\n' "$prefix" "$prefix" > "$out/share/xsessions/autism-wm.desktop"
if [[ -f LICENSE ]]; then install -Dm644 LICENSE "$out/share/licenses/autism-wm/LICENSE"; fi
