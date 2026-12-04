pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var info: ({})

    Process {
        running: true
        command: ["sh", Quickshell.shellPath("scripts/sysinfo.sh"), Quickshell.shellDir, "logo"]
        stdout: StdioCollector {
            onStreamFinished: {
                var out = { files: [] }
                text.split("\n").forEach(function (line) {
                    var tab = line.indexOf("\t")
                    if (tab <= 0) return
                    var key = line.substring(0, tab), value = line.substring(tab + 1).trim()
                    if (key === "logofile") out.files.push(value)
                    else out[key] = value
                })
                root.info = out
            }
        }
    }
}
