pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property int count: 0
    readonly property bool armed: count > 0
    property bool applied: false

    signal dismissing()
    signal dismissed()

    function hold(on) { count = Math.max(0, count + (on ? 1 : -1)) }

    readonly property string callCommand: "quickshell ipc -p '" + Quickshell.shellDir + "' call toasts dismiss"

    function commandFor(on) {
        if (Hyprland.usingLua) {
            return on
                ? ["hyprctl", "eval", "if _G.__qsEsc then pcall(function() _G.__qsEsc:unbind() end) end;"
                   + " _G.__qsEsc = hl.bind(\"ESCAPE\", hl.dsp.exec_cmd(\""
                   + callCommand.replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"), { non_consuming = true })"]
                : ["hyprctl", "eval", "if _G.__qsEsc then _G.__qsEsc:unbind(); _G.__qsEsc = nil end"]
        }
        return on
            ? ["hyprctl", "keyword", "bindn", ",Escape,exec," + callCommand]
            : ["hyprctl", "keyword", "unbind", ",Escape"]
    }

    function sync() {
        if (proc.running) return
        if (applied === armed) return
        var on = armed
        proc.command = commandFor(on)
        proc.target = on
        proc.running = true
    }

    onArmedChanged: sync()

    Process {
        id: proc
        property bool target: false
        onExited: {
            root.applied = target
            root.sync()
        }
    }

    Process {
        id: reset
        running: true
        command: root.commandFor(false)
        onExited: root.sync()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "configreloaded") return
            root.applied = false
            root.sync()
        }
    }

    IpcHandler {
        target: "toasts"
        function dismiss(): void {
            root.dismissing()
            root.dismissed()
        }
    }
}
