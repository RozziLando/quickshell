import QtQuick

Item {
    id: root

    required property var island
    property bool shown: false
    property int interval: 400
    property bool hold: false
    property bool paused: false

    signal expired()

    function stop() { timer.stop() }

    visible: false
    width: 0
    height: 0

    Connections {
        target: root.island
        function onHoveredChanged() {
            if (root.island.hovered) timer.stop()
            else if (root.shown && !root.paused) timer.restart()
        }
    }

    Timer {
        id: timer
        interval: root.interval
        onTriggered: {
            if (root.hold) restart()
            else root.expired()
        }
    }
}
