pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    signal popped(string kind)

    readonly property var keys: [
        ["XF86AudioRaiseVolume", "volume"], ["XF86AudioLowerVolume", "volume"], ["XF86AudioMute", "volume"],
        ["XF86MonBrightnessUp", "display"], ["XF86MonBrightnessDown", "display"],
        ["XF86KbdBrightnessUp", "keyboard"], ["XF86KbdBrightnessDown", "keyboard"]
    ]

    readonly property var binds: keys.map(function (k) {
        return [k[0], "quickshell-osd-" + k[1], true]
    }).concat([["ESCAPE", "quickshell-dismiss", false]])

    function received(data) {
        if (data === "quickshell-dismiss") EscBridge.dismiss()
        else if (data.indexOf("quickshell-osd-") === 0) popped(data.substring(15))
    }

    function luaCommand() {
        var lines = ["if _G.__qsEsc then pcall(function() _G.__qsEsc:unbind() end); _G.__qsEsc = nil end",
                     "if _G.__qsOsdKeys then for _, b in ipairs(_G.__qsOsdKeys) do pcall(function() b:unbind() end) end end",
                     "_G.__qsOsdKeys = {}"]
        binds.forEach(function (b) {
            lines.push("table.insert(_G.__qsOsdKeys, hl.bind(\"" + b[0] + "\", hl.dsp.event(\"" + b[1]
                       + "\"), { non_consuming = true, repeating = " + b[2] + " }))")
        })
        return ["hyprctl", "eval", lines.join("\n")]
    }

    function legacyCommand() {
        var script = 'b=$(hyprctl binds -j 2>/dev/null | tr -d " \\n");'
        binds.forEach(function (b) {
            script += ' printf "%s" "$b" | grep -qE \'"key":"' + b[0] + '"[^}]*"arg":"' + b[1] + '"\''
                + ' || hyprctl keyword ' + (b[2] ? "bindne" : "bindn") + ' ",' + b[0] + ',event,' + b[1] + '" >/dev/null;'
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

    Component.onCompleted: if (HyprReady.ready) register()
    Connections {
        target: HyprReady
        function onReadyChanged() { root.register() }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") root.register()
            else if (event.name === "custom") root.received(event.data.trim())
        }
    }
}
