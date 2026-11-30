pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// SyncRunner — owns the sync engine processes, outliving SyncPanel
// instances (PanelHost destroys a panel on close, which used to kill a
// running sync mid-flight: a stray could sit in backup with the stow link
// gone until the next apply). All run state lives here; the panel is
// visuals + selection I/O and binds to this singleton.
Singleton {
    id: root

    // ── run state ──
    property bool running: false
    // Tail of the finished run; kept for the shell session, so reopening the
    // panel still shows the last log.
    property string lastLog: ""

    // ── pending-defaults write ──
    // The panel owns the selection object; the runner owns the dir-creating
    // mkdir. When the panel falls back to defaults with no selection file
    // yet, it sets `pendingSelection` to the current selection — and re-sets
    // it on every checkbox toggle — then calls ensureStateDir(). mkdirProc's
    // onExited serializes the *latest* pendingSelection, so early toggles
    // before mkdir completes are not lost. A plain JS object outlives the
    // panel instance, so the write still lands even if the panel is closed
    // before mkdir exits (which used to lose the defaults entirely).
    property var pendingSelection: null
    property bool _pendingWrite: false

    // ── engine paths ── scriptDir honors XDG_CONFIG_HOME, else ~/.config.
    readonly property string scriptPath: ThemeStore.scriptDir + "/sync-configs.sh"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/quickshell"
    readonly property string selectionPath: stateDir + "/sync-selection.json"

    // The runner's own writer for the pending-defaults write: one FileView
    // with a fixed path, so no stale-path reloads — setText + save is a
    // plain (non-atomic) write. The panel has its own writer for toggles;
    // both write the same path with the same content, last write wins.
    FileView {
        id: selectionFv
        path: root.selectionPath
        preload: false
        printErrors: false
    }

    // Creates the state dir before the defaults are written. If the user
    // already toggled something, the exit handler still writes the current
    // selection (via pendingSelection), not a snapshot of the defaults.
    function ensureStateDir() {
        _pendingWrite = true
        if (!mkdirProc.running) mkdirProc.running = true
    }

    function runSync(args) {
        if (running) return
        running = true
        lastLog = ""
        syncProc.command = ["bash", scriptPath].concat(args)
        syncProc.running = true
    }

    function finishRun(ok) {
        running = false
        var combined = ((procOut.text || "") + "\n" + (procErr.text || "")).trim()
        lastLog = combined.length > 0 ? tail(combined, 8) : ""
        Prefs.setSyncResult(ok, Qt.formatDateTime(new Date(), "HH:mm dd/MM"))
    }

    function tail(text, n) {
        var lines = text.split("\n")
        if (lines.length > n) lines = lines.slice(lines.length - n)
        return lines.join("\n")
    }

    // mkdir-exit half of the pending write: file + Prefs fallback copy.
    function writePending() {
        var s = pendingSelection
        if (!s || !s.apply || !s.collect) return
        selectionFv.setText(JSON.stringify({ apply: s.apply, collect: s.collect }))
        selectionFv.save()
        Prefs.setSyncApply(s.apply)
        Prefs.setSyncCollect(s.collect)
    }

    Process {
        id: mkdirProc
        command: ["bash", "-c", "mkdir -p \"$1\"", "mkdir", root.stateDir]
        onExited: if (root._pendingWrite) { root._pendingWrite = false; root.writePending() }
    }

    Process {
        id: syncProc
        stdout: StdioCollector { id: procOut }
        stderr: StdioCollector { id: procErr }
        onExited: exitCode => root.finishRun(exitCode === 0)
    }
}
