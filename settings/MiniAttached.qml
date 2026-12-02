import QtQuick
import qs.widgets
import qs.bar

Item {
    id: att

    property real start: 0
    property real span: 0
    property real thick: 0
    property real curve: 0
    property real fillet: 0
    property color ink: "white"
    property bool flushStart: false
    property bool flushEnd: false

    x: start
    width: span
    height: thick

    FusedShape {
        readonly property real lead: att.flushStart ? 0 : att.fillet
        readonly property real tail: att.flushEnd ? 0 : att.fillet
        x: -lead
        width: att.width + lead + tail
        height: att.height + (att.flushStart || att.flushEnd ? att.fillet : 0)
        edge: "top"
        fillet: att.fillet
        filletStart: lead
        filletEnd: tail
        radius: att.curve
        ear: att.fillet
        earStart: att.flushStart
        earEnd: att.flushEnd
        outline: false
        fill: att.ink
    }
}
