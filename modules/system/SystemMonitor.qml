import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.services

Item {
    id: root

    property real sizeFactor: 1.0
    function u(value) { return Theme.s(value * sizeFactor) }
    property int cardRadius: Theme.radius

    property bool active: visible
    property bool warm: false
    readonly property bool awake: active || warm
    property bool fresh: false

    implicitHeight: column.implicitHeight

    readonly property var dev: UPower.displayDevice
    readonly property bool hasBattery: Controls.laptop
    readonly property int batteryPercent: Math.round(Controls.batteryLevel * 100)
    readonly property bool plugged: Controls.plugged
    readonly property bool charging: hasBattery && (dev.state === UPowerDeviceState.Charging
                                                    || dev.state === UPowerDeviceState.PendingCharge)

    function duration(seconds) {
        var m = Math.round(seconds / 60)
        var h = Math.floor(m / 60)
        m = m % 60
        return h > 0 ? h + "h " + m + "m" : m + "m"
    }

    FileView {
        id: usageFile
        path: Quickshell.statePath("battery.json")
        onLoadFailed: error => writeAdapter()
        adapter: JsonAdapter {
            id: usage
            property real avgRate: 0
        }
    }

    Timer {
        property real savedAt: 0
        interval: 30000
        repeat: true
        running: root.hasBattery && UPower.onBattery
        onTriggered: {
            var rate = Math.abs(root.dev.changeRate)
            if (rate < 0.5) return
            usage.avgRate = usage.avgRate > 0 ? usage.avgRate * 0.9 + rate * 0.1 : rate
            if (Date.now() - savedAt < 300000) return
            savedAt = Date.now()
            usageFile.writeAdapter()
        }
    }

    readonly property string pluggedEstimate: {
        if (!hasBattery || usage.avgRate < 0.5 || dev.energy <= 0) return ""
        return "~" + duration(dev.energy / usage.avgRate * 3600) + " on battery"
    }

    readonly property string batteryText: {
        if (!hasBattery) return ""
        if (charging)
            return dev.timeToFull > 0 ? "Full in " + duration(dev.timeToFull) : "Charging"
        if (plugged) return pluggedEstimate !== "" ? pluggedEstimate : "Plugged in"
        if (dev.timeToEmpty > 0 && dev.timeToEmpty < 2 * 24 * 3600)
            return duration(dev.timeToEmpty)
        return "On battery"
    }

    property var sensors: []

    Process {
        id: sensorProc
        running: true
        command: ["sh", "-c",
            'for h in /sys/class/hwmon/hwmon*; do'
            + ' n=$(cat "$h/name" 2>/dev/null) || continue; f="$h/temp1_input";'
            + ' [ -f "$f" ] || continue;'
            + ' case "$n" in'
            + '  coretemp|k10temp|zenpower|cpu_thermal|soc_thermal) echo "CPU\t$f";;'
            + '  amdgpu|nouveau|radeon) echo "GPU\t$f";;'
            + '  BAT*) echo "Battery\t$f";;'
            + ' esac; done']
        stdout: StdioCollector {
            onStreamFinished: {
                var seen = {}, out = []
                text.split("\n").forEach(function (line) {
                    var p = line.split("\t")
                    if (p.length < 2 || seen[p[0]]) return
                    seen[p[0]] = true
                    out.push({ label: p[0], path: p[1] })
                })
                var order = ["CPU", "GPU", "Battery"]
                out.sort(function (a, b) { return order.indexOf(a.label) - order.indexOf(b.label) })
                root.sensors = out
            }
        }
    }

    readonly property bool desktop: !hasBattery

    property string gpuKind: ""
    property string gpuPath: ""

    Process {
        id: gpuProc
        running: true
        command: ["sh", "-c",
            'if nvidia-smi -L >/dev/null 2>&1; then echo nvidia; exit; fi;'
            + ' for c in /sys/class/drm/card[0-9]*; do'
            + '  f="$c/device/gpu_busy_percent"; [ -f "$f" ] && { echo "busy\t$f"; exit; };'
            + ' done;'
            + ' for c in /sys/class/drm/card[0-9]*; do'
            + '  for f in "$c/gt/gt0/rc6_residency_ms" "$c/device/tile0/gt0/gtidle/idle_residency_ms"; do'
            + '   [ -f "$f" ] && { echo "rc6\t$f"; exit; };'
            + '  done;'
            + ' done']
        stdout: StdioCollector {
            onStreamFinished: {
                var p = text.trim().split("\t")
                root.gpuKind = p[0] || ""
                root.gpuPath = p[1] || ""
            }
        }
    }

    readonly property string gpuCmd: !desktop ? ''
        : gpuKind === "nvidia"
        ? ' echo "gpu:$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,clocks.gr,clocks.max.gr --format=csv,noheader,nounits 2>/dev/null | head -n 1)";'
        : gpuKind !== "" ? ' echo "gpu:$(cat \'' + gpuPath + '\' 2>/dev/null)";' : ''

    property real gpu: 0
    property int gpuTemp: -1
    property var lastRc6: null

    property real cpu: 0
    property int samples: 0
    readonly property bool ready: samples >= 2
    property real ramUsed: 0
    property real ramTotal: 0
    property var temps: ({})
    property var lastCpu: null

    readonly property bool showNetwork: Theme.networkMonitor
    property real netDown: 0
    property real netUp: 0
    property bool netReady: false
    property var lastNet: null

    function resetNetwork() {
        lastNet = null
        netReady = false
    }
    onActiveChanged: if (active) fresh = true
    onAwakeChanged: if (!awake) {
        resetNetwork()
        lastCpu = null
        lastRc6 = null
        samples = 0
        cpu = 0
        gpu = 0
    }
    onShowNetworkChanged: resetNetwork()

    function rate(bytes) {
        if (bytes >= 1048576) return (bytes / 1048576).toFixed(1) + " MB/s"
        if (bytes >= 1024) return Math.round(bytes / 1024) + " KB/s"
        return Math.round(bytes) + " B/s"
    }

    readonly property string netCmd: !showNetwork ? ''
        : ' rx=0; tx=0; for n in /sys/class/net/*; do [ -e "$n/device" ] || continue;'
        + ' rx=$((rx + $(cat "$n/statistics/rx_bytes" 2>/dev/null || echo 0)));'
        + ' tx=$((tx + $(cat "$n/statistics/tx_bytes" 2>/dev/null || echo 0))); done; echo "net:$rx $tx";'

    Process {
        id: statProc
        command: ["sh", "-c",
            'head -n 1 /proc/stat; grep -E "^(MemTotal|MemAvailable):" /proc/meminfo;'
            + ' for f in "$@"; do cat "$f" 2>/dev/null || echo -; done;' + root.gpuCmd + root.netCmd, "sh"]
            .concat(root.sensors.map(function (s) { return s.path }))
        stdout: StdioCollector {
            onStreamFinished: root.parseStats(text)
        }
    }

    function parseStats(text) {
        var lines = text.trim().split("\n")
        if (lines.length < 3 || !awake) return

        var f = lines[0].trim().split(/\s+/).slice(1).map(Number)
        var idle = f[3] + (f[4] || 0)
        var total = f.reduce(function (a, b) { return a + b }, 0)
        if (lastCpu && total > lastCpu.total) {
            cpu = 1 - (idle - lastCpu.idle) / (total - lastCpu.total)
        }
        lastCpu = { idle: idle, total: total }

        var memTotal = parseInt(lines[1].split(/\s+/)[1])
        var memAvail = parseInt(lines[2].split(/\s+/)[1])
        ramTotal = memTotal / 1048576
        ramUsed = (memTotal - memAvail) / 1048576

        var t = {}
        for (var i = 0; i < sensors.length; i++) {
            var v = parseInt(lines[3 + i])
            if (!isNaN(v)) t[sensors[i].label] = Math.round(v / 1000)
        }

        var g = lines.filter(function (l) { return l.indexOf("gpu:") === 0 })[0]
        if (g !== undefined) {
            g = g.substring(4).trim()
            if (gpuKind === "nvidia") {
                var parts = g.split(",")
                var util = parseFloat(parts[0]), temp = parseInt(parts[1])
                var clock = parseFloat(parts[2]), top = parseFloat(parts[3])
                var pace = clock > 0 && top > 0 ? Math.min(1, clock / (0.8 * top)) : 1
                if (!isNaN(util)) gpu = util / 100 * pace
                gpuTemp = isNaN(temp) ? -1 : temp
            } else if (gpuKind === "busy") {
                var b = parseFloat(g)
                if (!isNaN(b)) gpu = b / 100
            } else if (gpuKind === "rc6") {
                var rc6Idle = parseFloat(g), now = Date.now()
                if (!isNaN(rc6Idle)) {
                    if (lastRc6 && now > lastRc6.time) {
                        var busy = 1 - (rc6Idle - lastRc6.value) / (now - lastRc6.time)
                        gpu = Math.max(0, Math.min(1, busy))
                    }
                    lastRc6 = { value: rc6Idle, time: now }
                }
            }
        }

        var n = lines.filter(function (l) { return l.indexOf("net:") === 0 })[0]
        if (n !== undefined) {
            var q = n.substring(4).trim().split(/\s+/).map(Number)
            var nowNet = Date.now()
            if (!isNaN(q[0]) && !isNaN(q[1])) {
                if (lastNet && nowNet > lastNet.time) {
                    var dt = (nowNet - lastNet.time) / 1000
                    netDown = Math.max(0, (q[0] - lastNet.rx) / dt)
                    netUp = Math.max(0, (q[1] - lastNet.tx) / dt)
                    netReady = true
                }
                lastNet = { rx: q[0], tx: q[1], time: nowNet }
            }
        }

        temps = t
        samples = Math.min(2, samples + 1)
    }

    readonly property var tempCards: {
        var out = sensors.map(function (s) {
            return { label: s.label, value: ready && temps[s.label] !== undefined ? temps[s.label] : null }
        })
        out = out.filter(function (c) { return c.label !== (desktop ? "Battery" : "GPU") })
        var hasGpu = out.some(function (c) { return c.label === "GPU" })
        if (desktop && gpuKind === "nvidia" && !hasGpu)
            out.push({ label: "GPU", value: ready && gpuTemp >= 0 ? gpuTemp : null })
        var order = ["CPU", "GPU", "Battery"]
        out.sort(function (a, b) { return order.indexOf(a.label) - order.indexOf(b.label) })
        return out
    }

    Timer {
        interval: root.samples < 2 ? 150 : root.fresh ? 1300 : 2000
        repeat: true
        triggeredOnStart: root.samples < 2
        running: root.awake
        onTriggered: {
            if (root.samples >= 2) root.fresh = false
            statProc.running = true
        }
    }

    component StatRow: Column {
        id: stat
        property string title: ""
        property string value: ""
        property real fraction: -1
        property bool warn: false
        width: parent ? parent.width : 0
        spacing: Theme.s(4)

        Item {
            width: parent.width
            height: titleText.implicitHeight

            Text {
                id: titleText
                text: stat.title
                color: Theme.textSecondary
                font.pixelSize: Theme.s(10)
                font.family: Theme.fontFamily
            }
            Text {
                anchors.right: parent.right
                text: stat.value
                color: stat.warn ? Theme.warning : Theme.text
                font.pixelSize: Theme.s(10)
                font.bold: true
                font.family: Theme.fontFamily
            }
        }

        Rectangle {
            visible: stat.fraction >= 0
            width: parent.width
            height: Theme.s(5)
            radius: Theme.round(height)
            color: Theme.track

            Rectangle {
                height: parent.height
                radius: Theme.round(height)
                width: parent.width * Math.max(0, Math.min(1, stat.fraction))
                color: stat.warn ? Theme.warning : Theme.accent
                Behavior on width { NumberAnimation { duration: 400 } }
            }
        }
    }

    Column {
        id: column
        width: parent.width
        spacing: root.u(10)

        StatRow {
            visible: root.hasBattery
            title: "Battery"
            value: root.batteryPercent + "% · " + root.batteryText
            fraction: root.batteryPercent / 100
            warn: root.batteryPercent <= 15 && !root.plugged
        }

        StatRow {
            title: "CPU"
            value: root.ready ? Math.round(root.cpu * 100) + "%" : "--"
            fraction: root.ready ? root.cpu : 0
            warn: root.ready && root.cpu > 0.9
        }

        StatRow {
            visible: root.desktop && root.gpuKind !== ""
            title: "GPU"
            value: root.ready ? Math.round(root.gpu * 100) + "%" : "--"
            fraction: root.ready ? root.gpu : 0
            warn: root.ready && root.gpu > 0.9
        }

        StatRow {
            title: "RAM"
            value: !root.ready ? "--" : root.ramUsed.toFixed(1) + " / " + root.ramTotal.toFixed(1) + " GB"
            fraction: root.ready && root.ramTotal > 0 ? root.ramUsed / root.ramTotal : 0
            warn: root.ready && root.ramTotal > 0 && root.ramUsed / root.ramTotal > 0.9
        }

        StatRow {
            visible: root.showNetwork
            title: "Network"
            value: root.ready && root.netReady ? "↓ " + root.rate(root.netDown) + "   ↑ " + root.rate(root.netUp) : "--"
        }

        Row {
            visible: root.tempCards.length > 0
            width: parent.width
            spacing: root.u(8)

            Repeater {
                model: root.tempCards
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool hot: modelData.value !== null && modelData.value >= 85
                    width: (parent.width - root.u(8) * (root.tempCards.length - 1)) / root.tempCards.length
                    height: root.u(42)
                    radius: root.cardRadius
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.cardBorder

                    Column {
                        anchors.centerIn: parent
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.label
                            color: Theme.textSecondary
                            font.pixelSize: Theme.s(8)
                            font.family: Theme.fontFamily
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.value !== null ? modelData.value + "°C" : "--"
                            color: hot ? Theme.warning : Theme.text
                            font.pixelSize: Theme.s(11)
                            font.bold: true
                            font.family: Theme.fontFamily
                        }
                    }
                }
            }
        }

        PowerMode {
            here: !Controls.powerInControl
            radius: root.cardRadius
            sizeFactor: root.sizeFactor
        }

        BackgroundApps {
            here: !Controls.appsInControl
            radius: root.cardRadius
            sizeFactor: root.sizeFactor
            active: root.active
        }
    }
}
