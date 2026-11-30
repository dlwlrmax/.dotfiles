import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common

// Sync config panel. The checkbox lists mirror deps/sync.list (TSV: group,
// direction, label) and write ~/.local/state/quickshell/sync-selection.json,
// which scripts/sync-configs.sh — and the post-merge hook — read, so a pull
// from the terminal applies the same groups. Prefs keeps a fallback copy of
// the selection plus the stamp of the last run.
Item {
    id: root
    property Theme theme: ThemeStore
    property bool active: false
    signal close()

    // Manifest rows in file order: [{group, direction, label}].
    property var rows: []
    // group -> true per direction, mirroring the selection file.
    property var selection: ({ apply: {}, collect: {} })
    // Run state. lastLog holds the tail of the finished run (this open only).
    property bool running: false
    property string lastLog: ""
    property bool _pendingWrite: false

    readonly property var applyRows: rows.filter(function (r) { return r.direction === "apply" })
    readonly property var collectRows: rows.filter(function (r) { return r.direction === "collect" })

    // Engine paths. scriptDir honors XDG_CONFIG_HOME, else ~/.config.
    readonly property string scriptPath: theme.scriptDir + "/sync-configs.sh"
    readonly property string manifestPath: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
        + "/quickshell/deps/sync.list"
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/quickshell"
    readonly property string selectionPath: stateDir + "/sync-selection.json"

    // Capped to the screen under the bar; the list scrolls beyond that.
    readonly property real maxHeight: {
        var scr = root.QsWindow.window ? root.QsWindow.window.screen : null
        return Math.min(720, scr ? scr.height - theme.barHeight - 24 : 720)
    }

    clip: true
    implicitWidth: theme.panelWidthM
    implicitHeight: Math.min(maxHeight, content.implicitHeight + 2 * theme.panelMargin)

    onActiveChanged: {
        if (!active) return
        scroll.contentY = 0
        loadAll()
    }

    PanelBackground { anchors.fill: parent }

    Flickable {
        id: scroll
        anchors.fill: parent
        anchors.margins: theme.panelMargin
        contentWidth: width
        contentHeight: content.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        WheelScroll { flick: scroll }

        ColumnLayout {
            id: content
            width: scroll.width
            spacing: 10

            PanelHeader {
                theme: root.theme
                title: "Sync config"
                onClose: root.close()
            }

            // ── apply ──
            SectionCard {
                theme: root.theme
                title: "Apply khi pull"

                Text {
                    visible: root.applyRows.length === 0
                    Layout.fillWidth: true
                    text: "No apply groups in deps/sync.list"
                    color: root.theme.overlay0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: root.applyRows

                    CheckDelegate {
                        id: applyCheck
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 30
                        hoverEnabled: true
                        leftPadding: 4
                        rightPadding: 4
                        topPadding: 0
                        bottomPadding: 0
                        spacing: 8
                        text: modelData.label
                        checked: root.selection.apply[modelData.group] === true

                        indicator: Rectangle {
                            implicitWidth: 16
                            implicitHeight: 16
                            x: applyCheck.leftPadding
                            y: applyCheck.height / 2 - height / 2
                            radius: root.theme.radiusSm
                            color: applyCheck.checked ? root.theme.highlight : "transparent"
                            border.width: 1
                            border.color: applyCheck.checked ? root.theme.highlight : Qt.alpha(root.theme.text, 0.25)

                            Text {
                                anchors.centerIn: parent
                                visible: applyCheck.checked
                                text: Glyphs.check
                                color: root.theme.base
                                font.pixelSize: 11
                                font.family: root.theme.font
                            }
                        }

                        contentItem: Text {
                            leftPadding: applyCheck.indicator.width + applyCheck.spacing
                            text: applyCheck.text
                            color: root.theme.text
                            font.pixelSize: root.theme.fontSize - 1
                            font.family: root.theme.fontUi
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }

                        background: Rectangle {
                            visible: applyCheck.pressed || applyCheck.hovered
                            radius: root.theme.radiusMd
                            color: applyCheck.pressed ? root.theme.surface1 : root.theme.surface0
                        }

                        onToggled: root.setChecked("apply", modelData.group, applyCheck.checked)
                    }
                }
            }

            // ── collect ──
            SectionCard {
                theme: root.theme
                title: "Collect (live → repo)"

                Text {
                    Layout.fillWidth: true
                    text: "Collect auto-commits, không push"
                    color: root.theme.overlay0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                    wrapMode: Text.WordWrap
                }

                Text {
                    visible: root.collectRows.length === 0
                    Layout.fillWidth: true
                    text: "No collect groups in deps/sync.list"
                    color: root.theme.overlay0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: root.collectRows

                    CheckDelegate {
                        id: collectCheck
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 30
                        hoverEnabled: true
                        leftPadding: 4
                        rightPadding: 4
                        topPadding: 0
                        bottomPadding: 0
                        spacing: 8
                        text: modelData.label
                        checked: root.selection.collect[modelData.group] === true

                        indicator: Rectangle {
                            implicitWidth: 16
                            implicitHeight: 16
                            x: collectCheck.leftPadding
                            y: collectCheck.height / 2 - height / 2
                            radius: root.theme.radiusSm
                            color: collectCheck.checked ? root.theme.highlight : "transparent"
                            border.width: 1
                            border.color: collectCheck.checked ? root.theme.highlight : Qt.alpha(root.theme.text, 0.25)

                            Text {
                                anchors.centerIn: parent
                                visible: collectCheck.checked
                                text: Glyphs.check
                                color: root.theme.base
                                font.pixelSize: 11
                                font.family: root.theme.font
                            }
                        }

                        contentItem: Text {
                            leftPadding: collectCheck.indicator.width + collectCheck.spacing
                            text: collectCheck.text
                            color: root.theme.text
                            font.pixelSize: root.theme.fontSize - 1
                            font.family: root.theme.fontUi
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                        }

                        background: Rectangle {
                            visible: collectCheck.pressed || collectCheck.hovered
                            radius: root.theme.radiusMd
                            color: collectCheck.pressed ? root.theme.surface1 : root.theme.surface0
                        }

                        onToggled: root.setChecked("collect", modelData.group, collectCheck.checked)
                    }
                }
            }

            // ── run ──
            SectionCard {
                theme: root.theme
                title: "Run"

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Spinner {
                        theme: root.theme
                        visible: root.running
                        running: root.running
                        size: root.theme.fontSize
                    }

                    Badge {
                        visible: !root.running && Prefs.syncLastRun !== ""
                        theme: root.theme
                        text: Prefs.syncLastExit ? Glyphs.check + " ok" : Glyphs.close + " fail"
                        clr: Prefs.syncLastExit ? root.theme.green : root.theme.red
                        solid: true
                    }

                    Text {
                        visible: !root.running && Prefs.syncLastRun !== ""
                        text: Prefs.syncLastRun
                        color: root.theme.overlay0
                        font.pixelSize: root.theme.fontSizeMin
                        font.family: root.theme.fontUi
                    }

                    Item { Layout.fillWidth: true }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Badge {
                        theme: root.theme
                        text: Glyphs.download + " Pull & Sync now"
                        clr: root.theme.highlight
                        solid: true
                        pixelSize: root.theme.fontSize - 1
                        implicitHeight: 26
                        clickable: !root.running
                        opacity: root.running ? 0.5 : 1
                        onClicked: root.runSync(["apply"])
                    }

                    Badge {
                        theme: root.theme
                        text: Glyphs.refresh + " Dry-run"
                        clr: root.theme.blue
                        pixelSize: root.theme.fontSize - 1
                        implicitHeight: 26
                        clickable: !root.running
                        opacity: root.running ? 0.5 : 1
                        onClicked: root.runSync(["apply", "--dry-run"])
                    }

                    Badge {
                        theme: root.theme
                        text: Glyphs.upload + " Collect"
                        clr: root.theme.peach
                        pixelSize: root.theme.fontSize - 1
                        implicitHeight: 26
                        clickable: !root.running
                        opacity: root.running ? 0.5 : 1
                        onClicked: root.runSync(["collect"])
                    }
                }

                // Last lines of the finished run, monospace, capped at ~8 lines.
                Rectangle {
                    visible: root.lastLog !== ""
                    Layout.fillWidth: true
                    implicitHeight: Math.min(logArea.implicitHeight, 8 * (root.theme.fontSizeMin + 6))
                    radius: root.theme.radiusMd
                    color: Qt.alpha(root.theme.crust, 0.8)
                    clip: true

                    TextArea {
                        id: logArea
                        anchors.fill: parent
                        anchors.margins: 6
                        readOnly: true
                        textFormat: TextEdit.PlainText
                        wrapMode: TextArea.WrapAnywhere
                        text: root.lastLog
                        color: root.theme.subtext0
                        selectionColor: root.theme.highlight
                        font.pixelSize: root.theme.fontSizeMin
                        font.family: root.theme.font
                        background: null
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "Pull bằng terminal cũng tự apply theo selection (post-merge hook)."
                color: root.theme.overlay0
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
                wrapMode: Text.WordWrap
            }
        }
    }

    // ── selection I/O ──

    // The writer: one FileView per panel instance with a fixed path, so no
    // stale-path reloads — setText + save is a plain (non-atomic) write.
    FileView {
        id: selectionFv
        path: root.selectionPath
        preload: false
        printErrors: false
    }

    // Blocking reader, a fresh FileView per read (Db._readFile pattern: reusing
    // one and swapping `path` returns stale text).
    property Component _readerComp: Component {
        FileView { blockLoading: true; printErrors: false }
    }

    function _readFile(path) {
        var fv = _readerComp.createObject(root, { "path": path })
        if (!fv) return ""
        var t = fv.text()
        fv.destroy()
        return t
    }

    // deps/sync.list TSV: group, direction, label. Comments (#) and rows with
    // an unknown direction are skipped; a missing label falls back to the group.
    function parseManifest(text) {
        var out = []
        var lines = (text || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var s = lines[i].trim()
            if (s === "" || s.charAt(0) === "#") continue
            var f = s.split("\t")
            if (f.length < 2 || !f[0]) continue
            if (f[1] !== "apply" && f[1] !== "collect") continue
            out.push({ group: f[0], direction: f[1], label: (f[2] || "").trim() || f[0] })
        }
        return out
    }

    // First open with no selection file: every apply group checked, no collect
    // groups. A deleted file falls back to the Prefs copy before that.
    function defaultSelection() {
        var d = { apply: {}, collect: {} }
        for (var i = 0; i < rows.length; i++)
            if (rows[i].direction === "apply") d.apply[rows[i].group] = true
        return d
    }

    function loadAll() {
        rows = parseManifest(_readFile(manifestPath))
        var sel = null
        try {
            var d = JSON.parse(_readFile(selectionPath))
            if (d && d.apply && d.collect) sel = d
        } catch (e) {}
        if (sel) {
            selection = { apply: sel.apply, collect: sel.collect }
        } else if (Object.keys(Prefs.syncApply).length > 0 || Object.keys(Prefs.syncCollect).length > 0) {
            selection = { apply: Prefs.syncApply, collect: Prefs.syncCollect }
        } else {
            selection = defaultSelection()
            ensureStateDir()   // write it once the dir surely exists
        }
    }

    // Creates the state dir before the defaults are written. If the user
    // already toggled something, the exit handler still writes the current
    // selection, not the defaults.
    function ensureStateDir() {
        _pendingWrite = true
        if (!mkdirProc.running) mkdirProc.running = true
    }

    function setChecked(direction, group, on) {
        var m = selection[direction]
        if (!!m[group] === !!on) return
        var next = Object.assign({}, m)
        if (on) next[group] = true; else delete next[group]
        var s = { apply: selection.apply, collect: selection.collect }
        s[direction] = next
        selection = s
        writeSelection()
    }

    // Every checkbox change rewrites the selection file (the engine and the
    // post-merge hook read it) and the Prefs fallback copy.
    function writeSelection() {
        selectionFv.setText(JSON.stringify({ apply: selection.apply, collect: selection.collect }))
        selectionFv.save()
        Prefs.setSyncApply(selection.apply)
        Prefs.setSyncCollect(selection.collect)
    }

    // ── running the engine ──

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

    Process {
        id: mkdirProc
        command: ["bash", "-c", "mkdir -p \"$1\"", "mkdir", root.stateDir]
        onExited: if (root._pendingWrite) { root._pendingWrite = false; root.writeSelection() }
    }

    Process {
        id: syncProc
        stdout: StdioCollector { id: procOut }
        stderr: StdioCollector { id: procErr }
        onExited: exitCode => root.finishRun(exitCode === 0)
    }
}
