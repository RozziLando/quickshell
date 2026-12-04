#!/bin/sh
set -eu

SRC=$(cd "$(dirname "$0")/.." && pwd)
DEFAULT_DEST=/etc/greetd/quickshell
DEST=${DEST:-$DEFAULT_DEST}
SESSION_BIN=/usr/local/bin/quickshell-hyprland-session
GREETER_BIN=/usr/local/bin/quickshell-greeter
QUIET_CONF=/etc/sysctl.d/20-quickshell-quiet-console.conf
DRY=0
YES=0
MODE=""
USER_NAME=""
WALLPAPER=""

usage() {
    printf '%s\n' \
        "Quickshell login screen (greetd + cage): Arch, Debian, Ubuntu, Fedora, RHEL." \
        "" \
        "  sudo greeter/install.sh [options] [wallpaper]" \
        "" \
        "Installs greetd and cage, copies the login screen to $DEFAULT_DEST," \
        "writes /etc/greetd/config.toml, disables the current display manager" \
        "(sddm, gdm, lightdm, ly...) and enables greetd: the login screen is" \
        "used from the next boot." \
        "" \
        "  --remove      remove it and bring back the previous login (display manager or tty)" \
        "  --enable      install it even if \"loginScreen\" is false in theme.json" \
        "  --user NAME   user shown on the login screen (default: the one running sudo)" \
        "  --dry-run     print what would be done, change nothing" \
        "  -y, --yes     do not ask for confirmation" \
        "  -h, --help    this help" \
        "" \
        "Preview without root: DEST=/tmp/preview greeter/install.sh, then qs -p /tmp/preview"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --user) USER_NAME=${2:-}; shift ;;
        --user=*) USER_NAME=${1#--user=} ;;
        --dry-run) DRY=1 ;;
        -y|--yes) YES=1 ;;
        --remove) MODE=remove ;;
        --enable) MODE=install ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $1 (see --help)"; exit 1 ;;
        *) WALLPAPER=$1 ;;
    esac
    shift
done

PREVIEW=0
[ "$DEST" != "$DEFAULT_DEST" ] && PREVIEW=1

if [ "$PREVIEW" = 0 ] && [ "$DRY" = 0 ] && [ "$(id -u)" -ne 0 ]; then
    set --
    [ -n "$USER_NAME" ] && set -- "$@" --user "$USER_NAME"
    [ "$YES" = 1 ] && set -- "$@" -y
    [ "$MODE" = remove ] && set -- "$@" --remove
    [ "$MODE" = install ] && set -- "$@" --enable
    [ -n "$WALLPAPER" ] && set -- "$@" "$WALLPAPER"
    exec sudo sh "$0" "$@"
fi

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '    \033[33m! %s\033[0m\n' "$*"; }
run() {
    if [ "$DRY" = 1 ]; then printf '    + %s\n' "$*"; else "$@"; fi
}
write() {
    if [ "$DRY" = 1 ]; then
        printf '    + write %s:\n' "$1"
        sed 's/^/        | /'
    else
        cat > "$1"
    fi
}

[ -n "$USER_NAME" ] || USER_NAME=${SUDO_USER:-}
[ -n "$USER_NAME" ] || [ "$(id -u)" -eq 0 ] || USER_NAME=$(id -un)
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = root ]; then
    echo "Which user should log in? Run it with sudo from your user, or pass --user NAME."
    exit 1
fi
if ! getent passwd "$USER_NAME" >/dev/null 2>&1; then
    echo "User $USER_NAME does not exist."
    exit 1
fi
USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
USER_UID=$(id -u "$USER_NAME")

DISTRO=$(sh "$SRC/scripts/deps.sh" family)
case "$DISTRO" in arch|debian|ubuntu|fedora|el) ;; *) DISTRO="" ;; esac

