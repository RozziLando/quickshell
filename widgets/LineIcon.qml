import QtQuick
import qs.services

Item {
    id: root
    property string kind: ""
    property color color: Theme.text
    property int size: Theme.s(20)
    property int level: -1

    width: size
    height: size

    readonly property string glyph: Icons.glyph(kind, level)

    Text {
        anchors.centerIn: parent
        visible: root.glyph !== ""
        text: root.glyph
        textFormat: Text.PlainText
        color: root.color
        font.family: Icons.family
        font.pixelSize: root.size
        renderType: Text.QtRendering
    }

    Loader {
        anchors.fill: parent
        active: root.glyph === "" && root.kind !== ""
        sourceComponent: LineIconClassic {
            kind: root.kind
            color: root.color
            level: root.level
        }
    }
}
