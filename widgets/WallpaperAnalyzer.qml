import QtQuick
import Quickshell
import qs.services

Item {
    id: root

    width: 64
    height: 36
    opacity: 0.01
    z: -1

    property var done: null
    property string grab: ""
    property int job: 0
    readonly property string token: Math.random().toString(36).slice(2)
    readonly property string file: Quickshell.cachePath("analyze-" + token + "-" + job + ".png")

    function analyze(path, callback) {
        cancel()
        done = callback
        picture.source = Theme.fileUrl(path)
    }

    function cancel() {
        done = null
        picture.source = ""
        if (grab !== "") {
            canvas.unloadImage(grab)
            Quickshell.execDetached(["rm", "-f", file])
        }
        grab = ""
        job++
    }

    function take() {
        var current = job
        var ok = picture.grabToImage(function (result) {
            if (current !== root.job) return
            if (!result.saveToFile(root.file)) {
                root.cancel()
                return
            }
            root.grab = Theme.fileUrl(root.file)
            canvas.loadImage(root.grab)
        }, Qt.size(64, 36))
        if (!ok) cancel()
    }

    Image {
        id: picture
        anchors.fill: parent
        sourceSize.width: 256
        fillMode: Image.Stretch
        asynchronous: true
        cache: false
        onStatusChanged: {
            if (status === Image.Ready) Qt.callLater(root.take)
            else if (status === Image.Error) root.cancel()
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        onImageLoaded: if (root.grab !== "" && isImageLoaded(root.grab)) requestPaint()
        onPaint: {
            if (!root.done || root.grab === "" || !isImageLoaded(root.grab)) return
            var ctx = getContext("2d")
            ctx.reset()
            ctx.drawImage(root.grab, 0, 0, width, height)
            var pixels = ctx.getImageData(0, 0, width, height).data
            var callback = root.done
            root.cancel()
            callback(pixels)
        }
    }
}
