pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// BackupRunner — owns the backup/rollback engine processes, outliving
// BackupPanel instances (PanelHost destroys a panel on close). A rollback
// overwrites live configs, so it must survive the panel being closed
// mid-run — same robustness fix as SyncRunner. The panel is visuals only
// and binds to this state.
//
// CLI contract (scripts/backup-configs.sh, owned by the scripts lane):
//   backup  [--dry-run] [--quiet]
//   rollback <stamp> [--dry-run] [--quiet]
//   list    → TSV "<stamp>\t<entries>\t<human-size>", newest first
Singleton {
    id: root

    // ── run state ──
    property bool running: false
    // Tail of the finished backup/rollback run; kept for the shell session,
    // so reopening the panel still shows the last log.
    property string lastLog: ""

    // ── snapshot list ──
    // rows: [{stamp, entries, size}], newest first.
    property var snapRows: []
    // True while `list` is in flight, so the panel can hold its empty-state
    // text back for the split second the first list takes.
    property bool listing: false

    readonly property string scriptPath: ThemeStore.scriptDir + "/backup-configs.sh"

    function runBackup(args) {
        if (running) return
        running = true
        lastLog = ""
        backupProc.command = ["bash", scriptPath].concat(args)
        backupProc.running = true
    }

    function runRollback(stamp) {
        runBackup(["rollback", stamp])
    }

    function finishRun(ok) {
        running = false
        var combined = ((procOut.text || "") + "\n" + (procErr.text || "")).trim()
        lastLog = combined.length > 0 ? tail(combined, 8) : ""
        Prefs.setBackupResult(ok, Qt.formatDateTime(new Date(), "HH:mm dd/MM"))
        // A new snapshot (or the pre-rollback-* one) exists now — re-list.
        refreshList()
    }

    function tail(text, n) {
        var lines = text.split("\n")
        if (lines.length > n) lines = lines.slice(lines.length - n)
        return lines.join("\n")
    }

    // TSV: stamp, entries, human size. Malformed rows are skipped, not fatal.
    function parseList(text) {
        var out = []
        var lines = (text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var s = lines[i].trim()
            if (s === "") continue
            var f = s.split("\t")
            if (f.length < 3 || !f[0]) continue
            out.push({ stamp: f[0], entries: f[1], size: f[2] })
        }
        return out
    }

    // Quiet, fast listing. Separate process on purpose: it runs while a
    // backup/rollback may still be going; a list cannot kill or delay a run.
    function refreshList() {
        if (listProc.running) return
        listing = true
        listProc.running = true
    }

    Process {
        id: backupProc
        stdout: StdioCollector { id: procOut }
        stderr: StdioCollector { id: procErr }
        onExited: exitCode => root.finishRun(exitCode === 0)
    }

    Process {
        id: listProc
        command: ["bash", root.scriptPath, "list"]
        stdout: StdioCollector {
            onStreamFinished: root.snapRows = root.parseList(this.text)
        }
        onExited: exitCode => {
            root.listing = false
            if (exitCode !== 0) root.snapRows = []
        }
    }
}
