import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.widgets

PanelWindow {
    id: win

    required property int frameSize
    required property int frameRadius

    readonly property var hyprMonitor: Hyprland.monitorFor(win.screen)
    readonly property bool fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace
                                          && hyprMonitor.activeWorkspace.hasFullscreen)
    readonly property int reserved: fullscreen ? 0 : frameSize

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        visible: !win.fullscreen

        layer.enabled: Theme.glowEnabled && !Theme.darkShadow && visible
        layer.effect: SoftGlow {}

        LowShadow {
            anchors.fill: parent
            source: ring
        }

        Item {
            id: ring
            anchors.fill: parent
            layer.enabled: Theme.glass && visible
            layer.effect: LiquidGlass { outside: Qt.vector4d(1, 1, 1, 1) }

            readonly property real band: Math.max(width, height)
            readonly property real hole: Math.max(0, Math.min(win.frameRadius, width / 4, height / 4))

            Rectangle {
                x: win.frameSize - ring.band
                y: win.frameSize - ring.band
                width: ring.width - 2 * win.frameSize + 2 * ring.band
                height: ring.height - 2 * win.frameSize + 2 * ring.band
                radius: ring.hole + ring.band
                color: "transparent"
                border.width: ring.band
                border.color: Theme.panel
            }
        }
    }
}
