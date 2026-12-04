#!/bin/sh
set -eu

SRC=$(cd "$(dirname "$0")/.." && pwd)
DEST=${1:-/etc/greetd/quickshell}
WALLPAPER=${2:-}

[ -d "$DEST" ] && [ -w "$DEST" ] || exit 0

put() {
    mkdir -p "$(dirname "$2")"
    cmp -s "$1" "$2" 2>/dev/null || cp "$1" "$2"
}

put "$SRC/greeter/shell.qml"    "$DEST/shell.qml"
put "$SRC/greeter/launch.sh"    "$DEST/launch.sh"

option() { hyprctl -j getoption "input:$1" 2>/dev/null | sed -n 's/.*"str": *"\([^"]*\)".*/\1/p' | head -n 1; }
layout=${KB_LAYOUT:-}
variant=${KB_VARIANT:-}
if [ -z "$layout" ] && command -v hyprctl >/dev/null 2>&1; then
    layout=$(option kb_layout) || true
    variant=$(option kb_variant) || true
fi
case "$layout$variant" in *[!A-Za-z0-9_,-]*) layout="" ;; esac
if [ -n "$layout" ]; then
    printf '%s\n%s\n' "$layout" "$variant" | cmp -s - "$DEST/keyboard" \
        || printf '%s\n%s\n' "$layout" "$variant" > "$DEST/keyboard"
fi

put "$SRC/lock/LoginView.qml"   "$DEST/lock/LoginView.qml"
put "$SRC/services/Theme.qml"   "$DEST/services/Theme.qml"
put "$SRC/widgets/LineIcon.qml" "$DEST/widgets/LineIcon.qml"
put "$SRC/widgets/LineIconClassic.qml" "$DEST/widgets/LineIconClassic.qml"
put "$SRC/services/Icons.qml"   "$DEST/services/Icons.qml"
for f in "$SRC"/assets/fonts/*.ttf; do put "$f" "$DEST/assets/fonts/$(basename "$f")"; done
if [ -s "$SRC/theme.json" ]; then put "$SRC/theme.json" "$DEST/theme.json"
else put "$SRC/theme.default.json" "$DEST/theme.json"; fi
for f in "$SRC"/themes/*.json; do put "$f" "$DEST/themes/$(basename "$f")"; done

found=""
for f in "$SRC/assets/avatar.png" "$SRC/assets/avatar.jpg" "$SRC/assets/avatar.jpeg"; do
    if [ -f "$f" ]; then put "$f" "$DEST/avatar"; found=1; break; fi
done
[ -n "$found" ] || rm -f "$DEST/avatar"

if [ -z "$WALLPAPER" ]; then
    WALLPAPER=$(sh "$SRC/scripts/wallpaper.sh" get) || true
fi
if [ -n "$WALLPAPER" ] && [ -f "$WALLPAPER" ]; then
    put "$WALLPAPER" "$DEST/wallpaper"
fi

chmod -R a+rX "$DEST" 2>/dev/null || true
