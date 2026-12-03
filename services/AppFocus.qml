pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    property var job: null
    property var running: null

    function keysFor() {
        var keys = []
        function add(k) {
            if (!k) return
            k = String(k).toLowerCase().replace(/\.desktop$/, "")
            if (k !== "" && keys.indexOf(k) < 0) keys.push(k)
        }
        for (var i = 0; i < arguments.length; i++) {
            if (!arguments[i]) continue
            add(arguments[i])
            var entry = DesktopEntries.heuristicLookup(arguments[i])
            if (entry) {
                add(entry.id)
                add(entry.startupClass)
            }
        }
        return keys
    }

    function focusApp(desktopEntry, appName) {
        start({ service: "", keys: keysFor(desktopEntry, appName), title: "", fallback: null })
    }

    function focusPlayer(player) {
        if (!player) return
        start({ service: String(player.dbusName || ""), keys: keysFor(player.desktopEntry, player.identity),
                title: String(player.trackTitle || ""),
                fallback: function () { try { if (player.canRaise) player.raise() } catch (e) {} } })
    }

    function start(next) {
        job = next
        run()
    }

    function run() {
        if (!job || running || find.running) return
        running = job
        job = null
        find.command = ["sh", "-c",
            'if [ -n "$1" ]; then'
            + ' n="$1"; case "$n" in org.mpris.*|:*) ;; *) n="org.mpris.MediaPlayer2.$n";; esac;'
            + ' p=$(gdbus call --session --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus'
            + ' --method org.freedesktop.DBus.GetConnectionUnixProcessID "$n" 2>/dev/null | tr -dc "0-9 ,\\n" | sed "s/^32 //; s/,.*//");'
            + ' while [ "${p:-1}" -gt 1 ] 2>/dev/null; do printf "%s " "$p"; p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d " "); done;'
            + ' fi; echo; hyprctl -j clients', "sh", running.service]
        find.running = true
    }

    Process {
        id: find
        onExited: Qt.callLater(root.run)
        stdout: StdioCollector {
            onStreamFinished: {
                var job = root.running, nl = text.indexOf("\n"), clients
                root.running = null
                Qt.callLater(root.run)
                if (!job || nl < 0) return
                try { clients = JSON.parse(text.substring(nl + 1)) } catch (e) { return }
                var pids = text.substring(0, nl).trim().split(/\s+/).filter(function (p) { return p !== "" })
                var c = root.pick(clients, pids, job.keys, job.title)
                if (c) root.focusAddress(c.address)
                else if (job.fallback) job.fallback()
            }
        }
    }

    function names(c) {
        return [c["class"], c.initialClass].filter(function (n) { return !!n }).map(function (n) { return n.toLowerCase() })
    }

    function matching(clients, keys) {
        var tests = [
            function (n, k) { return n === k },
            function (n, k) { return n.split(".").pop() === k || k.split(".").pop() === n },
            function (n, k) { return Math.min(n.length, k.length) >= 4 && (n.indexOf(k) >= 0 || k.indexOf(n) >= 0) }
        ]
        for (var i = 0; i < tests.length; i++) {
            var out = clients.filter(function (c) {
                return names(c).some(function (n) { return keys.some(function (k) { return tests[i](n, k) }) })
            })
            if (out.length > 0) return out
        }
        return []
    }

    function pick(clients, pids, keys, title) {
        var list = []
        for (var i = 0; i < pids.length && list.length === 0; i++)
            list = clients.filter(function (c) { return String(c.pid) === pids[i] })
        if (list.length === 0) list = matching(clients, keys)
        if (list.length === 0) return null
        var t = title.trim().toLowerCase()
        if (t.length > 2) {
            var titled = list.filter(function (c) { return String(c.title || "").toLowerCase().indexOf(t) >= 0 })
            if (titled.length > 0) list = titled
        }
        return list.sort(function (a, b) {
            var x = a.focusHistoryID >= 0 ? a.focusHistoryID : 1e6, y = b.focusHistoryID >= 0 ? b.focusHistoryID : 1e6
            return x - y
        })[0]
    }

    function focusAddress(address) {
        if (Hyprland.usingLua) Hyprland.dispatch('hl.dsp.focus({ window = "address:' + address + '" })')
        else Hyprland.dispatch("focuswindow address:" + address)
    }
}
