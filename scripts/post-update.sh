#!/bin/sh
set -u
unset MALLOC_CONF QS_NO_RESPAWN

dir=$(cd "$(dirname "$0")/.." && pwd)
state="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell-post-update"
has() { command -v "$1" >/dev/null 2>&1; }
mark() { [ -f "$state" ] && grep -qxF "$1" "$state"; }
save() {
    mkdir -p "$(dirname "$state")"
    { [ -f "$state" ] && grep -v "^${1%% *} " "$state"; printf '%s\n' "$1"; } > "$state.tmp"
    mv -f "$state.tmp" "$state"
}

version=$(sed -n 's/^  "version": *"\([^"]*\)".*/\1/p' "$dir/vscode/quickshell-theme-sync/package.json" | head -n 1)
if [ -n "$version" ] && ! mark "vscode $version"; then
    found=""
    for e in "$HOME"/.vscode*/extensions "$HOME"/.cursor/extensions "$HOME"/.windsurf*/extensions \
            "$HOME"/.positron/extensions "$HOME"/.kiro/extensions "$HOME"/.trae/extensions "$HOME"/.void*/extensions \
            "$HOME"/.antigravity/extensions "$HOME"/.local/share/code-server/extensions \
            "$HOME"/.var/app/*/data/*/extensions; do
        for x in "$e"/local.quickshell-theme-sync-*; do [ -d "$x" ] && found=1; done
    done
    if [ -z "$found" ] || sh "$dir/scripts/vscode.sh" --update >/dev/null 2>&1; then save "vscode $version"; fi
fi

if grep -qs '/usr/local/bin/quickshell-greeter' /etc/greetd/config.toml \
        && ! grep -qs 'launch.sh' /usr/local/bin/quickshell-greeter \
        && ! mark "greeter 2" \
        && ! grep -Eqs '"loginScreen"[[:space:]]*:[[:space:]]*false' "$dir/theme.json"; then
    save "greeter 2"
    if ! { has pkexec && pkexec sh "$dir/greeter/install.sh" --enable -y --user "$(id -un)" >/dev/null 2>&1; }; then
        has notify-send && notify-send -a Quickshell "Login screen" "To finish its update run: sudo $dir/greeter/install.sh"
    fi
fi
exit 0
