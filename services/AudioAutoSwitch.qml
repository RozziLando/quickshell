import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.services

Item {
    id: root

    property var knownSinks: ({})
    property bool started: false

    function isOutputDevice(n) {
        return n && n.isSink && !n.isStream && n.audio
    }

    function isHeadsetLike(n) {
        var name = String(n.name || "")
        if (/hdmi|displayport/i.test(name)) return false
        if (name.indexOf("bluez_output") === 0) return true
        return /usb/i.test(name)
    }

    function scanSinks() {
        var nodes = Pipewire.nodes.values
        var now = {}
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i]
            if (!isOutputDevice(n)) continue
            now[n.id] = true
            if (started && !knownSinks[n.id] && isHeadsetLike(n)) {
                console.log("Cuffie collegate, uscita audio:", n.description || n.name)
                Pipewire.preferredDefaultAudioSink = n
            }
        }
        knownSinks = now
        if (Object.keys(now).length === 0) started = false
        else if (!started && !settle.running) settle.restart()
    }

    Connections {
        target: Pipewire.nodes
        function onValuesChanged() { root.scanSinks() }
    }

    Timer {
        id: settle
        interval: 3000
        running: true
        onTriggered: {
            root.scanSinks()
            root.started = Object.keys(root.knownSinks).length > 0
        }
    }

    property var portState: ({})
    property bool portsKnown: false

    Connections {
        target: AudioPorts
        function onSinksChanged() {
            var sinks = AudioPorts.sinks
            var state = {}
            sinks.forEach(function (s) {
                var ports = s.ports || []
                ports.forEach(function (p) {
                    if (!/headphone|headset/i.test(p.name + " " + (p.type || ""))) return
                    var key = s.name + "|" + p.name
                    var avail = p.availability !== "not available"
                    state[key] = avail
                    if (!root.portsKnown || root.portState[key] === avail) return
                    if (avail && s.active_port !== p.name) {
                        Quickshell.execDetached(["sh", "-c",
                            'pactl set-sink-port "$1" "$2"; pactl set-default-sink "$1"',
                            "sh", s.name, p.name])
                    } else if (!avail && s.active_port === p.name) {
                        var other = ports.filter(function (q) {
                            return q.availability !== "not available"
                                && !/headphone|headset/i.test(q.name + " " + (q.type || ""))
                        })[0]
                        if (other) Quickshell.execDetached(["pactl", "set-sink-port", s.name, other.name])
                    }
                })
            })
            root.portState = state
            root.portsKnown = true
        }
    }

}
