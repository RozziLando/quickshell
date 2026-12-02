pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property var keys: [
        ["XF86AudioRaiseVolume", "volume"], ["XF86AudioLowerVolume", "volume"], ["XF86AudioMute", "volume"],
        ["XF86MonBrightnessUp", "display"], ["XF86MonBrightnessDown", "display"],
        ["XF86KbdBrightnessUp", "keyboard"], ["XF86KbdBrightnessDown", "keyboard"]
    ]

    function call(kind) {
        return "quickshell ipc -p '" + Quickshell.shellDir + "' call osd pop " + kind
    }

    function luaCommand() {
        var lines = ["if _G.__qsOsdKeys then for _, b in ipairs(_G.__qsOsdKeys) do pcall(function() b:unbind() end) end end",
                     "_G.__qsOsdKeys = {}"]
        keys.forEach(function (k) {
            lines.push("table.insert(_G.__qsOsdKeys, hl.bind(\"" + k[0] + "\", hl.dsp.exec_cmd(\""
                       + root.call(k[1]) + "\"), { non_consuming = true, repeating = true }))")
        })
        return ["hyprctl", "eval", lines.join("\n")]
    }

    function legacyCommand() {
        var script = 'b=$(hyprctl binds -j 2>/dev/null);'
        keys.forEach(function (k) {
            var cmd = root.call(k[1])
            script += ' printf "%s" "$b" | grep -qF "' + k[0] + '" && printf "%s" "$b" | grep -qF "call osd pop ' + k[1] + '"'
                + ' || hyprctl keyword bindne ",' + k[0] + ',exec,' + cmd + '" >/dev/null;'
        })
        return ["sh", "-c", script]
    }

    function register() {
        if (proc.running) {
            again = true
            return
        }
        proc.command = Hyprland.usingLua ? luaCommand() : legacyCommand()
        proc.running = true
    }

    property bool again: false
    Process {
        id: proc
        onExited: if (root.again) {
            root.again = false
            root.register()
        }
    }

    Component.onCompleted: register()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.register()
        }
    }
}
