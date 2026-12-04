import QtQuick
import qs.services
import qs.widgets

Item {
    id: bloom

    required property var host
    required property var stage

    property rect r: host.bloomRect
    property real radius: host.bloomRadius
    property bool shown: host.bloomShown

    visible: shown
    x: 0
    y: 0
    width: stage.width
    height: stage.height
    layer.enabled: Theme.glowEnabled && !Theme.darkShadow && visible && bloom.stage.pillsAttached && !bloom.stage.mergedPills
    layer.effect: SoftGlow {}

    RectShadow {
        visible: Theme.shadowEnabled && !bloom.stage.pillsAttached
        x: bloom.r.x
        y: bloom.r.y
        width: bloom.r.width
        height: bloom.r.height
        radius: bloomGlass.radius
    }

    GlassRect {
        id: bloomGlass
        visible: !bloom.stage.pillsAttached
        x: bloom.r.x
        y: bloom.r.y
        width: bloom.r.width
        height: bloom.r.height
        radius: Math.min(bloom.radius, width / 2, height / 2)
    }

    Loader {
        anchors.fill: parent
        active: Theme.darkShadow && bloom.visible && bloom.stage.pillsAttached && !bloom.stage.mergedPills
        sourceComponent: LowShadow { source: edgeHost }
    }

    Item {
        id: edgeHost
        anchors.fill: parent

        EdgeShape {
            visible: bloom.stage.pillsAttached
            stage: bloom.stage
            merged: bloom.stage.mergedPills
            box: bloom.r
            radius: bloom.radius
            readonly property real a0: bloom.stage.vertical ? bloom.r.y : bloom.r.x
            readonly property real a1: a0 + (bloom.stage.vertical ? bloom.r.height : bloom.r.width)
            flushStart: a0 <= bloom.stage.barStart + 0.5
            flushEnd: a1 >= bloom.stage.barStart + bloom.stage.barLength - 0.5
        }
    }
}
