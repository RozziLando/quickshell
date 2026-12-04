pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    property var pendingRevert: null
    property int countdown: 0

    PersistentProperties {
        id: persist
        reloadableId: "displayGuard"
        property string saved: ""
        onReloaded: {
            if (saved === "") return
            try { root.pendingRevert = JSON.parse(saved) } catch (e) { return }
            root.countdown = 15
            timer.restart()
        }
    }
    onPendingRevertChanged: persist.saved = pendingRevert === null ? "" : JSON.stringify(pendingRevert)

    signal applied()

    function apply(specs) {
        specs = specs.filter(function (s) { return !s.disabled })
                     .concat(specs.filter(function (s) { return s.disabled }))
        var cmd
        if (Hyprland.usingLua) {
            cmd = ["hyprctl", "eval", specs.map(function (s) {
                if (s.disabled)
                    return 'hl.monitor({ output = "' + s.output + '", disabled = true })'
                return 'hl.monitor({ output = "' + s.output + '", mode = "' + s.mode
                    + '", position = "' + s.position + '", scale = "' + s.scale
                    + '", transform = ' + (s.transform || 0)
                    + ', mirror = "' + (s.mirror || "") + '"'
                    + (s.bitdepth ? ", bitdepth = " + s.bitdepth : "") + (s.cm ? ', cm = "' + s.cm + '"' : "")
                    + ', disabled = false })'
            }).join("\n")]
        } else {
            cmd = ["hyprctl", "--batch", specs.map(function (s) {
                if (s.disabled) return "keyword monitor " + s.output + ",disable"
                return "keyword monitor " + s.output + "," + s.mode + "," + s.position
                    + "," + s.scale + ",transform," + (s.transform || 0)
                    + (s.mirror ? ",mirror," + s.mirror : "")
                    + (s.bitdepth ? ",bitdepth," + s.bitdepth : "") + (s.cm ? ",cm," + s.cm : "")
            }).join(" ; ")]
        }
        Quickshell.execDetached(cmd)
        applied()
    }

    function change(specs, current) {
        if (pendingRevert === null) pendingRevert = current
        apply(specs)
        countdown = 15
        timer.restart()
    }

    function keep() {
        timer.stop()
        pendingRevert = null
    }

    function revert() {
        timer.stop()
        if (pendingRevert !== null) apply(pendingRevert)
        pendingRevert = null
    }

    Timer {
        id: timer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1
            if (root.countdown <= 0) root.revert()
        }
    }
}
