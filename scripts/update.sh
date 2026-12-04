#!/bin/sh
set -u
unset MALLOC_CONF QS_NO_RESPAWN

dir=${1:?}
repo=${2:?}
branch=${3:?}
status=${4:?}
url=${5:-https://github.com/$repo/archive/refs/heads/$branch.tar.gz}

say() { printf '%s\n' "$*" > "$status.tmp" && mv -f "$status.tmp" "$status"; }
fail() { say "error	$*"; exit 1; }

launch() {
    if ! { command -v hyprctl >/dev/null 2>&1 && { hyprctl eval 'hl.exec_cmd("quickshell")' 2>/dev/null | grep -qx ok \
            || hyprctl dispatch exec quickshell 2>/dev/null | grep -qx ok; }; }; then
        setsid -f quickshell >/dev/null 2>&1
    fi
}

answers() {
    for _ in $(seq 1 "$1"); do
        sleep 0.5
        quickshell ipc -p "$dir" call settings open >/dev/null 2>&1 && return 0
    done
    return 1
}

restart() {
    real=$(cd "$dir" 2>/dev/null && pwd -P)
    main=$(cd "${XDG_CONFIG_HOME:-$HOME/.config}/quickshell" 2>/dev/null && pwd -P)
    [ -n "$real" ] && [ "$real" = "$main" ] || return 0
    pid=${QS_PID:-}
    [ -n "$pid" ] || return 0
    kill "$pid" 2>/dev/null || return 0
    for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 0.3; done
    kill -0 "$pid" 2>/dev/null && kill -9 "$pid" 2>/dev/null
    launch
    answers 90 && return 0
    quickshell list -p "$dir" 2>/dev/null | grep -q Instance
}

open_terminal() {
    for t in ${TERMINAL:-} kitty foot alacritty wezterm ghostty konsole gnome-terminal xfce4-terminal xterm; do
        command -v "$t" >/dev/null 2>&1 || continue
        case "$t" in
            kitty|foot) "$t" "$@" ;;
            wezterm) wezterm start --always-new-process -- "$@" ;;
            gnome-terminal) gnome-terminal --wait -- "$@" ;;
            xfce4-terminal) xfce4-terminal --disable-server -x "$@" ;;
            *) "$t" -e "$@" ;;
        esac
        return 0
    done
    return 1
}

agent() { command -v pkexec >/dev/null 2>&1 && pgrep -u "$(id -u)" -f 'polkit.*agent|polkit-(gnome|kde|mate)|lxpolkit|lxqt-policykit' >/dev/null 2>&1; }

deps() {
    script="$dir/scripts/deps.sh"
    [ -f "$script" ] || return 0
    need=$(sh "$script" check 2>/dev/null)
    [ $? -eq 1 ] && [ -n "$need" ] || return 0
    list=$(printf '%s' "$need" | tr '\n' ' ')
    if agent && pkexec sh "$script" install -y >/dev/null 2>&1; then return 0; fi
    if ! open_terminal sh "$script" install -y --update; then
        command -v notify-send >/dev/null 2>&1 \
            && notify-send -a Quickshell "Missing packages" "Install them with ./install.sh: $list" || true
    fi
}

undo() {
    if [ -n "${before:-}" ]; then
        own=$(mktemp) || return 1
        if [ -f "$dir/theme.json" ]; then cp "$dir/theme.json" "$own" || return 1; fi
        git -C "$dir" reset -q --hard "$before"; code=$?
        if [ -s "$own" ]; then cp "$own" "$dir/theme.json"; fi
        rm -f "$own"
        return "$code"
    elif [ -f "${tmp:-/nonexistent}/old.tar" ]; then tar -xf "$tmp/old.tar" -C "$dir"
    else return 1
    fi
}

finish() {
    deps
    say "done	$1"
    if restart; then
        if command -v notify-send >/dev/null 2>&1; then
            notify-send -a Quickshell "Quickshell updated" "Your settings, avatar, wallpapers and themes were kept." || true
        fi
        exit 0
    fi
    if undo; then say "error	The new version did not start, the previous one was restored"
    else say "error	The new version did not start"
    fi
    launch
    exit 1
}

