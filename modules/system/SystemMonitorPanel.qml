import QtQuick
import qs.services
import qs.widgets

Item {
    id: root
    required property var island
    property bool warm: false
    width: shown ? parent.width : openWidth
    height: shown ? parent.height : openHeight

    readonly property string ownerId: "sysmon"
    readonly property bool shown: island.owner === ownerId

    readonly property real sizeFactor: 0.88
    function u(value) { return Theme.s(value * sizeFactor) }

    readonly property int pad: u(18)
    readonly property int openWidth: u(330) + 2 * pad + 2 * island.topRadius
    readonly property int openHeight: monitor.implicitHeight + 2 * pad

    function toggle() {
        if (shown) {
            island.close(ownerId)
            return
        }
        island.open(ownerId, openWidth, openHeight, true)
        island.grabOwner = ownerId
    }

    HoverClose {
        island: root.island
        shown: root.shown
        interval: 250
        onExpired: root.island.close(root.ownerId)
    }

    onOpenHeightChanged: if (shown) island.open(ownerId, openWidth, openHeight, island.wantsKeyboard)

    SystemMonitor {
        id: monitor
        x: root.pad + root.island.topRadius
        y: root.pad
        width: parent.width - 2 * x
        sizeFactor: root.sizeFactor
        cardRadius: root.island.defaultRadius
        active: root.shown
        warm: root.warm

        visible: root.shown
        FadeIn { active: root.shown; pause: 160; duration: 220 }
    }
}
