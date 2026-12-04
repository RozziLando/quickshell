pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    signal dismissing()
    signal dismissed()

    function dismiss() {
        dismissing()
        dismissed()
    }

    IpcHandler {
        target: "toasts"
        function dismiss(): void { root.dismiss() }
    }
}
