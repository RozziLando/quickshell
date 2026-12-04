import QtQuick
import Quickshell.Networking
import Quickshell.Bluetooth
import qs.services
import qs.widgets
import qs.island

Item {
    id: barItem

    required property string kind
    required property var stage
    property Item pill: null

    readonly property bool vertical: Theme.barVertical
    readonly property int thick: stage.itemSize
    readonly property int pad: Theme.s(8)

    readonly property int length: {
        if (special.active) return special.item ? special.item.length : thick
        return thick
    }

    visible: !(kind === "power" && stage.powerOpen)
    implicitWidth: vertical ? thick : length
    implicitHeight: vertical ? length : thick
    Behavior on implicitWidth { enabled: barItem.kind === "workspaces" && barItem.stage.settled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    Behavior on implicitHeight { enabled: barItem.kind === "workspaces" && barItem.stage.settled; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    readonly property bool veiled: !!pill && pill.activeOwner !== ""
    enabled: !veiled
    FadeIn { active: !barItem.veiled; pause: 100; duration: 250 }

    readonly property bool hovered: hover.hovered
    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (hovered && barItem.kind === "clock" && Theme.hoverControl && barItem.clickable && !PanelGuard.fresh()) hoverOpen.restart()
            else hoverOpen.stop()
        }
    }
    Timer {
        id: hoverOpen
        interval: 220
        onTriggered: {
            if (!hover.hovered || !Theme.hoverControl || !barItem.clickable || !barItem.stage) return
            var owner = barItem.stage.mainPanel.owner
            if (owner === "control" || owner === "clockpanel") return
            barItem.stage.activate("clock", barItem)
        }
    }

    Component.onCompleted: stage.registerItem(kind, barItem)
    Component.onDestruction: stage.unregisterItem(kind, barItem)

    readonly property bool clickable: kind !== "workspaces" && (kind !== "network" || Controls.hasWifi)
        && (kind !== "clock" || Theme.controlCenter || Controls.clockParts(!!stage && stage.pillsBar).length > 0)

    Rectangle {
        visible: barItem.kind === "notifications" && barItem.stage.notificationCount > 0
        x: barItem.width / 2 + barItem.iconSize * 0.18
        y: barItem.height / 2 - barItem.iconSize * 0.5
        width: Theme.s(6)
        height: width
        radius: Theme.round(width)
        color: Theme.accent
    }

    MouseArea {
        anchors.fill: parent
        enabled: barItem.clickable
        cursorShape: Qt.PointingHandCursor
        onClicked: barItem.stage.activate(barItem.kind, barItem)
    }

    readonly property real iconSize: Math.round(thick * 0.5)

    LineIcon {
        anchors.centerIn: parent
        visible: ["search", "themes", "power", "display", "bluetooth", "network", "notifications"].indexOf(barItem.kind) >= 0
        size: barItem.iconSize
        kind: ({
            "search": "search",
            "themes": "palette",
            "power": "power",
            "display": "sun",
            "bluetooth": "bluetooth",
            "network": Controls.hasWifi ? "wifi" : "ethernet",
            "notifications": "bell"
        })[barItem.kind] || ""
        level: barItem.kind === "network" && Controls.hasWifi ? barItem.wifiLevel : -1
        color: barItem.kind === "bluetooth" && !barItem.bluetoothOn ? Theme.textMuted
             : barItem.kind === "network" && Controls.hasWifi && !Networking.wifiEnabled ? Theme.textMuted
             : Theme.text
    }

    readonly property bool bluetoothOn: !!(Bluetooth.defaultAdapter && Bluetooth.defaultAdapter.enabled)

    readonly property int wifiLevel: kind === "network" && Networking.wifiEnabled ? Controls.wifiLevel(Controls.wifiNetwork) : 0

    Loader {
        anchors.centerIn: parent
        active: barItem.kind === "audio"
        sourceComponent: AudioIndicator {
            width: barItem.thick * 0.8
            height: barItem.thick * 0.8
        }
    }

    Loader {
        anchors.centerIn: parent
        active: barItem.kind === "sysmon"
        sourceComponent: BatteryIndicator {
            width: barItem.thick * 0.8
            height: barItem.thick * 0.8
        }
    }

    Loader {
        anchors.centerIn: parent
        active: barItem.kind === "logo"
        sourceComponent: DistroLogo {
            width: Math.round(barItem.thick * 0.62)
            height: width
        }
    }

    readonly property bool islandClock: !!pill && pill.islandLike && !vertical
    readonly property bool timeHidden: kind === "clock" && !!stage && !stage.pillsBar && !!stage.mainPanel
        && stage.mainPanel.owner === "control" && Controls.items.indexOf("clock") >= 0

    Loader {
        id: special
        anchors.fill: parent
        active: barItem.kind === "clock" || barItem.kind === "workspaces"
        sourceComponent: barItem.kind === "clock" ? clockPart : workspacesPart
    }

    Component {
        id: clockPart
        BarClock {
            vertical: barItem.vertical
            large: barItem.islandClock
            timeHidden: barItem.timeHidden
            pad: barItem.pad
        }
    }

    Component {
        id: workspacesPart
        BarWorkspaces {
            stage: barItem.stage
            vertical: barItem.vertical
            pad: barItem.pad
        }
    }
}
