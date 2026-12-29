// KdeData
// KDE Connect devices, notifications and phone icons.
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Notifications
import QtQuick
import qs.common

Item {
    id: kdeData
    property Theme theme: ThemeStore
    property var devices: []
    property var device: devices.length > 0 ? devices[0] : null
    property bool anyConnected: false
    // False when kdeconnectd isn't on the session bus (panel offers to start it).
    property bool daemonUp: true
    // Recently-dismissed nids (deviceId:nid -> epoch ms). Stale polls landing
    // inside the window get filtered so cleared items stay cleared.
    property var suppressed: ({})
    property bool refreshPending: false

    function supKey(devId, nid) {
        return String(devId === undefined || devId === null ? "" : devId) + ":" + String(nid)
    }

    function pruneSuppressed(now) {
        var out = {}
        for (var k in suppressed) {
            if (now - suppressed[k] < 60000) out[k] = suppressed[k]
        }
        suppressed = out
    }

    property string _devicesSig: ""

    function applyDevices(devs) {
        var now = Date.now()
        pruneSuppressed(now)
        var prev = {}
        for (var p = 0; p < kdeData.devices.length; p++) {
            var pd = kdeData.devices[p]
            if (pd && pd.id !== undefined && pd.id !== null) prev[String(pd.id)] = pd
        }
        var filtered = []
        for (var d = 0; d < devs.length; d++) {
            var dev = devs[d]
            var notifs = dev.notifications || []
            var kept = []
            for (var i = 0; i < notifs.length; i++) {
                var nid = notifs[i].id
                var key = supKey(dev.id, nid)
                if (suppressed[key] !== undefined && now - suppressed[key] < 60000) continue
                kept.push(notifs[i])
            }
            var candidate = dev
            if (kept.length !== notifs.length) {
                var copy = {}
                for (var k in dev) copy[k] = dev[k]
                copy.notifications = kept
                copy.notifCount = kept.length
                candidate = copy
            }
            var id = dev.id !== undefined && dev.id !== null ? String(dev.id) : ""
            var old = prev[id]
            // Reuse the old object when this device's payload is unchanged, so
            // keyed panel models don't churn on changes to another device.
            if (old && JSON.stringify(old) === JSON.stringify(candidate)) candidate = old
            filtered.push(candidate)
        }
        var sig = JSON.stringify(filtered)
        if (sig === _devicesSig) return
        _devicesSig = sig
        kdeData.devices = filtered
    }

    // App name -> icon file, accumulated across polls and persisted so it
    // outlives the phone's notification list (and restarts).
    function learnIcons(devs) {
        var map = ShellState.phoneAppIcons, changed = false
        for (var d = 0; d < devs.length; d++) {
            var ns = devs[d].notifications || []
            for (var i = 0; i < ns.length; i++) {
                var n = ns[i]
                if (!n.appName || !n.iconPath) continue
                var k = n.appName.toLowerCase()
                if (map[k] !== n.iconPath) {
                    if (!changed) { map = Object.assign({}, map); changed = true }
                    map[k] = n.iconPath
                }
            }
        }
        if (changed) {
            ShellState.phoneAppIcons = map
            Db.cachePut("kdeicons", JSON.stringify(map))
        }
    }

    function loadIcons() {
        var row = Db.cacheGet("kdeicons")
        if (!row) return
        try { ShellState.phoneAppIcons = JSON.parse(row.json) } catch (e) {}
    }

    function applyJson(text) {
        try {
            var data = JSON.parse(text.trim())
            learnIcons(data.devices || [])
            applyDevices(data.devices || [])
            anyConnected = data.anyConnected || false
            daemonUp = data.daemon !== false
            return true
        } catch (e) {
            console.log("KDEConnectData parse error:", e)
            return false
        }
    }

    // Cache-first poll: reuse the SQLite snapshot while fresh (8s),
    // otherwise hit the fetcher script.
    function poll() {
        var row = Db.cacheGet("kde")
        if (Db.cacheFresh(row)) {
            applyJson(row.json)
            return
        }
        if (!fetchProc.running) fetchProc.running = true
    }

    Process {
        id: fetchProc
        property bool exited: false
        property bool streamDone: false
        command: [theme.scriptDir + "/kdeconnect.sh"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (kdeData.applyJson(this.text)) Db.cachePut("kde", this.text)
                fetchProc.streamDone = true
                kdeData._finishFetch()
            }
        }
        onExited: {
            fetchProc.exited = true
            kdeData._finishFetch()
        }
        onRunningChanged: if (running) {
            fetchProc.exited = false
            fetchProc.streamDone = false
        }
    }

    // Start a queued refresh only once both the process exit and its stdout
    // stream have arrived, whichever fires last.
    function _finishFetch() {
        if (!fetchProc.exited || !fetchProc.streamDone || !refreshPending) return
        refreshPending = false
        fetchProc.exited = false
        fetchProc.streamDone = false
        fetchProc.running = true
    }

    // Safety-net poll only: kdeconnectd signals (below) drive updates.
    Timer {
        id: kdePollTimer
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: kdeData.poll()
    }

    // Event-driven refresh: any kdeconnectd signal (notification posted/
    // removed, battery, reachability) schedules one debounced fetch, so a
    // burst of signals costs a single python3 run.
    Process {
        id: kdeSignalProc
        command: ["dbus-monitor", "--session",
            "type='signal',path_namespace='/modules/kdeconnect'"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                if (data.startsWith("signal") && data.includes("path=/modules/kdeconnect"))
                    kdeSignalDebounce.restart()
            }
        }
        onRunningChanged: if (!running) kdeSignalRestart.restart()
    }

    Timer {
        id: kdeSignalDebounce
        interval: 300
        onTriggered: kdeData.refresh()
    }

    Timer {
        id: kdeSignalRestart
        interval: 5000
        onTriggered: if (!kdeSignalProc.running) kdeSignalProc.running = true
    }

    function refresh() {
        if (!fetchProc.running) fetchProc.running = true
        else refreshPending = true
    }

    function stampSuppressed(devId, nid) {
        var m = {}
        for (var k in suppressed) m[k] = suppressed[k]
        m[supKey(devId, nid)] = Date.now()
        suppressed = m
    }

    // Remove one notification locally so dismiss feels instant.
    // Authoritative state arrives on next poll.
    function dismissOptimistic(devId, nid) {
        var devs = kdeData.devices
        var changed = false
        for (var d = 0; d < devs.length; d++) {
            var dev = devs[d]
            if (devId && dev.id !== devId) continue
            var notifs = dev.notifications || []
            var kept = []
            var devChanged = false
            for (var i = 0; i < notifs.length; i++) {
                if (notifs[i].id !== nid) kept.push(notifs[i])
                else { devChanged = true; stampSuppressed(dev.id, nid) }
            }
            if (devChanged) {
                var copy = {}
                for (var k in dev) copy[k] = dev[k]
                copy.notifications = kept
                copy.notifCount = kept.length
                devs = devs.slice(0, d).concat([copy]).concat(devs.slice(d + 1))
                changed = true
            }
        }
        if (changed) {
            kdeData.devices = devs
            _devicesSig = JSON.stringify(devs)
            Db.cacheInvalidate("kde")
            kdeData.refresh()
        }
    }

    // Remove all dismissable locally so Clear feels instant + persists
    // across the 10s poll gap. Ongoing (dismissable=false) stays.
    function clearOptimistic(devId) {
        var devs = kdeData.devices
        var changed = false
        for (var d = 0; d < devs.length; d++) {
            var dev = devs[d]
            if (devId && dev.id !== devId) continue
            var notifs = dev.notifications || []
            var kept = []
            var devChanged = false
            for (var i = 0; i < notifs.length; i++) {
                if (!notifs[i].dismissable) kept.push(notifs[i])
                else { devChanged = true; stampSuppressed(dev.id, notifs[i].id) }
            }
            if (devChanged) {
                var copy = {}
                for (var k in dev) copy[k] = dev[k]
                copy.notifications = kept
                copy.notifCount = kept.length
                devs = devs.slice(0, d).concat([copy]).concat(devs.slice(d + 1))
                changed = true
            }
        }
        if (changed) {
            kdeData.devices = devs
            _devicesSig = JSON.stringify(devs)
            Db.cacheInvalidate("kde")
            kdeData.refresh()
        }
    }

    Component.onCompleted: {
        loadIcons()
        poll()
    }
}
