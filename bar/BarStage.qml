import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs.services
import qs.widgets
import qs.modules
import qs.modules.controlcenter
import qs.modules.media
import qs.modules.system

PanelWindow {
    id: stage

    property var lock: null

    screen: Theme.mainScreen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-bar"
    WlrLayershell.keyboardFocus: panel.owner !== "" || PanelGuard.holdKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string barEdge: Theme.barPosition
    readonly property bool vertical: Theme.barVertical
    readonly property string style: Theme.barStyle
    readonly property bool floatingBar: style === "floating"
    readonly property bool attachedBar: style === "attached"
    readonly property bool integratedBar: style === "integrated"
    readonly property bool transparentBar: style === "transparent"
    readonly property bool pillsBar: style === "pills" || style === "pillsAttached"
    readonly property bool pillsAttached: style === "pillsAttached"
    readonly property bool mergedPills: pillsAttached && frameOn && !fullscreen
    readonly property int pillFillet: pillsAttached ? Math.round(Theme.s(10) * Theme.roundness) : 0
    readonly property int pillSpace: Theme.s(8) + 2 * pillFillet
    readonly property bool bareBar: transparentBar || pillsBar
    readonly property bool frameOn: Theme.barFrame
    readonly property int thick: Theme.s(34)
    readonly property int gap: floatingBar || (pillsBar && !pillsAttached) ? Theme.edgeGap
                             : pillsAttached && frameOn && !fullscreen ? frameSize : 0
    readonly property int attachFillet: attachedBar ? Math.round(Theme.s(10) * Theme.roundness) : 0
    readonly property int popupFillet: Math.round(Theme.s(22) * Theme.roundness)
    property int hyprGaps: 0
    property int hyprRounding: 0
    readonly property int windowGaps: Theme.hyprGaps ? Theme.edgeGap : hyprGaps
    readonly property int windowRounding: Theme.hyprRounding ? Theme.radius : hyprRounding
    readonly property int concentric: Math.max(0, windowRounding + Math.min(windowRounding, windowGaps))
    readonly property int ear: integratedBar && Theme.barCurves && !frameOn ? concentric : 0
    readonly property int frameRadius: Math.min(concentric, alongSize / 4)

    Process {
        id: hyprRead
        command: ["sh", "-c", "hyprctl -j getoption general:gaps_out; echo '---'; hyprctl -j getoption decoration:rounding"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = text.split("---")
                try {
                    var g = JSON.parse(parts[0])
                    var v = g.int !== undefined ? g.int : parseInt(String(g.css || "0").trim().split(/\s+/)[0])
                    stage.hyprGaps = isNaN(v) ? 0 : v
                } catch (e) {}
                try {
                    var r = JSON.parse(parts[1])
                    stage.hyprRounding = r.int !== undefined ? r.int : 0
                } catch (e) {}
            }
        }
    }
    Timer {
        id: hyprReadLater
        interval: 500
        onTriggered: hyprRead.running = true
    }
    Connections {
        target: Theme
        function onHyprRoundingChanged() { hyprReadLater.restart() }
        function onHyprGapsChanged() { hyprReadLater.restart() }
        function onRadiusChanged() { hyprReadLater.restart() }
        function onEdgeGapChanged() { hyprReadLater.restart() }
    }
    readonly property int itemSize: thick
    readonly property int extent: gap + thick
    readonly property int frameSize: frameOn ? Theme.s(6) : 0

    readonly property var hyprMonitor: Hyprland.monitorFor(stage.screen)
    readonly property bool fullscreen: !!(hyprMonitor && hyprMonitor.activeWorkspace
                                          && hyprMonitor.activeWorkspace.hasFullscreen)

    function coversBar(o) {
        if (!o.at || !o.size || !hyprMonitor) return false
        var x = o.at[0] - hyprMonitor.x, y = o.at[1] - hyprMonitor.y, w = o.size[0], h = o.size[1]
        var a0 = barStart, a1 = barStart + barLength, d = extent + Theme.s(6)
        var lo = vertical ? y : x, hi = vertical ? y + h : x + w
        if (hi <= a0 || lo >= a1) return false
        if (barEdge === "top") return y < d
        if (barEdge === "bottom") return y + h > height - d
        if (barEdge === "left") return x < d
        return x + w > width - d
    }

    readonly property var workspaceWindows: {
        var r = { covered: false, floating: 0 }
        var ws = hyprMonitor ? hyprMonitor.activeWorkspace : null
        if (!Theme.autoHide || !ws) return r
        var mi = hyprMonitor.lastIpcObject || {}
        var special = mi.specialWorkspace && mi.specialWorkspace.name ? mi.specialWorkspace.name : ""
        var list = Hyprland.toplevels.values
        for (var i = 0; i < list.length; i++) {
            var w = list[i].workspace
            if (w !== ws && !(special !== "" && w && w.name === special)) continue
            var o = list[i].lastIpcObject || {}
            if (o.floating === true) r.floating++
            if (o.floating !== true || coversBar(o)) r.covered = true
        }
        return r
    }
    readonly property bool hasWindows: workspaceWindows.covered

    Timer {
        interval: 400
        repeat: true
        running: Theme.autoHide && stage.workspaceWindows.floating > 0
        onTriggered: Hyprland.refreshToplevels()
    }

    property bool peek: false
    readonly property bool busy: panel.owner !== ""
    readonly property bool overlayOpen: (busy && !!panel.place.solo) || mediaHost.active || osdHost.active
    property bool holdHidden: false
    onOverlayOpenChanged: {
        if (!overlayOpen) holdHidden = false
        else if (!revealed) holdHidden = true
    }
    readonly property bool revealed: !holdHidden && (peek || (busy && !panel.place.solo) || (!fullscreen && (!Theme.autoHide || !hasWindows)))
    onRevealedChanged: toastHosts.forEach(function (h) {
        if (!h.active) return
        var next = h.place.forced ? stage.placementFor(h.owner, true, h, true, h.place.forced)
            : stage.toastPlace(h.owner, h, h.lastW, h.lastH)
        if (!next) return
        if (h.place.mode === "corner" && next.mode === "corner") h.place = next
        else if (next.mode !== "pill" || next.pill !== h.place.pill) h.move(next)
    })
    readonly property bool reserving: !fullscreen && !Theme.autoHide

    Timer {
        id: refresh
        interval: 60
        onTriggered: {
            Hyprland.refreshMonitors()
            Hyprland.refreshWorkspaces()
            if (Theme.autoHide) Hyprland.refreshToplevels()
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name
            if (n === "fullscreen" || n === "workspacev2" || n === "focusedmon" || n === "openwindow"
                || n === "closewindow" || n === "movewindowv2" || n === "activespecial"
                || n === "changefloatingmode" || n === "activewindowv2"
                || n === "createworkspacev2" || n === "destroyworkspacev2"
                || n === "monitoradded" || n === "monitorremoved")
                refresh.restart()
            if (n === "configreloaded") hyprReadLater.restart()
        }
    }
    Component.onCompleted: {
        refresh.restart()
        hyprRead.running = true
    }

    property bool settled: false
    Timer {
        running: true
        interval: 800
        onTriggered: stage.settled = true
    }

    Timer {
        id: peekEnd
        interval: 400
        onTriggered: if (!barHover.hovered && !edgeHover.hovered && !stage.busy) stage.peek = false
    }

    onBusyChanged: if (!busy && peek) peekEnd.restart()

    Timer {
        interval: 500
        repeat: true
        running: stage.peek && !stage.busy
        onTriggered: if (!cursorProc.running) cursorProc.running = true
    }

    Process {
        id: cursorProc
        command: ["hyprctl", "-j", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!stage.peek || stage.busy || !stage.hyprMonitor) return
                var p
                try { p = JSON.parse(text) } catch (e) { return }
                var x = p.x - stage.hyprMonitor.x, y = p.y - stage.hyprMonitor.y
                var reach = stage.extent + Theme.s(12)
                var inside = x >= 0 && y >= 0 && x < stage.width && y < stage.height
                var near = stage.barEdge === "top" ? y < reach
                         : stage.barEdge === "bottom" ? y > stage.height - reach
                         : stage.barEdge === "left" ? x < reach : x > stage.width - reach
                if (!inside || !near) stage.peek = false
            }
        }
    }

    readonly property real shift: revealed ? 0 : extent + Theme.s(8)
    property real slide: shift
    Behavior on slide { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

    readonly property real alongSize: vertical ? height : width
    readonly property int sectionPad: Theme.s(6)
    readonly property real contentLength: {
        var l = vertical
            ? startSection.height + centerSection.height + endSection.height
            : startSection.width + centerSection.width + endSection.width
        return l + 4 * sectionPad + 2 * cornerInset + Theme.s(24)
    }
    readonly property real cornerInset: floatingBar ? Math.min(Theme.radius, thick / 2)
                                      : attachedBar ? Math.min(Theme.radius, thick) : 0
    readonly property real barLength: {
        if (integratedBar || transparentBar) return alongSize
        if (pillsAttached) return alongSize - 2 * (frameOn && !fullscreen ? frameSize : 0)
        if (pillsBar) return alongSize - 2 * gap
        var max = alongSize - 2 * (floatingBar ? gap : attachFillet)
        return Math.max(Math.min(contentLength, max), Math.min(max, max * Theme.barLength))
    }
    readonly property real barStart: (alongSize - barLength) / 2

    readonly property rect barRect: {
        var W = width, H = height, t = thick, g = gap, s = slide, a = barStart, l = barLength
        if (barEdge === "top") return Qt.rect(a, g - s, l, t)
        if (barEdge === "bottom") return Qt.rect(a, H - g - t + s, l, t)
        if (barEdge === "left") return Qt.rect(g - s, a, t, l)
        return Qt.rect(W - g - t + s, a, t, l)
    }

    readonly property var alongRange: {
        var inset = cornerInset
        if (integratedBar) inset = frameOn ? frameSize + frameRadius : ear
        return { lo: barStart + inset + popupFillet, hi: barStart + barLength - inset - popupFillet }
    }

    readonly property rect paintBox: {
        var W = width, H = height
        if ((frameOn && !fullscreen) || (Theme.barFused && !bareBar)) return Qt.rect(0, 0, W, H)
        var depth = Math.min(vertical ? W : H, extent + Math.max(attachFillet, ear, Theme.radius) + Theme.s(8))
        if (barEdge === "top") return Qt.rect(0, 0, W, depth)
        if (barEdge === "bottom") return Qt.rect(0, H - depth, W, depth)
        if (barEdge === "left") return Qt.rect(0, 0, depth, H)
        return Qt.rect(W - depth, 0, depth, H)
    }

    readonly property real barInner: barEdge === "top" ? barRect.y + barRect.height
                                   : barEdge === "bottom" ? barRect.y
                                   : barEdge === "left" ? barRect.x + barRect.width
                                   : barRect.x

    readonly property var sections: Controls.barItemsFlat
    readonly property var pillGroups: {
        if (!pillsAttached) return Controls.barPills
        var f = Controls.barItemsFlat
        function one(l) { return l.length > 0 ? [l] : [] }
        return { start: one(f.start), center: one(f.center), end: one(f.end) }
    }

    function pillRectOf(p) {
        if (!p) return Qt.rect(0, 0, 0, 0)
        var row = p.parent, group = row ? row.parent : null
        var x = barRect.x + (group ? group.x : 0) + (row ? row.x : 0) + p.x + (vertical ? 0 : p.shift)
        var y = barRect.y + (group ? group.y : 0) + (row ? row.y : 0) + p.y + (vertical ? p.shift : 0)
        return Qt.rect(x, y, p.width, p.height)
    }

    readonly property Item mergedHost: shapes
    property var pills: []
    function registerPill(p) {
        var l = pills.slice()
        l.push(p)
        pills = l
    }
    function unregisterPill(p) {
        pills = pills.filter(function (x) { return x !== p })
        hosts.forEach(function (h) {
            if (h.place.pill !== p) return
            if (h.active) h.close(h.owner)
            h.place = { mode: "center" }
        })
    }
    function pillAt(zone, which) {
        var l = pills.filter(function (x) { return x.zone === zone })
        if (l.length === 0) return null
        l.sort(function (a, b) { return a.slot - b.slot })
        if (which === "first") return l[0]
        if (which === "last") return l[l.length - 1]
        return l[Math.floor((l.length - 1) / 2)]
    }
    readonly property var toastHosts: [toastHost, mediaHost, osdHost]
    readonly property var hosts: [panel, toastHost, mediaHost, osdHost]
    function pillBloomed(p) {
        return hosts.some(function (h) { return h.bloomShown && h.place.pill === p })
    }
    function pillOwner(p) {
        for (var i = 0; i < hosts.length; i++) {
            var h = hosts[i]
            if (h.bloomShown && h.place.pill === p) return h.owner !== "" ? h.owner : h.lastOwner
        }
        return ""
    }
    function pillActiveOwner(p) {
        for (var i = 0; i < hosts.length; i++) {
            var h = hosts[i]
            if (h.active && h.pillMode && h.place.pill === p) return h.owner
        }
        return ""
    }
    function pillTakenBy(p, list, except) {
        return list.some(function (h) { return h !== except && pillTaken(p, h) })
    }
    function toastPositionOf(host) {
        if (!Theme.toastSeparate || host === toastHost) return Theme.toastPosition
        return host === mediaHost ? Theme.mediaPosition : Theme.osdPosition
    }
    Connections {
        target: Theme
        function onToastSeparateChanged() {
            stage.toastHosts.forEach(function (h) { if (h.owner !== "") h.close(h.owner) })
        }
    }
    readonly property var mainPanel: panel

    Connections {
        target: EscBridge
        function onDismissed() {
            stage.toastHosts.forEach(function (h) { if (h.owner !== "") h.close(h.owner) })
        }
    }

    function pillBase(q) {
        var g = q.parent && q.parent.parent ? q.parent.parent : null
        return vertical ? barRect.y + (g ? g.y : 0) + q.y : barRect.x + (g ? g.x : 0) + q.x
    }
    function pillRoom(p) {
        var space = pillSpace, before = 0, after = 0, base = pillBase(p)
        pills.forEach(function (q) {
            if (q === p) return
            var len = (vertical ? q.height : q.width) + space
            if (pillBase(q) < base) before += len
            else after += len
        })
        return { before: before, after: after }
    }
    function pillShift(p) {
        if (pillTakenBy(p, hosts, null)) return 0
        var total = 0, space = pillSpace
        var list = pills.slice().sort(function (a, b) { return pillBase(a) - pillBase(b) })
        hosts.forEach(function (h) {
            if (!(h.active && h.pillMode) || !h.place.pill) return
            var b = h.place.pill, bi = list.indexOf(b), i = list.indexOf(p)
            if (bi < 0 || i < 0) return
            var f = h.bloomFull
            var a0 = vertical ? f.y : f.x, a1 = a0 + (vertical ? f.height : f.width)
            var limit, k, q, qs, qe, sh
            if (i < bi) {
                limit = a0 - space
                for (k = bi - 1; k >= i; k--) {
                    q = list[k]
                    qs = pillBase(q)
                    qe = qs + (vertical ? q.height : q.width)
                    sh = Math.min(0, limit - qe)
                    if (k === i) total += sh
                    limit = qs + sh - space
                }
            } else {
                limit = a1 + space
                for (k = bi + 1; k <= i; k++) {
                    q = list[k]
                    qs = pillBase(q)
                    qe = qs + (vertical ? q.height : q.width)
                    sh = Math.max(0, limit - qs)
                    if (k === i) total += sh
                    limit = qe + sh + space
                }
            }
        })
        return total
    }
    function pillTaken(p, host) {
        return host.active && host.pillMode && host.place.pill === p
    }
    function toastPill(host) {
        var it = registry["notifications"]
        if (it && it.pill && (!Theme.toastSeparate || host === toastHost)) return it.pill
        var pos = toastPositionOf(host)
        var v = pos.indexOf("bottom") === 0 ? "bottom" : "top"
        var h = pos.indexOf("left") >= 0 ? "left" : pos.indexOf("right") >= 0 ? "right" : "center"
        if (!vertical) {
            if (v !== barEdge) return null
            return h === "left" ? pillAt("start", "first") : h === "right" ? pillAt("end", "last") : pillAt("center", "middle")
        }
        if (h !== barEdge) return null
        return v === "top" ? pillAt("start", "first") : pillAt("end", "last")
    }
    readonly property string flushSide: panel.shownBox && panel.place.mode === "fused" ? panel.flush : ""
    readonly property bool squareStart: flushSide === "start"
    readonly property bool squareEnd: flushSide === "end"
    readonly property bool powerOpen: panel.owner === "power" && panel.place.mode === "fused"
    readonly property int notificationCount: notifications.history.count

    property var registry: ({})
    function registerItem(kind, item) {
        var r = Object.assign({}, registry)
        r[kind] = item
        registry = r
    }
    function unregisterItem(kind, item) {
        if (registry[kind] !== item) return
        var r = Object.assign({}, registry)
        delete r[kind]
        registry = r
    }

    readonly property var kindOf: ({
        "control": "clock", "clockpanel": "clock", "audio": "audio", "wifi": "network", "bluetooth": "bluetooth",
        "display": "display", "sysmon": "sysmon", "inbox": "notifications", "power": "power"
    })

    function anchorHovered(owner) {
        var it = registry[kindOf[owner]]
        return !!(it && it.hovered)
    }

    property var pending: null

    function alongOf(item) {
        if (!item || typeof item.mapToItem !== "function") return barStart + barLength / 2
        var p = item.mapToItem(stage.contentItem, item.width / 2, item.height / 2)
        return vertical ? p.y : p.x
    }

    function intersects(a, b) {
        return a.width > 0 && a.height > 0 && b.width > 0 && b.height > 0
            && a.x < b.x + b.width - 2 && b.x < a.x + a.width - 2
            && a.y < b.y + b.height - 2 && b.y < a.y + a.height - 2
    }
    function occupied(host, r) {
        return hosts.some(function (o) {
            return o !== host && o.active && stage.intersects(r, o.rectFor(o.place, o.lastW, o.lastH))
        })
    }
    function clearUnder(host) {
        var r = host.rectFor(host.place, host.lastW, host.lastH)
        toastHosts.forEach(function (o) {
            if (!o.active || !stage.intersects(r, o.rectFor(o.place, o.lastW, o.lastH))) return
            if (o.owner !== "notif" || !stage.relocate(o)) o.close(o.owner)
        })
    }
    function relocate(host) {
        var next = toastPlace(host.owner, host, host.lastW, host.lastH)
        if (!next || !next.forced) return false
        host.move(next)
        return true
    }

    property bool ignorePanel: false
    function placeUnder(id, host) {
        ignorePanel = true
        var p = placementFor(id, true, host)
        ignorePanel = false
        return p
    }

    function otherSpots(pos) {
        var v = pos.indexOf("bottom") === 0 ? "bottom" : "top", w = v === "top" ? "bottom" : "top"
        var order = pos.indexOf("left") >= 0 ? ["", "-right"] : pos.indexOf("right") >= 0 ? ["", "-left"] : ["-right", "-left"]
        return order.map(function (h) { return v + h })
            .concat([pos.replace(v, w)], order.map(function (h) { return w + h }))
    }

    function notifPlace(id, host, w, h) {
        var pos = toastPositionOf(host), tp = pillsBar && revealed ? toastPill(host) : null
        if (tp && !vertical)
            pos = barEdge + (tp.zone === "start" ? "-left" : tp.zone === "end" ? "-right" : "")
        var blocked = !!tp && pillTakenBy(tp, hosts, host)
        var first = blocked ? null : placementFor(id, true, host)
        if (first && !occupied(host, host.rectFor(first, w, h))) return first
        var spots = otherSpots(pos)
        for (var i = 0; i < spots.length; i++) {
            var p = placementFor(id, true, host, true, spots[i])
            if (!occupied(host, host.rectFor(p, w, h))) return p
        }
        return null
    }

    function stacked(p, host, w, h) {
        if (p.mode !== "corner") return p
        for (var i = 0; i < 4; i++) {
            var r = host.rectFor(p, w, h), hit = null
            toastHosts.forEach(function (o) {
                if (o === host || !o.active) return
                var q = o.rectFor(o.place, o.lastW, o.lastH)
                if (stage.intersects(r, q)) hit = q
            })
            if (!hit) return p
            p[p.v] = p.v === "top" ? hit.y + hit.height + Theme.s(10) : height - hit.y + Theme.s(10)
        }
        return p
    }

    function toastPlace(id, host, w, h) {
        if (id === "notif") return notifPlace(id, host, w, h)
        var p = placeUnder(id, host)
        if (panel.active) {
            var clash = (p.mode === "pill" && pillTaken(p.pill, panel))
                || intersects(host.rectFor(p, w, h), panel.rectFor(panel.place, panel.lastW, panel.lastH))
            if (clash && !host.urgent) return null
            if (clash) panel.close(panel.owner)
        }
        return stacked(p, host, w, h)
    }

    Connections {
        target: PanelGuard
        function onDisturbed(monitor) {
            if (panel.owner === "") return
            if (monitor !== "" && stage.screen && monitor === stage.screen.name) return
            PanelGuard.release()
            panel.close(panel.owner)
        }
    }

    function edgeFused(along) {
        var rim = fullscreen ? 0 : frameSize
        var edgePos = barEdge === "bottom" ? height - rim : barEdge === "right" ? width - rim : rim
        var rimmed = rim > 0
        return { mode: "fused", origin: edgePos, along: along, solo: true,
                 lo: (rimmed ? rim + frameRadius : 0) + popupFillet,
                 hi: alongSize - (rimmed ? rim + frameRadius : 0) - popupFillet,
                 start: rimmed ? rim - 2 : 0, end: rimmed ? alongSize - rim + 2 : alongSize,
                 ears: rimmed, earSize: rimmed ? frameRadius : 0, straight: !rimmed }
    }

    function placementFor(id, toast, host, cornerOnly, forced) {
        if (toast && pillsBar && revealed && !cornerOnly) {
            var tp = toastPill(host)
            if (tp && !pillTakenBy(tp, ignorePanel ? toastHosts : hosts, host)) return { mode: "pill", pill: tp }
        }
        if (toast && host !== toastHost && pillsAttached && !revealed && !cornerOnly) {
            var tpos = toastPositionOf(host)
            var tv = tpos.indexOf("bottom") === 0 ? "bottom" : "top"
            var th = tpos.indexOf("left") >= 0 ? "left" : tpos.indexOf("right") >= 0 ? "right" : "center"
            var side = vertical ? th : tv
            var spot = vertical ? (tv === "top" ? "start" : "end") : (th === "left" ? "start" : th === "right" ? "end" : "center")
            if (side === barEdge && !(vertical && th === "center")) {
                var talong = spot === "start" ? 0 : spot === "end" ? alongSize : alongSize / 2
                var taken = toastHosts.some(function (o) {
                    return o !== host && o.active && o.place.mode === "fused" && o.place.spot === spot
                })
                if (!taken) {
                    var tf = edgeFused(talong)
                    tf.spot = spot
                    return tf
                }
            }
        }
        if (toast) {
            var pos = forced || toastPositionOf(host)
            var m = windowGaps + Theme.s(14)
            var rimNow = fullscreen ? 0 : frameSize
            var ins = { top: m + rimNow, bottom: m + rimNow, left: m + rimNow, right: m + rimNow }
            ins[barEdge] = m + (revealed ? extent : rimNow)
            var v = pos.indexOf("bottom") === 0 ? "bottom" : "top"
            var hz = pos.indexOf("left") >= 0 ? "left" : pos.indexOf("right") >= 0 ? "right" : "center"
            return { mode: "corner", v: v, h: hz, forced: forced || "",
                     top: ins.top, bottom: ins.bottom, left: ins.left, right: ins.right }
        }
        var hidden = !revealed
        if (pillsBar && !hidden && (id === "launcher" || (id === "power" && !registry["power"]))) {
            var cp = !vertical ? pillAt("center", "middle") : null
            if (cp && !pillTakenBy(cp, toastHosts, null)) {
                pending = null
                return { mode: "pill", pill: cp }
            }
            if (id === "launcher") return { mode: "center", solo: false }
        }
        if (id === "launcher" && !pillsBar && (!Theme.barFused || vertical)) return { mode: "center", solo: hidden }
        var item = pending && pending.id === id ? pending.item : registry[kindOf[id]]
        pending = null
        var along = item && id !== "launcher" ? alongOf(item) : barStart + barLength / 2
        if (vertical && id === "inbox") along = along < barStart + barLength / 2 ? -alongSize : 2 * alongSize
        if (hidden) {
            if (!pillsAttached && (!Theme.barFused || pillsBar)) {
                var rim0 = fullscreen ? 0 : frameSize
                var edge0 = barEdge === "bottom" ? height - rim0 : barEdge === "right" ? width - rim0 : rim0
                return { mode: "anchored", along: along, origin: edge0, solo: true,
                         gap: pillsBar ? Math.max(Theme.edgeGap, Theme.s(4)) : Theme.s(8) }
            }
            return edgeFused(along)
        }
        if (pillsBar && item && item.pill && !pillTakenBy(item.pill, toastHosts, null))
            return { mode: "pill", pill: item.pill }
        if (!Theme.barFused)
            return { mode: "anchored", along: along, origin: barInner, gap: Theme.s(8) }
        var framed = integratedBar && frameOn
        return { mode: "fused", origin: barInner, along: along,
                 lo: alongRange.lo, hi: alongRange.hi,
                 start: framed ? barStart + frameSize - 2 : barStart,
                 end: framed ? barStart + barLength - frameSize + 2 : barStart + barLength,
                 ears: ear > 0 || framed, earSize: framed ? frameRadius : ear,
                 straight: integratedBar && !Theme.barCurves }
    }

    function activate(kind, item) {
        var owners = { "clock": Theme.controlCenter ? "control" : "clockpanel", "audio": "audio", "network": "wifi",
                       "bluetooth": "bluetooth", "display": "display", "sysmon": "sysmon",
                       "notifications": "inbox", "power": "power" }
        if (owners[kind]) pending = { id: owners[kind], item: item }
        if (kind === "clock" && !Theme.controlCenter) clockPanel.toggle()
        else if (kind === "clock") controlCenter.toggle()
        else if (kind === "audio") audioPanel.toggle()
        else if (kind === "network" && Controls.hasWifi) wifiPanel.toggle()
        else if (kind === "bluetooth") bluetoothPanel.toggle()
        else if (kind === "display") displayPanel.toggle()
        else if (kind === "sysmon") sysmonPanel.toggle()
        else if (kind === "notifications") inboxPanel.toggle()
        else if (kind === "search") launcher.openMode(0)
        else if (kind === "themes") launcher.openMode(1)
        else if (kind === "power") power.open()
        else if (kind === "logo") Controls.settingsRequested("system")
        if (pending && panel.owner === pending.id) pending = null
    }

    function goToWorkspace(id) {
        if (Hyprland.usingLua) Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })")
        else Hyprland.dispatch("workspace " + id)
    }

    mask: PanelGuard.noPointer ? noInput : inputArea
    Region { id: noInput }
    Region {
        id: inputArea
        item: barHit
        Region { item: panel.active || panel.shownBox ? panel.frameItem : null }
        Region { item: toastHost.active ? toastHost.frameItem : null }
        Region { item: mediaHost.active ? mediaHost.frameItem : null }
        Region { item: osdHost.active ? osdHost.frameItem : null }
        Region { item: (!stage.revealed && !stage.overlayOpen) || stage.peek ? edgeStrip : null }
    }

    Item {
        id: escCatcher
        focus: true
        Keys.onEscapePressed: if (panel.owner !== "") panel.close(panel.owner)
    }
    Connections {
        target: panel
        function onOwnerChanged() { if (panel.owner !== "") escCatcher.forceActiveFocus() }
    }

    Item {
        id: pillBlooms
        parent: stage.mergedPills ? shapes : stage.contentItem
        z: -1
        width: stage.width
        height: stage.height
        visible: stage.pillsBar

        PillBloom { host: panel; stage: stage; r: panel.ghostRect; radius: panel.ghostR; shown: panel.ghostOn }
        PillBloom { host: toastHost; stage: stage; r: toastHost.ghostRect; radius: toastHost.ghostR; shown: toastHost.ghostOn }
        PillBloom { host: mediaHost; stage: stage; r: mediaHost.ghostRect; radius: mediaHost.ghostR; shown: mediaHost.ghostOn }
        PillBloom { host: osdHost; stage: stage; r: osdHost.ghostRect; radius: osdHost.ghostR; shown: osdHost.ghostOn }
        PillBloom { host: panel; stage: stage }
        PillBloom { host: toastHost; stage: stage }
        PillBloom { host: mediaHost; stage: stage }
        PillBloom { host: osdHost; stage: stage }
        EdgeBloom { host: panel; stage: stage }
        EdgeBloom { host: toastHost; stage: stage }
        EdgeBloom { host: mediaHost; stage: stage }
        EdgeBloom { host: osdHost; stage: stage }
    }

    Item {
        id: body
        visible: !stage.bareBar || stage.frameOn
        x: stage.paintBox.x
        y: stage.paintBox.y
        width: stage.paintBox.width
        height: stage.paintBox.height

        layer.enabled: Theme.glowEnabled && !Theme.darkShadow && visible
        layer.effect: SoftGlow { drop: false }

        LowShadow {
            anchors.fill: parent
            source: surface
            drop: !stage.floatingBar
        }

        Item {
            id: surface
            anchors.fill: parent
            layer.enabled: Theme.glass && visible
            layer.effect: LiquidGlass {
                outside: Qt.vector4d(body.x <= 0 ? 1 : 0, body.y <= 0 ? 1 : 0,
                                     body.x + body.width >= stage.width ? 1 : 0,
                                     body.y + body.height >= stage.height ? 1 : 0)
            }

            Item {
                id: shapes
                x: -body.x
                y: -body.y
                width: stage.width
                height: stage.height

                Item {
                    id: frameShape
                    anchors.fill: parent
                    visible: stage.frameOn && !stage.fullscreen
                    readonly property var ins: {
                        var o = { top: stage.frameSize, bottom: stage.frameSize, left: stage.frameSize, right: stage.frameSize }
                        o[stage.barEdge] = stage.pillsAttached ? stage.frameSize : Math.max(stage.frameSize, stage.thick - stage.slide)
                        return o
                    }
                    readonly property real hole: Math.max(0, Math.min(stage.frameRadius, width / 4, height / 4))
                    readonly property real band: Math.max(width, height)

                    Rectangle {
                        x: frameShape.ins.left - frameShape.band
                        y: frameShape.ins.top - frameShape.band
                        width: frameShape.width - frameShape.ins.left - frameShape.ins.right + 2 * frameShape.band
                        height: frameShape.height - frameShape.ins.top - frameShape.ins.bottom + 2 * frameShape.band
                        radius: frameShape.hole + frameShape.band
                        readonly property real flat: frameShape.band
                            + frameShape.hole * Math.max(0, Math.min(1, stage.slide / (stage.extent + Theme.s(8))))
                        readonly property bool squareTop: stage.pillsAttached && stage.barEdge === "top"
                        readonly property bool squareBottom: stage.pillsAttached && stage.barEdge === "bottom"
                        readonly property bool squareLeft: stage.pillsAttached && stage.barEdge === "left"
                        readonly property bool squareRight: stage.pillsAttached && stage.barEdge === "right"
                        topLeftRadius: squareTop || squareLeft ? flat : radius
                        topRightRadius: squareTop || squareRight ? flat : radius
                        bottomLeftRadius: squareBottom || squareLeft ? flat : radius
                        bottomRightRadius: squareBottom || squareRight ? flat : radius
                        color: "transparent"
                        border.width: frameShape.band
                        border.color: Theme.panel
                    }
                }

                Rectangle {
                    id: barShape
                    visible: stage.floatingBar
                    x: stage.barRect.x
                    y: stage.barRect.y
                    width: stage.barRect.width
                    height: stage.barRect.height
                    radius: Math.min(Theme.radius, height / 2, width / 2)
                    readonly property bool innerStartSquare: stage.squareStart
                    readonly property bool innerEndSquare: stage.squareEnd
                    topLeftRadius: (stage.barEdge === "bottom" || stage.barEdge === "right") && innerStartSquare ? 0 : radius
                    topRightRadius: (stage.barEdge === "bottom" && innerEndSquare) || (stage.barEdge === "left" && innerStartSquare) ? 0 : radius
                    bottomLeftRadius: (stage.barEdge === "top" && innerStartSquare) || (stage.barEdge === "right" && innerEndSquare) ? 0 : radius
                    bottomRightRadius: (stage.barEdge === "top" && innerEndSquare) || (stage.barEdge === "left" && innerEndSquare) ? 0 : radius
                    color: Theme.panel
                    border.width: Theme.glass || Theme.shadowEnabled ? 0 : 1
                    border.color: Theme.border
                }

                FusedShape {
                    visible: stage.attachedBar
                    radiusStart: stage.squareStart ? 0 : Theme.radius
                    radiusEnd: stage.squareEnd ? 0 : Theme.radius
                    edge: stage.barEdge
                    fillet: stage.attachFillet
                    radius: Theme.radius
                    outline: !Theme.shadowEnabled && !Theme.glass
                    x: stage.vertical ? stage.barRect.x - (stage.barEdge === "left" ? 1 : 0) : stage.barRect.x - stage.attachFillet
                    y: stage.vertical ? stage.barRect.y - stage.attachFillet : stage.barRect.y - (stage.barEdge === "top" ? 1 : 0)
                    width: stage.vertical ? stage.barRect.width + 1 : stage.barRect.width + 2 * stage.attachFillet
                    height: stage.vertical ? stage.barRect.height + 2 * stage.attachFillet : stage.barRect.height + 1
                }

                IntegratedShape {
                    visible: stage.integratedBar && (!stage.frameOn || stage.fullscreen)
                    edge: stage.barEdge
                    depth: stage.thick
                    ear: stage.ear
                    earStart: stage.squareStart ? 0 : stage.ear
                    earEnd: stage.squareEnd ? 0 : stage.ear
                    outline: !Theme.shadowEnabled && !Theme.glass
                    readonly property real reach: stage.thick + stage.ear
                    x: stage.barEdge === "right" ? stage.barRect.x + stage.thick - reach : (stage.vertical ? stage.barRect.x : 0)
                    y: stage.barEdge === "bottom" ? stage.barRect.y + stage.thick - reach : (stage.vertical ? 0 : stage.barRect.y)
                    width: stage.vertical ? reach : stage.width
                    height: stage.vertical ? stage.height : reach
                }

                FusedShape {
                    visible: panel.attach !== "none" && panel.shownBox
                    flare: true
                    edge: panel.attach
                    fillet: panel.fillet
                    filletStart: panel.filletStart
                    filletEnd: panel.filletEnd
                    ear: panel.ear
                    earStart: panel.earStart
                    earEnd: panel.earEnd
                    radius: panel.cornerRadius
                    radiusStart: panel.flush === "start" && panel.place.straight ? 0 : panel.cornerRadius
                    radiusEnd: panel.flush === "end" && panel.place.straight ? 0 : panel.cornerRadius
                    outline: !Theme.shadowEnabled && !Theme.glass
                    x: panel.shapeX
                    y: panel.shapeY
                    width: panel.shapeW
                    height: panel.shapeH
                }
            }
        }
    }

    Item {
        id: barHit
        x: stage.barRect.x
        y: stage.barRect.y
        width: stage.barRect.width
        height: stage.barRect.height

        HoverHandler {
            id: barHover
            onHoveredChanged: {
                if (hovered) peekEnd.stop()
                else if (stage.peek) peekEnd.restart()
            }
        }

        Item {
            id: inner
            anchors.fill: parent
            readonly property int pad: stage.pillsBar ? 0 : stage.sectionPad + Math.round(stage.cornerInset * 0.35)

            BarSection {
                id: startSection
                stage: stage
                kinds: stage.pillsBar ? [] : stage.sections.start
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: stage.vertical ? 0 : inner.pad
                y: stage.vertical ? inner.pad : 0
            }
            BarSection {
                id: centerSection
                stage: stage
                kinds: stage.pillsBar ? [] : stage.sections.center
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: stage.vertical ? 0 : (inner.width - width) / 2
                y: stage.vertical ? (inner.height - height) / 2 : 0
            }
            BarSection {
                id: endSection
                stage: stage
                kinds: stage.pillsBar ? [] : stage.sections.end
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: stage.vertical ? 0 : inner.width - width - inner.pad
                y: stage.vertical ? inner.height - height - inner.pad : 0
            }

            BarPills {
                stage: stage
                zone: "start"
                pills: stage.pillsBar ? stage.pillGroups.start : []
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: 0
                y: 0
            }
            BarPills {
                stage: stage
                zone: "center"
                pills: stage.pillsBar ? stage.pillGroups.center : []
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: stage.vertical ? 0 : (inner.width - width) / 2
                y: stage.vertical ? (inner.height - height) / 2 : 0
            }
            BarPills {
                stage: stage
                zone: "end"
                pills: stage.pillsBar ? stage.pillGroups.end : []
                Behavior on x { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: stage.settled; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                x: stage.vertical ? 0 : inner.width - width
                y: stage.vertical ? inner.height - height : 0
            }
        }
    }

    Item {
        id: edgeStrip
        z: -1
        x: stage.barEdge === "right" ? stage.width - width : 0
        y: stage.barEdge === "bottom" ? stage.height - height : 0
        readonly property int depth: stage.peek ? stage.extent : Math.max(3, Theme.s(3))
        width: stage.vertical ? depth : stage.width
        height: stage.vertical ? stage.height : depth
        HoverHandler {
            id: edgeHover
            onHoveredChanged: {
                if (hovered) {
                    if (stage.overlayOpen && !stage.peek) return
                    peekEnd.stop()
                    stage.peek = true
                } else if (stage.peek) {
                    peekEnd.restart()
                }
            }
        }
    }

    BarPopup {
        id: panel
        anchors.fill: parent
        stage: stage

        Launcher { id: launcher; island: panel }
        PowerMenu { id: power; island: panel; lock: stage.lock }
        SystemMonitorPanel {
            id: sysmonPanel
            island: panel
            warm: !!stage.registry["sysmon"] && stage.registry["sysmon"].hovered
        }
        ClockPanel { id: clockPanel; island: panel; full: stage.pillsBar }
        AudioPanel { id: audioPanel; island: panel }
        NotificationsPanel { id: inboxPanel; island: panel; notifications: notifications }
        PagePanel {
            id: wifiPanel
            island: panel
            ownerId: "wifi"
            page: Component { WifiPage {} }
        }
        PagePanel {
            id: bluetoothPanel
            island: panel
            ownerId: "bluetooth"
            page: Component { BluetoothPage {} }
        }
        PagePanel {
            id: displayPanel
            island: panel
            ownerId: "display"
            page: Component { DisplayPage { showLevels: true } }
        }
        ControlCenter {
            id: controlCenter
            island: panel
            launcher: launcher
            notifications: notifications
            power: power
        }
    }

    BarPopup {
        id: toastHost
        anchors.fill: parent
        stage: stage
        toast: true

        Notifications { id: notifications; island: toastHost }
    }

    BarPopup {
        id: mediaHost
        anchors.fill: parent
        stage: stage
        toast: true
    }

    BarPopup {
        id: osdHost
        anchors.fill: parent
        stage: stage
        toast: true
    }

    MediaPlayer {
        island: Theme.toastSeparate ? mediaHost : toastHost
        parent: island.holder
    }

    Osd {
        island: Theme.toastSeparate ? osdHost : toastHost
        parent: island.holder
    }

    HyprlandFocusGrab {
        windows: [stage]
        active: panel.grabReady && panel.grabOwner !== "" && panel.owner === panel.grabOwner
        onCleared: panel.close(panel.grabOwner)
    }
}
