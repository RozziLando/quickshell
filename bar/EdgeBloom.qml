import QtQuick
import qs.services
import qs.widgets

Item {
    id: bloom

    required property var host
    required property var stage

    visible: stage.pillsAttached && host.attach !== "none" && !host.pillMode && host.shownBox
    x: 0
    y: 0
    width: stage.width
    height: stage.height
    layer.enabled: Theme.glowEnabled && !Theme.darkShadow && visible && !stage.mergedPills
    layer.effect: SoftGlow {}

    Loader {
        anchors.fill: parent
        active: Theme.darkShadow && bloom.visible && !bloom.stage.mergedPills
        sourceComponent: LowShadow { source: edgeHost }
    }

    Item {
        id: edgeHost
        anchors.fill: parent

        EdgeShape {
            stage: bloom.stage
            merged: bloom.stage.mergedPills
            box: Qt.rect(bloom.host.boxX, bloom.host.boxY, bloom.host.animW, bloom.host.animH)
            radius: bloom.host.cornerRadius
            flushStart: bloom.host.flush === "start"
            flushEnd: bloom.host.flush === "end"
        }
    }
}