if [ -z "$WALLPAPER" ]; then
    for q in awww swww; do
        command -v "$q" >/dev/null 2>&1 || continue
        if [ "$(id -u)" -eq 0 ] && [ "$USER_NAME" != root ]; then
            WALLPAPER=$(sudo -u "$USER_NAME" env XDG_RUNTIME_DIR="/run/user/$USER_UID" WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" "$q" query 2>/dev/null | sed -n 's/.*image: //p' | head -n 1) || true
        else
            WALLPAPER=$("$q" query 2>/dev/null | sed -n 's/.*image: //p' | head -n 1) || true
        fi
        [ -n "$WALLPAPER" ] && break
    done
fi
[ -n "$WALLPAPER" ] || WALLPAPER=$(cat "$USER_HOME/.local/state/quickshell-wallpaper" 2>/dev/null) || true

KB_LAYOUT=""
KB_VARIANT=""
as_user() { if [ "$(id -u)" -eq 0 ]; then runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR="/run/user/$USER_UID" "$@"; else "$@"; fi; }
hypr_option() {
    command -v hyprctl >/dev/null 2>&1 || return 0
    as_user hyprctl -i 0 -j getoption "input:$1" 2>/dev/null | sed -n 's/.*"str": *"\([^"]*\)".*/\1/p' | head -n 1
}
KB_LAYOUT=$(hypr_option kb_layout) || true
KB_VARIANT=$(hypr_option kb_variant) || true
if [ -z "$KB_LAYOUT" ] && command -v localectl >/dev/null 2>&1; then
    KB_LAYOUT=$(localectl status 2>/dev/null | sed -n 's/.*X11 Layout: *//p') || true
    KB_VARIANT=$(localectl status 2>/dev/null | sed -n 's/.*X11 Variant: *//p') || true
fi
case "$KB_LAYOUT" in *[!A-Za-z0-9_,-]*|"(unset)") KB_LAYOUT="" ;; esac
case "$KB_VARIANT" in *[!A-Za-z0-9_,-]*) KB_VARIANT="" ;; esac
export KB_LAYOUT KB_VARIANT

if command -v start-hyprland >/dev/null 2>&1; then HYPR=start-hyprland; else HYPR=Hyprland; fi
if [ -z "$MODE" ]; then
    MODE=install
    grep -Eq '"loginScreen"[[:space:]]*:[[:space:]]*false' "$SRC/theme.json" 2>/dev/null && MODE=remove
fi

if [ "$PREVIEW" = 1 ]; then
    say "Preview in $DEST"
    mkdir -p "$DEST"
    printf '#!/bin/sh\nprintf "\\033[2J\\033[H\\033[?25l"\nexec %s >/dev/null 2>&1\n' "$HYPR" > "$DEST/session.sh"
    chmod 755 "$DEST/session.sh"
    printf '{\n  "user": "%s",\n  "session": ["%s/session.sh"]\n}\n' "$USER_NAME" "$DEST" > "$DEST/greeter.json"
    sh "$SRC/greeter/sync.sh" "$DEST" "$WALLPAPER"
    chmod -R a+rX "$DEST"
    info "qs -p $DEST"
    exit 0
fi

if [ "$MODE" = remove ]; then
    say "Removing the Quickshell login screen"
    if ! grep -qsE "$GREETER_BIN|quickshell -p" /etc/greetd/config.toml; then
        info "it is not installed: your current login stays as it is"
        exit 0
    fi
    PREV=$(cat "$DEST/previous-display-manager" 2>/dev/null || true)
    TARGET=$(cat "$DEST/previous-target" 2>/dev/null || true)
    BACKUP=$(ls -t /etc/greetd/config.toml.bak-* 2>/dev/null | head -n 1 || true)
    OLD_GREETD=0
    if [ "$PREV" = greetd ]; then
        PREV=""
        [ -n "$BACKUP" ] && ! grep -qsE "$GREETER_BIN|quickshell" "$BACKUP" && OLD_GREETD=1
    fi
    if [ -n "$PREV" ] && ! systemctl cat "$PREV.service" >/dev/null 2>&1; then
        warn "$PREV was the previous login manager but it is no longer installed"
        PREV=""
    fi
    if [ "$OLD_GREETD" = 1 ]; then info "back to:        greetd with its previous configuration"
    elif [ -n "$PREV" ]; then info "back to:        $PREV"
    else info "back to:        text login on tty1"
    fi
    OVR=/etc/systemd/system/getty@tty1.service.d/override.conf
    AUTO_FILE=""
    if [ "$OLD_GREETD" = 0 ] && [ -z "$PREV" ]; then
        if grep -qs -- '--autologin' "$OVR"; then AUTO_FILE="$OVR"
        elif grep -qs -- '--autologin' "$OVR.disabled-quickshell"; then AUTO_FILE="$OVR.disabled-quickshell"
        fi
    fi
    if [ "$YES" = 0 ] && [ "$DRY" = 0 ] && [ -t 0 ]; then
        printf '    Continue? [Y/n] '
        read -r answer
        case "$answer" in [nN]*) echo "    Nothing changed."; exit 0 ;; esac
    fi
    if [ -n "$AUTO_FILE" ]; then
        KEEP_AUTO=true
        if [ "$YES" = 0 ] && [ "$DRY" = 0 ] && [ -t 0 ]; then
            printf '    Before, tty1 logged in automatically. Bring the automatic login back? [Y/n] '
            read -r answer
            case "$answer" in [nN]*) KEEP_AUTO=false ;; esac
        fi
        if [ "$KEEP_AUTO" = true ] && [ "$AUTO_FILE" != "$OVR" ]; then
            run mv "$AUTO_FILE" "$OVR"
            run systemctl daemon-reload
        elif [ "$KEEP_AUTO" = false ] && [ "$AUTO_FILE" = "$OVR" ]; then
            run mv "$OVR" "$OVR.disabled-quickshell"
            run systemctl daemon-reload
        fi
        if [ "$KEEP_AUTO" = true ]; then info "automatic login on tty1: on"
        else info "automatic login on tty1: off (kept in $OVR.disabled-quickshell)"
        fi
    fi
    if [ "$OLD_GREETD" = 1 ]; then
        run cp "$BACKUP" /etc/greetd/config.toml
    else
        run systemctl disable greetd.service || warn "could not disable greetd"
        if [ -n "$PREV" ]; then
            run systemctl enable --force "$PREV.service" || warn "could not enable $PREV"
        else
            run systemctl enable getty@tty1.service || warn "could not enable getty@tty1"
        fi
    fi
    [ -n "$TARGET" ] && run systemctl set-default "$TARGET"
    run rm -f "$SESSION_BIN" "$GREETER_BIN" "$QUIET_CONF"
    run rm -rf "$DEST"
    say "Done: the previous login is used from the next boot."
    info "The running session is not touched. To install it again: sudo greeter/install.sh --enable"
    exit 0
