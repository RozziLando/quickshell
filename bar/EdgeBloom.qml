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
    layer.enabled: Theme.shadowEnabled && visible
    layer.effect: SoftGlow {}

    EdgeShape {
        stage: bloom.stage
        box: Qt.rect(bloom.host.boxX, bloom.host.boxY, bloom.host.animW, bloom.host.animH)
        radius: bloom.host.cornerRadius
        flushStart: bloom.host.flush === "start"
        flushEnd: bloom.host.flush === "end"
    }
}
