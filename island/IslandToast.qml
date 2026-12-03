import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.bar
import qs.services

PanelWindow {
    id: win

    readonly property var popup: host
    readonly property string barEdge: "top"
    readonly property bool vertical: false
    readonly property bool pillsAttached: false
    readonly property rect barRect: Qt.rect(0, 0, 0, 0)
    readonly property int gap: 0
    readonly property int inset: Theme.edgeGap + Theme.s(14)

    function anchorHovered(owner) { return false }
    function pillRoom(pill) { return { before: 0, after: 0 } }
    function toastPlace(id, popup, w, h) {
        return { mode: "corner", v: "top", h: "right", top: inset, bottom: inset, left: inset, right: inset }
    }

    anchors {
        top: true
        right: true
    }
    implicitWidth: Theme.s(480)
    implicitHeight: Theme.s(190)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: host.active || host.shownBox
    mask: Region { item: host.active ? host.frameItem : null }
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool toastShown: host.active
    onToastShownChanged: EscBridge.hold(toastShown)
    Component.onDestruction: if (toastShown) EscBridge.hold(false)
    Connections {
        target: EscBridge
        function onDismissed() { if (host.owner !== "") host.close(host.owner) }
    }

    BarPopup {
        id: host
        anchors.fill: parent
        stage: win
        toast: true
    }
}