fi

if [ -z "$DISTRO" ]; then
    echo "Unsupported distribution: Arch, Debian, Ubuntu, Fedora, RHEL and their derivatives are supported."
    exit 1
fi

KNOWN_DMS="sddm gdm gdm3 lightdm lxdm xdm ly ly@tty2 lemurs emptty entrance cosmic-greeter slim"
PREV_DM=""
link=$(readlink /etc/systemd/system/display-manager.service 2>/dev/null || true)
[ -n "$link" ] && PREV_DM=$(basename "$link" .service)
OTHER_DMS=""
for dm in $KNOWN_DMS; do
    if systemctl is-enabled "$dm.service" >/dev/null 2>&1; then
        case " $OTHER_DMS " in *" $dm "*) ;; *) OTHER_DMS="$OTHER_DMS $dm" ;; esac
    fi
done
[ -n "$PREV_DM" ] && [ "$PREV_DM" != greetd ] && case " $OTHER_DMS " in *" $PREV_DM "*) ;; *) OTHER_DMS="$OTHER_DMS $PREV_DM" ;; esac
OTHER_DMS=$(printf '%s\n' $OTHER_DMS | { grep -vx greetd || true; } | tr '\n' ' ' | sed 's/ *$//')

say "Quickshell login screen"
info "distribution:   $DISTRO"
info "user:           $USER_NAME"
info "session:        $HYPR"
info "keyboard:       ${KB_LAYOUT:-us}${KB_VARIANT:+ ($KB_VARIANT)}"
info "wallpaper:      ${WALLPAPER:-none found}"
info "disabled:       ${OTHER_DMS:-no other display manager}"
if [ "$YES" = 0 ] && [ "$DRY" = 0 ] && [ -t 0 ]; then
    printf '    Continue? [Y/n] '
    read -r answer
    case "$answer" in [nN]*) echo "    Nothing changed."; exit 0 ;; esac
fi

say "Packages"
case "$DISTRO" in
    arch)
        run pacman -S --needed --noconfirm greetd greetd-agreety cage ;;
    debian|ubuntu)
        run env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-remove greetd cage ;;
    *)
        run dnf install -y greetd cage
        command -v agreety >/dev/null 2>&1 || run dnf install -y greetd-agreety || true ;;
esac
if [ "$DRY" = 0 ]; then
    for c in greetd cage quickshell; do
        command -v "$c" >/dev/null 2>&1 || { echo "    $c is not installed: the login screen cannot start. Nothing changed in greetd."; exit 1; }
    done
    command -v agreety >/dev/null 2>&1 || warn "agreety is not installed: if the login screen ever fails there is no text login to fall back to"
fi

say "Greeter user"
GREETER_USER=""
if [ -f /etc/greetd/config.toml ]; then
    GREETER_USER=$(sed -n '/^\[default_session\]/,/^\[/{s/^[[:space:]]*user[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p}' /etc/greetd/config.toml | head -n 1)
