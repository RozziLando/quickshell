pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    signal disturbed(string monitor)

    property real quietUntil: 0
    function expect(ms) { quietUntil = Math.max(quietUntil, Date.now() + ms) }

    property real closingUntil: 0
    function expectClose(ms) { closingUntil = Math.max(closingUntil, Date.now() + ms) }
    readonly property var closingEvents: ["closewindow", "activewindowv2", "fullscreen", "activespecial"]

    property string lastWindow: ""

    property bool holdKeys: false
    property bool noPointer: false
    property real releasedAt: 0
    function fresh() { return Date.now() - releasedAt < 900 }
    function release() {
        releasedAt = Date.now()
        holdKeys = true
        noPointer = true
        settle.stop()
        letGo.restart()
    }
    Timer {
        id: letGo
        interval: 150
        onTriggered: {
            root.holdKeys = false
            settle.restart()
        }
    }
    Timer {
        id: settle
        interval: 120
        onTriggered: {
            root.noPointer = false
            if (!focusProc.running) focusProc.running = true
        }
    }
    Process {
        id: focusProc
        command: ["sh", "-c",
            'hyprctl -j activewindow | grep -q \'"address"\' && exit 0;'
            + ' a=$(hyprctl -j activeworkspace | sed -n \'s/.*"lastwindow": *"\\(0x[0-9a-f]*\\)".*/\\1/p\');'
            + ' case "$a" in ""|0x0) exit 0;; esac;'
            + ' if [ "$1" = lua ]; then hyprctl dispatch "hl.dsp.focus({ window = \\"address:$a\\" })";'
            + ' else hyprctl dispatch focuswindow "address:$a"; fi',
            "sh", Hyprland.usingLua ? "lua" : ""]
    }

    readonly property var watched: ["openwindow", "closewindow", "movewindowv2", "workspacev2", "moveworkspacev2",
        "activespecial", "fullscreen", "changefloatingmode", "pin", "togglegroup", "moveintogroup", "moveoutofgroup",
        "monitoradded", "monitorremoved"]

    function report(event, monitor) {
        if (Date.now() < closingUntil && closingEvents.indexOf(event) >= 0) return
        if (Date.now() < quietUntil || DisplayGuard.pendingRevert !== null) return
        disturbed(monitor)
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name
            if (n === "activewindowv2") {
                var address = event.data.trim()
                if (address === "" || address === root.lastWindow) return
                var known = root.lastWindow !== ""
                root.lastWindow = address
                if (known) root.report(n, "")
            } else if (n === "focusedmon") {
                root.report(n, event.data.split(",")[0])
            } else if (root.watched.indexOf(n) >= 0) {
                root.report(n, "")
            }
        }
    }

    Connections {
        target: DisplayGuard
        function onApplied() { root.expect(3000) }
    }
}
