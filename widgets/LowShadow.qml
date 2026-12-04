import QtQuick
import QtQuick.Effects
import qs.services

Item {
    id: root

    property Item source: null
    property bool drop: true
    readonly property int step: 4
    readonly property int pad: 16
    readonly property int lowW: Math.max(1, Math.ceil((width + 2 * pad) / step))
    readonly property int lowH: Math.max(1, Math.ceil((height + 2 * pad) / step))

    visible: Theme.darkShadow && width > 0 && height > 0

    ShaderEffectSource {
        id: low
        sourceItem: root.visible ? root.source : null
        sourceRect: Qt.rect(-root.pad, -root.pad, root.lowW * root.step, root.lowH * root.step)
        width: root.lowW
        height: root.lowH
        textureSize: Qt.size(root.lowW, root.lowH)
        visible: false
    }

    Item {
        width: root.lowW
        height: root.lowH
        x: -root.pad
        y: -root.pad + (root.drop ? Theme.s(3) : 0)
        scale: root.step
        transformOrigin: Item.TopLeft
        opacity: 0.565
        layer.enabled: root.visible
        layer.smooth: true

        MultiEffect {
            anchors.fill: parent
            source: low
            autoPaddingEnabled: false
            brightness: -1
            blurEnabled: true
            blur: 0.6
            blurMax: 6
        }
    }
}