[ -f "$dir/shell.qml" ] || fail "Not a Quickshell folder"
say "running	$$"

if [ -d "$dir/.git" ]; then
    command -v git >/dev/null 2>&1 || fail "git is not installed"
    keep=""
    if [ -s "$dir/theme.json" ]; then
        keep=$(mktemp) || fail "Cannot create a temporary file"
        cp "$dir/theme.json" "$keep" || fail "Cannot save theme.json"
        git -C "$dir" ls-files --error-unmatch theme.json >/dev/null 2>&1 \
            && git -C "$dir" checkout -q -- theme.json 2>/dev/null
    fi
    old=$(git -C "$dir" rev-parse HEAD)
    stashed=0
    if ! git -C "$dir" diff --quiet HEAD 2>/dev/null; then
        git -C "$dir" stash push -q -m "before Quickshell update" 2>/dev/null && stashed=1
    fi
    out=$(git -C "$dir" pull --ff-only 2>&1); code=$?
    if [ "$stashed" = 1 ] && ! git -C "$dir" stash pop -q 2>/dev/null; then
        git -C "$dir" reset -q --hard HEAD
        command -v notify-send >/dev/null 2>&1 \
            && notify-send -a Quickshell "Local changes set aside" "They conflict with the update: git stash list" || true
    fi
    if [ -n "$keep" ]; then cp "$keep" "$dir/theme.json"; rm -f "$keep"; fi
    [ "$code" -eq 0 ] || fail "git pull failed: $(printf '%s' "$out" | tail -n 1)"
    [ "$stashed" = 1 ] || before=$old
    finish "$(git -C "$dir" rev-parse HEAD)"
fi

command -v curl >/dev/null 2>&1 || fail "curl is not installed"
tmp=$(mktemp -d) || fail "Cannot create a temporary folder"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' INT TERM HUP

curl -fsSL --retry 2 --connect-timeout 15 --max-time 300 "$url" -o "$tmp/src.tar.gz" \
    || fail "Download failed, check the connection"
mkdir "$tmp/new"
tar -xzf "$tmp/src.tar.gz" --strip-components=1 -C "$tmp/new" 2>/dev/null || fail "The download is damaged"
[ -f "$tmp/new/shell.qml" ] && [ -f "$tmp/new/VERSION" ] || fail "The download is incomplete"

(cd "$tmp/new" && find . -type f ! -path ./theme.json | sed 's|^\./||' | LC_ALL=C sort) > "$tmp/files"

{ cat "$tmp/files"; [ ! -f "$dir/.update-files" ] || cat "$dir/.update-files"; echo .update-files; } \
    | LC_ALL=C sort -u | (cd "$dir" && while IFS= read -r f; do
        case "$f" in ""|/*|*..*|theme.json|assets/avatar.*) continue ;; esac
        if [ -f "$f" ]; then printf '%s\n' "$f"; fi
    done) > "$tmp/had"
(cd "$dir" && tar -cf "$tmp/old.tar" -T "$tmp/had") || fail "Cannot save the current version"

if [ -f "$dir/.update-files" ]; then
    LC_ALL=C sort "$dir/.update-files" | LC_ALL=C comm -23 - "$tmp/files" | while IFS= read -r f; do
        case "$f" in ""|/*|*..*|theme.json|assets/avatar.*) continue ;; esac
        rm -f "$dir/$f"
        d=$(dirname "$f")
        while [ "$d" != "." ] && rmdir "$dir/$d" 2>/dev/null; do d=$(dirname "$d"); done
    done
fi

(cd "$tmp/new" && tar -cf - --exclude=./theme.json .) | (cd "$dir" && tar -xf -) \
    || fail "Cannot copy the new files"
cp "$tmp/files" "$dir/.update-files"

finish "$(cut -d' ' -f1 "$dir/VERSION")"
