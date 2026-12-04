import QtQuick
import qs.services

Item {
    id: root

    property real sizeFactor: 1.0
    function u(value) { return Theme.s(value * sizeFactor) }

    property real value: 0
    property bool muted: false
    property string icon: "volume"
    property bool showPercent: true
    property bool iconClickable: true

    signal moved(real value)
    signal iconClicked()

    property bool dragging: false
    property real dragValue: 0
    property bool settling: false
    readonly property real shownValue: Math.max(0, Math.min(1, dragging || settling ? dragValue : value))
    onValueChanged: if (settling && Math.abs(value - dragValue) < 0.02) settling = false
    Timer {
        id: settle
        interval: 600
        onTriggered: root.settling = false
    }
    property real animValue: shownValue
    Behavior on animValue {
        enabled: !root.dragging && !root.settling && root.visible
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    width: parent ? parent.width : 0
    height: u(22)

    function send(level) {
        Controls.touchLevel()
        moved(level)
    }

    function setFromX(x) {
        var knob = track.height
        dragValue = Math.max(0, Math.min(1, (x - knob / 2) / Math.max(1, track.width - knob)))
        if (!throttle.running) throttle.start()
    }

    Timer {
        id: throttle
        interval: 100
        onTriggered: root.send(root.dragValue)
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: Theme.round(height)
        color: Theme.track

        Rectangle {
            id: fill
            height: parent.height
            radius: Theme.round(height)
            width: root.animValue <= 0.001 ? 0 : height + root.animValue * (track.width - height)
            color: root.muted ? Theme.textDisabled : Theme.accent
        }

        LineIcon {
            anchors.left: parent.left
            anchors.leftMargin: root.u(7)
            anchors.verticalCenter: parent.verticalCenter
            size: root.u(12)
            kind: root.muted && root.icon === "volume" ? "volume-mute" : root.icon
            color: fill.width > root.u(24) ? Theme.background : Theme.text
        }

        Text {
            visible: root.showPercent
            anchors.right: parent.right
            anchors.rightMargin: root.u(9)
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(root.shownValue * 100) + "%"
            color: fill.width > track.width - root.u(36) ? Theme.background : Theme.textSecondary
            font.pixelSize: root.u(9)
            font.family: Theme.fontFamily
        }

        MouseArea {
            anchors.fill: parent
            preventStealing: true
            onPressed: mouse => {
                root.dragging = true
                root.setFromX(mouse.x)
            }
            onPositionChanged: mouse => {
                if (pressed) root.setFromX(mouse.x)
            }
            onReleased: {
                throttle.stop()
                root.send(root.dragValue)
                root.settling = true
                settle.restart()
                root.dragging = false
            }
            onCanceled: {
                throttle.stop()
                root.dragging = false
            }
        }

        MouseArea {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: root.u(26)
            enabled: root.iconClickable
            visible: enabled
            onClicked: {
                Controls.touchLevel()
                root.iconClicked()
            }
        }
    }
}
