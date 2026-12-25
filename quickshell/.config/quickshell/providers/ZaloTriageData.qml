// ZaloTriageData
// Lightweight count of Zalo Triage tickets for the bar widget. Polls the
// local review server summary endpoint; keeps the last good counts when a
// refresh fails so the bar stays stable.
import Quickshell
import Quickshell.Io
import QtQuick
import qs.common

Item {
    id: root

    property bool ok: false
    property bool loading: false
    property bool hasData: false
    property string error: ""

    property int total: 0
    property int bug: 0
    property int notBug: 0
    property int unclear: 0
    property int pending: 0
    property int fixed: 0
    property int wontFix: 0
    property int todo: 0
    property double updatedAt: 0

    property string _errText: ""
    readonly property bool active: Prefs.show("zalo")

    onActiveChanged: {
        if (active) refresh()
    }

    function _apply(d) {
        total = Number(d.total) || 0
        bug = Number(d.bug) || 0
        notBug = Number(d.notBug) || 0
        unclear = Number(d.unclear) || 0
        pending = Number(d.pending) || 0
        fixed = Number(d.fixed) || 0
        wontFix = Number(d.wontFix) || 0
        todo = Number(d.todo) || (bug + unclear + pending)
        updatedAt = Date.now()
        hasData = true
        ok = true
        error = ""
    }

    function _fail(message) {
        ok = false
        error = String(message || "Không kết nối được Zalo Triage")
    }

    function refresh() {
        if (!active || fetchProc.running) return
        loading = true
        _errText = ""
        fetchProc.running = true
    }

    Process {
        id: fetchProc
        command: ["curl", "-fsS", "--max-time", "3", "http://127.0.0.1:8790/api/summary"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text.trim())
                    if (!d || d.ok !== true) throw new Error(d && d.error ? d.error : "summary error")
                    root._apply(d)
                } catch (e) {
                    root._fail(e && e.message ? e.message : "Dữ liệu Zalo Triage không hợp lệ")
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: root._errText = this.text.trim()
        }
        onExited: exitCode => {
            root.loading = false
            if (exitCode !== 0) root._fail(root._errText || ("curl lỗi " + exitCode))
        }
    }

    Timer {
        interval: 10000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
