pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property ListModel model: ListModel {}
    property int sequence: 0

    PersistentProperties {
        id: persist
        reloadableId: "notificationLog"
        property string saved: "[]"
        onLoaded: root.restore()
    }

    function restore() {
        var list = []
        try { list = JSON.parse(persist.saved) } catch (e) {}
        if (model.count > 0 || !Array.isArray(list)) return
        list.forEach(function (e) {
            root.sequence = Math.max(root.sequence, e.nid)
            model.append(e)
        })
    }

    function store() {
        var out = []
        for (var i = 0; i < model.count; i++) {
            var e = model.get(i)
            out.push({ nid: e.nid, app: e.app, summary: e.summary, body: e.body, icon: e.icon,
                       rounded: e.rounded, desktopEntry: e.desktopEntry, time: e.time })
        }
        persist.saved = JSON.stringify(out)
    }

    Connections {
        target: root.model
        function onCountChanged() { Qt.callLater(root.store) }
    }

    function add(entry) {
        sequence += 1
        entry.nid = sequence
        model.insert(0, entry)
        if (model.count > 30) model.remove(30, model.count - 30)
        Qt.callLater(store)
        return sequence
    }

    function indexOf(id) {
        for (var i = 0; i < model.count; i++) if (model.get(i).nid === id) return i
        return -1
    }

    function remove(id) {
        var i = indexOf(id)
        if (i >= 0) model.remove(i)
    }

    function update(id, values) {
        var i = indexOf(id)
        if (i < 0) return
        model.set(i, values)
        Qt.callLater(store)
    }
}
