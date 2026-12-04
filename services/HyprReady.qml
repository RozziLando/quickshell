pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool ready: false

    Process {
        running: true
        command: ["sleep", "0.8"]
        onExited: root.ready = true
    }
}
