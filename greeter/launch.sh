#!/bin/sh
dest=$1
base=$(mktemp -d /tmp/quickshell-greeter.XXXXXX) || exit 1
export XDG_CACHE_HOME="$base/cache" XDG_STATE_HOME="$base/state"
mkdir -p "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
layout=$(sed -n 1p "$dest/keyboard" 2>/dev/null)
variant=$(sed -n 2p "$dest/keyboard" 2>/dev/null)
export XKB_DEFAULT_LAYOUT="${layout:-us}" XKB_DEFAULT_VARIANT="$variant"
blank() { printf '\033[30;40m\033[2J\033[3J\033[H\033[?25l'; }
blank
try=0
while [ "$try" -lt 3 ]; do
    try=$((try + 1))
    export QS_GREETER_READY="$XDG_STATE_HOME/ready-$try"
    i=0
    while [ "$i" -lt 50 ] && ! ls /dev/dri/card* >/dev/null 2>&1; do sleep 0.2; i=$((i + 1)); done
    cage -s -d -- quickshell -p "$dest" >"$XDG_STATE_HOME/greeter.log" 2>&1 &
    pid=$!
    i=0
    while [ "$i" -lt 100 ] && [ ! -e "$QS_GREETER_READY" ] && kill -0 "$pid" 2>/dev/null; do sleep 0.2; i=$((i + 1)); done
    if [ -e "$QS_GREETER_READY" ]; then
        wait "$pid" && { blank; exit 0; }
    else
        kill "$pid" 2>/dev/null; sleep 1; kill -9 "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    fi
    sleep 1
done
exit 1
