import QtQuick
import Quickshell
import qs.services

Item {
    id: root

    property bool vertical: false
    property bool large: false
    property bool timeHidden: false
    property int pad: 0

    readonly property int length: (vertical ? clockColumn.implicitHeight : clockRow.implicitWidth) + 2 * pad

    Component.onCompleted: updateClock()

    property string timeText: ""
    property string dateText: ""
    property var dateParts: []

    function updateClock() {
        var now = new Date()
        timeText = Qt.formatDateTime(now, "hh:mm")
        var parts = []
        if (Theme.clockWeekday) parts.push(Qt.locale("en_US").dayName(now.getDay(), Locale.ShortFormat))
        if (Theme.clockDay) parts.push(Qt.formatDateTime(now, "dd"))
        if (Theme.clockMonth) parts.push(Qt.locale("en_US").monthName(now.getMonth(), Locale.ShortFormat))
        var joined = parts.join(" ")
        if (joined === dateText && parts.length === dateParts.length) return
        dateParts = parts
        dateText = joined
    }

    SystemClock {
        precision: SystemClock.Minutes
        onDateChanged: root.updateClock()
    }

    Connections {
        target: Theme
        function onClockWeekdayChanged() { root.updateClock() }
        function onClockDayChanged() { root.updateClock() }
        function onClockMonthChanged() { root.updateClock() }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Theme.s(8)
        height: width
        radius: Theme.round(width)
        color: Theme.accent
        opacity: root.timeHidden ? 1 : 0
        scale: root.timeHidden ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
    }

    Row {
        id: clockRow
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: Theme.s(8)
        opacity: root.timeHidden ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 200 } }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.dateText !== ""
            text: root.dateText
            color: Theme.textSecondary
            font.pixelSize: Theme.s(12)
            font.family: Theme.fontFamily
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: root.large ? -Theme.s(1) : 0
            text: root.timeText
            color: Theme.text
            font.pixelSize: root.large ? Theme.s(15) : Theme.s(13.5)
            font.bold: true
            font.family: Theme.fontFamily
            font.features: { "tnum": 1 }
        }
    }

    Column {
        id: clockColumn
        visible: root.vertical
        anchors.centerIn: parent
        opacity: root.timeHidden ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 200 } }
        spacing: Theme.s(1)

        Repeater {
            model: root.vertical ? root.timeText.split(":") : []
            delegate: Text {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                color: Theme.text
                font.pixelSize: Theme.s(13.5)
                font.bold: true
                font.family: Theme.fontFamily
                font.features: { "tnum": 1 }
            }
        }
        Item { width: 1; height: root.dateParts.length > 0 ? Theme.s(4) : 0 }
        Repeater {
            model: root.vertical ? root.dateParts : []
            delegate: Text {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                text: modelData
                color: Theme.textSecondary
                font.pixelSize: Theme.s(10)
                font.family: Theme.fontFamily
            }
        }
    }
}
