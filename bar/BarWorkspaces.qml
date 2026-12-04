import QtQuick
import Quickshell.Hyprland
import qs.services

Item {
    id: wsBox

    required property var stage
    property bool vertical: false
    property int pad: 0

    readonly property int length: count * dot + Math.max(0, count - 1) * gap + (active >= 0 ? dot : 0) + 2 * pad

    readonly property int dot: Theme.s(7)
    readonly property int gap: Theme.s(6)
    readonly property var monitor: wsBox.stage.hyprMonitor
    function windowsOf(w) {
        var n = w.toplevels ? w.toplevels.values.length : 0
        if (n === 0 && w.lastIpcObject && w.lastIpcObject.windows) n = w.lastIpcObject.windows
        return n
    }
    readonly property int activeId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    readonly property var span: {
        var ids = [], busy = {}
        Hyprland.workspaces.values.forEach(function (w) {
            if (w.id <= 0) return
            if (wsBox.monitor && w.monitor && w.monitor !== wsBox.monitor) return
            if (wsBox.windowsOf(w) > 0) {
                busy[w.id] = true
                ids.push(w.id)
            }
        })
        if (wsBox.activeId > 0 && ids.indexOf(wsBox.activeId) < 0) ids.push(wsBox.activeId)
        ids.sort(function (a, b) { return a - b })
        if (Theme.showEmptyWorkspaces && ids.length > 1) {
            var all = []
            for (var i = ids[0]; i <= ids[ids.length - 1]; i++) all.push(i)
            ids = all
        }
        return { ids: ids, busy: busy }
    }
    readonly property int count: span.ids.length
    readonly property int active: span.ids.indexOf(activeId)

    ListModel { id: wsModel }
    function syncDots() {
        while (wsModel.count < count) wsModel.append({})
        while (wsModel.count > count) wsModel.remove(wsModel.count - 1)
    }
    onCountChanged: syncDots()
    Component.onCompleted: syncDots()

    Grid {
        x: wsBox.vertical ? (parent.width - width) / 2 : wsBox.pad
        y: wsBox.vertical ? wsBox.pad : (parent.height - height) / 2
        columns: wsBox.vertical ? 1 : Math.max(1, wsBox.count)
        spacing: wsBox.gap

        Repeater {
            model: wsModel
            delegate: Rectangle {
                id: wsDot
                required property int index
                readonly property int wsId: wsBox.span.ids[index] || 0
                readonly property bool current: index === wsBox.active
                readonly property bool busy: !!wsBox.span.busy[wsId]
                property bool shown: false
                Component.onCompleted: shown = true
                readonly property real full: current ? 2 * wsBox.dot : wsBox.dot
                width: wsBox.vertical ? wsBox.dot : (shown ? full : 0)
                height: wsBox.vertical ? (shown ? full : 0) : wsBox.dot
                radius: Theme.round(Math.min(wsBox.dot, Math.max(1, Math.min(width, height))))
                color: current ? Theme.accent : (wsArea.containsMouse ? Theme.text : Theme.textMuted)
                opacity: current || busy || wsArea.containsMouse || !Theme.showEmptyWorkspaces ? 1 : 0.45
                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on color { ColorAnimation { duration: 200 } }

                MouseArea {
                    id: wsArea
                    anchors.fill: parent
                    anchors.margins: -Theme.s(4)
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wsBox.stage.goToWorkspace(wsDot.wsId)
                }
            }
        }
    }
}
