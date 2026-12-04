import QtQuick
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.services
import qs.widgets

Item {
    id: root
    required property var island
    readonly property bool inBar: "stage" in island
    readonly property bool shrinking: lingering && inBar && !island.plainMode
    width: shown || shrinking ? parent.width : openWidth
    height: shown || shrinking ? parent.height : openHeight

    readonly property string ownerId: "osd"
    readonly property bool shown: island.owner === ownerId

    readonly property real sizeFactor: 0.968
    function u(value) { return Theme.s(value * sizeFactor) }

    readonly property int sliderH: u(24)
    readonly property int topPad: island.floating ? Math.floor((island.idleH - sliderH) / 2) : u(12)
    readonly property int bottomPad: island.floating ? island.idleH - sliderH - topPad : u(16)
    readonly property int fitPad: height > sliderH ? Math.floor((height - sliderH) / 2) : topPad
    readonly property int sidePad: island.floating ? island.topRadius + Math.max(topPad, fitPad) : u(24)
    readonly property int openWidth: u(280)
    readonly property int openHeight: topPad + sliderH + bottomPad

    property int timeout: 1500

    property string kind: "volume"

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property bool audioAvailable: !!(sink && sink.audio)
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    property bool ready: false
    Timer {
        interval: 2500
        running: true
        onTriggered: root.ready = true
    }

    property bool sinkSwitching: false
    onSinkChanged: {
        sinkSwitching = true
        sinkSettle.restart()
    }
    Timer {
        id: sinkSettle
        interval: 800
        onTriggered: root.sinkSwitching = false
    }

    Connections {
        target: root.audioAvailable ? root.sink.audio : null
        function onVolumeChanged() { if (!root.sinkSwitching) root.show("volume") }
        function onMutedChanged() { if (!root.sinkSwitching) root.show("volume") }
    }

    Connections {
        target: Brightness
        function onDisplayChangedExternally() { root.show("display") }
        function onKeyboardChangedExternally() { root.show("keyboard") }
    }

    function pop(which) {
        if (["volume", "display", "keyboard"].indexOf(which) < 0) return
        if (which === "volume" && !audioAvailable) return
        if (which === "display" && !Brightness.displayAvailable) return
        if (which === "keyboard" && !Brightness.keyboardAvailable) return
        if (which !== "volume") Brightness.poke()
        show(which, true)
    }

    Connections {
        target: OsdKeys
        function onPopped(kind) { root.pop(kind) }
    }

    IpcHandler {
        target: "osd"
        function pop(kind: string): void { root.pop(kind) }
    }

    function show(which, urgent) {
        if (!ready || (!urgent && Controls.levelHeld())) return
        var o = island.owner
        if (!urgent && o !== "" && o !== ownerId && (island.panelOpen || (o !== "media" && o !== "notif"))) return

        kind = which
        if (inBar) island.urgent = urgent === true
        island.open(ownerId, openWidth, openHeight)
        if (inBar) island.urgent = false
        hideTimer.restart()
    }

    Timer {
        id: hideTimer
        interval: root.timeout
        onTriggered: {
            if (root.island.hovered || slider.dragging) restart()
            else root.island.close(root.ownerId)
        }
    }

    MiniSlider {
        id: slider
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: root.sidePad
            rightMargin: root.sidePad
            topMargin: root.island.floating ? Math.max(root.topPad, root.fitPad) : root.topPad
        }
        height: root.sliderH
        sizeFactor: root.sizeFactor
        showPercent: false
        iconClickable: root.kind === "volume"

        icon: root.kind === "volume" ? "volume"
              : root.kind === "display" ? "sun" : "keyboard"
        value: root.kind === "volume" ? (root.audioAvailable ? root.sink.audio.volume : 0)
             : root.kind === "display" ? Brightness.displayLevel : Brightness.keyboardLevel
        muted: root.kind === "volume" && root.audioAvailable && root.sink.audio.muted

        onMoved: value => {
            if (root.kind === "volume") {
                if (root.audioAvailable)
                    root.sink.audio.volume = Math.max(0, Math.min(1, value))
            } else if (root.kind === "display") {
                Brightness.setDisplay(value)
            } else {
                Brightness.setKeyboard(value)
            }
            hideTimer.restart()
        }
        onIconClicked: {
            if (root.kind === "volume" && root.audioAvailable) root.sink.audio.muted = !root.sink.audio.muted
        }

        visible: root.shown || (root.lingering && root.island.owner === "")
        opacity: 0
        SequentialAnimation {
            id: fadeIn
            PauseAnimation { id: fadePause; duration: 120 }
            NumberAnimation { target: slider; property: "opacity"; to: 1; duration: 180 }
        }
        NumberAnimation { id: fadeOut; target: slider; property: "opacity"; to: 0; duration: 160 }
    }

    property bool lingering: false
    Timer {
        id: lingerEnd
        interval: 450
        onTriggered: root.lingering = false
    }
    onShownChanged: {
        if (shown) {
            lingerEnd.stop()
            fadeOut.stop()
            lingering = false
            if (slider.opacity < 1) {
                fadePause.duration = slider.opacity > 0 ? 0 : 120
                fadeIn.restart()
            }
        } else if (inBar && island.owner === "") {
            fadeIn.stop()
            lingering = true
            lingerEnd.restart()
            if (shrinking) fadeOut.restart()
        } else {
            fadeIn.stop()
            slider.opacity = 0
        }
    }
    onLingeringChanged: if (!lingering && !shown) {
        fadeIn.stop()
        slider.opacity = 0
    }
}
