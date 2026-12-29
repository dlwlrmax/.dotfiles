import QtQuick
import Quickshell.Io
import qs.common

// Non-visual KDE Connect action controller. Shared by the panel and the bar
// widget (owned by DataProviders so panel close never kills actions). Each
// action runs in its own process with a timeout; duplicates are ignored while
// in flight instead of queueing behind a slow command.
Item {
    id: act

    property Theme theme: ThemeStore
    property var dataSource: null     // shared kdeData (for refresh / optimistic removal)
    property string status: ""
    property bool statusOk: true
    readonly property bool busy: _jobs.length > 0
    readonly property int maxJobs: 6

    property var _jobs: []
    property string _pickDevice: ""

    function say(text, ok) {
        if (!text) return
        status = text
        statusOk = ok
        statusTimer.restart()
    }

    function isPending(key) {
        for (var i = 0; i < _jobs.length; i++)
            if (_jobs[i].key === key) return true
        return false
    }

    // key: dedup key; cmd: argv; progressText shown immediately; ok/fail texts
    // shown when the process exits (empty okText keeps the progress line).
    function _run(key, cmd, progressText, okText, failText, after, timeout) {
        if (isPending(key)) return false
        if (_jobs.length >= maxJobs) {
            say("Too many actions running", false)
            return false
        }
        if (progressText) say(progressText, true)
        var job = jobComp.createObject(act, {
            key: key,
            command: cmd,
            timeout: timeout || 10000
        })
        if (!job) {
            say("Could not start action", false)
            return false
        }
        _jobs = _jobs.concat([job])
        job.finished.connect(function (code, timedOut) {
            act._done(job, code, timedOut, okText, failText, after)
        })
        job.start()
        return true
    }

    function _done(job, code, timedOut, okText, failText, after) {
        var rest = []
        for (var i = 0; i < _jobs.length; i++)
            if (_jobs[i] !== job) rest.push(_jobs[i])
        _jobs = rest
        if (timedOut) say("Action timed out", false)
        else if (code === 0) { if (okText) say(okText, true) }
        else say(failText || "Action failed", false)
        if (after) after(code, timedOut)
        Qt.callLater(function () { if (job) job.destroy() })
    }

    function _cli(id, flag, progress, ok, fail) {
        _run(flag + ":" + id, ["kdeconnect-cli", "-d", id, flag], progress, ok, fail)
    }

    function ring(id) { _cli(id, "--ring", "Ringing phone…", "", "Ring failed") }
    function ping(id) { _cli(id, "--ping", "Pinging…", "Ping sent ✓", "Ping failed") }
    function sendClipboard(id) { _cli(id, "--send-clipboard", "Sending clipboard…", "Clipboard sent ✓", "Clipboard send failed") }
    function pair(id) { _cli(id, "--pair", "Pairing requested — accept on the phone", "", "Pairing failed") }
    function unpair(id) { _cli(id, "--unpair", "Unpairing…", "Unpaired", "Unpair failed") }

    function refreshDevices() {
        _run("refresh", ["kdeconnect-cli", "--refresh"], "Searching for devices…", "", "Refresh failed", function () {
            if (dataSource && dataSource.refresh) dataSource.refresh()
        })
    }

    // File chooser, then share the pick. The chooser is user-paced, so it has
    // its own longer guard instead of the normal action timeout.
    function shareFile(id) {
        if (pickProc.running) {
            say("File chooser already open", true)
            return
        }
        if (isPending("share:" + id)) return
        _pickDevice = id
        say("Choose a file…", true)
        pickProc.running = true
    }

    // D-Bus activation starts kdeconnectd if its service file is installed.
    function startDaemon() {
        _run("daemon", ["dbus-send", "--session", "--dest=org.kde.kdeconnect", "--type=method_call",
             "/modules/kdeconnect", "org.freedesktop.DBus.Peer.Ping"],
            "Starting KDE Connect…", "", "Could not start the daemon", function (code) {
                if (code === 0) daemonRefresh.restart()
            })
    }

    function reply(devId, nid, msg) {
        _run("reply:" + devId + ":" + nid,
            ["dbus-send", "--print-reply", "--dest=org.kde.kdeconnect",
             "/modules/kdeconnect/devices/" + devId + "/notifications/" + nid,
             "org.kde.kdeconnect.device.notifications.notification.sendReply",
             "string:" + msg],
            "Sending reply…", "Reply sent ✓", "Reply failed")
    }

    function dismiss(devId, nid) {
        if (dataSource && dataSource.dismissOptimistic) dataSource.dismissOptimistic(devId, nid)
        _run("dismiss:" + devId + ":" + nid,
            [theme.scriptDir + "/kdeconnect.sh", "dismiss", devId, nid],
            "", "", "Dismiss failed", function () {
                if (dataSource && dataSource.refresh) dataSource.refresh()
            })
    }

    function dismissAll(devId) {
        if (dataSource && dataSource.clearOptimistic) dataSource.clearOptimistic(devId)
        _run("clear:" + devId,
            [theme.scriptDir + "/kdeconnect.sh", "dismiss-all", devId],
            "", "", "Clear failed", function () {
                if (dataSource && dataSource.refresh) dataSource.refresh()
            })
    }

    // One process per action; the timer terminates a hung command.
    Component {
        id: jobComp

        Item {
            id: job
            property string key: ""
            property var command: []
            property int timeout: 10000
            property bool done: false
            signal finished(int code, bool timedOut)

            function start() {
                proc.running = true
                timeoutTimer.start()
            }

            Process {
                id: proc
                command: job.command
                stdout: StdioCollector {}
                onExited: code => {
                    if (job.done) return
                    job.done = true
                    timeoutTimer.stop()
                    job.finished(code, false)
                }
            }

            Timer {
                id: timeoutTimer
                interval: job.timeout
                onTriggered: {
                    if (job.done) return
                    job.done = true
                    if (proc.running) proc.running = false
                    job.finished(-1, true)
                }
            }
        }
    }

    Process {
        id: pickProc
        running: false
        command: ["zenity", "--file-selection", "--title=Send to phone"]
        stdout: StdioCollector { id: pickOut }

        onExited: code => {
            var dev = act._pickDevice
            act._pickDevice = ""
            var path = pickOut.text.trim()
            if (code !== 0 || !path || !dev) return
            var name = path.split("/").pop()
            act._run("share:" + dev, ["kdeconnect-cli", "-d", dev, "--share", path],
                     "Sending " + name + "…", "Sent " + name + " ✓", "Could not send " + name, null, 30000)
        }
    }

    Timer {
        id: pickTimeout
        interval: 300000
        running: pickProc.running
        onTriggered: if (pickProc.running) pickProc.running = false
    }

    Timer {
        id: statusTimer
        interval: 3500
        onTriggered: act.status = ""
    }

    Timer {
        id: daemonRefresh
        interval: 1500
        onTriggered: if (act.dataSource && act.dataSource.refresh) act.dataSource.refresh()
    }
}