fi
if [ -z "$GREETER_USER" ] || ! id "$GREETER_USER" >/dev/null 2>&1; then
    GREETER_USER=""
    for u in greeter greetd _greetd; do
        if id "$u" >/dev/null 2>&1; then GREETER_USER=$u; break; fi
    done
fi
if [ -z "$GREETER_USER" ]; then
    if [ "$DRY" = 1 ]; then
        GREETER_USER=greeter
        info "greetd not installed yet: assuming user \"greeter\""
    else
        echo "    The greetd package did not create its user (greeter / greetd)."
        exit 1
    fi
fi
info "$GREETER_USER"

say "Login screen files"
run mkdir -p "$DEST"
write "$SESSION_BIN" <<EOF
#!/bin/sh
printf '\033[30;40m\033[2J\033[3J\033[H\033[?25l'
exec $HYPR >/dev/null 2>&1
EOF
run chmod 755 "$SESSION_BIN"
write "$GREETER_BIN" <<EOF
#!/bin/sh
sh "$DEST/launch.sh" "$DEST" && exit 0
printf '\033[0m\033[2J\033[H\033[?25h'
command -v agreety >/dev/null 2>&1 && exec agreety --cmd "$SESSION_BIN"
exit 1
EOF
run chmod 755 "$GREETER_BIN"
printf '{\n  "user": "%s",\n  "session": ["%s"]\n}\n' "$USER_NAME" "$SESSION_BIN" | write "$DEST/greeter.json"
run sh "$SRC/greeter/sync.sh" "$DEST" "$WALLPAPER"
run chown -R "$USER_NAME" "$DEST"
run chown root:root "$DEST/greeter.json"
run chmod 644 "$DEST/greeter.json"
run chmod -R a+rX "$DEST"
if ! grep -qsE "$GREETER_BIN|quickshell -p" /etc/greetd/config.toml; then
    [ -n "$PREV_DM" ] && printf '%s\n' "$PREV_DM" | write "$DEST/previous-display-manager"
    systemctl get-default 2>/dev/null | write "$DEST/previous-target"
fi
info "files in $DEST (kept up to date by the shell, see greeter/sync.sh)"
if [ "$DRY" = 0 ] && ! runuser -u "$GREETER_USER" -- test -r "$DEST/shell.qml" 2>/dev/null; then
    warn "the user $GREETER_USER cannot read $DEST: the login screen would not start"
fi

say "greetd configuration"
run mkdir -p /etc/greetd
if [ -f /etc/greetd/config.toml ] && ! grep -qE "quickshell -p $DEST|$GREETER_BIN" /etc/greetd/config.toml; then
    run cp /etc/greetd/config.toml "/etc/greetd/config.toml.bak-$(date +%Y%m%d-%H%M%S)"
    info "old config.toml saved as config.toml.bak-<date>"
fi
{
    printf '[terminal]\nvt = 1\n\n'
    printf '[default_session]\n'
    printf 'command = "%s"\n' "$GREETER_BIN"
    printf 'user = "%s"\n' "$GREETER_USER"
} | write /etc/greetd/config.toml

if command -v restorecon >/dev/null 2>&1; then
    run restorecon -R /etc/greetd "$SESSION_BIN" "$GREETER_BIN"
fi

CONSOLE_LEVEL=$(awk '{print $1}' /proc/sys/kernel/printk 2>/dev/null || echo 0)
if [ -f "$QUIET_CONF" ] || [ "${CONSOLE_LEVEL:-0}" -gt 3 ] 2>/dev/null; then
    printf 'kernel.printk = 3 4 1 3\n' | write "$QUIET_CONF"
    run sysctl -q -w kernel.printk="3 4 1 3" || true
    info "kernel messages are kept off the screen between the login and the desktop"
fi

say "Display manager"
for dm in $OTHER_DMS; do
    run systemctl disable "$dm.service" 2>/dev/null || warn "could not disable $dm"
    info "disabled $dm"
done
run systemctl enable --force greetd.service
run systemctl set-default graphical.target
info "greetd enabled, graphical boot"

if [ -f /etc/systemd/system/getty@tty1.service.d/override.conf ] && grep -q -- '--autologin' /etc/systemd/system/getty@tty1.service.d/override.conf; then
    warn "tty1 has an automatic login (getty@tty1 override): greetd takes tty1, so it is not used while the login screen is on."
fi

say "Done: the login screen starts at the next boot."
info "To go back to the previous login: sudo greeter/install.sh --remove"
