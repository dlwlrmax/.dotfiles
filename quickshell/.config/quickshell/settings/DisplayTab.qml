import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common

// Display settings tab: monitor selector, resolution / refresh rate, scaling,
// rotation, VRR and live apply through Hyprland.
ColumnLayout {
    id: root

    property Theme theme: ThemeStore
    property bool active: false

    Layout.fillWidth: true
    spacing: 12

    property var monitors: []
    property int selected: 0
    property bool loading: false
    property bool busy: false
    property string error: ""
    property string notice: ""

    property var modes: []
    property var resolutions: []
    property var rates: []

    readonly property int vrrKeep: -99

    property bool pickEnabled: true
    property string pickRes: ""
    property real pickHz: 60
    property real pickScale: 1
    property int pickTransform: 0
    // vrrKeep = don't touch the configured/global VRR policy.
    property int pickVrr: vrrKeep

    property string baseRes: ""
    property real baseHz: 60
    property real baseScale: 1
    property int baseTransform: 0
    property int baseVrr: vrrKeep

    readonly property var monitor: monitors.length > 0 && selected >= 0 && selected < monitors.length ? monitors[selected] : null
    readonly property bool vrrCapable: !!monitor && !!monitor.hardwareDetails && monitor.hardwareDetails.vrrCapable === true
    readonly property bool dirty: {
        if (!monitor) return false
        if (pickEnabled !== !monitor.disabled) return true
        if (!pickEnabled) return false
        return pickRes !== baseRes
            || Math.abs(pickHz - baseHz) > 0.05
            || Math.abs(pickScale - baseScale) > 0.001
            || pickTransform !== baseTransform
            || pickVrr !== baseVrr
    }
    readonly property var scaleOptions: {
        var list = [1.0, 1.25, 1.5, 1.75, 2.0]
        if (pickScale > 0 && !list.some(function (v) { return Math.abs(v - pickScale) < 0.001 })) list.push(pickScale)
        if (baseScale > 0 && !list.some(function (v) { return Math.abs(v - baseScale) < 0.001 })) list.push(baseScale)
        list.sort(function (a, b) { return a - b })
        return list
    }
    readonly property var rotations: [
        { v: 0, label: "0°" },
        { v: 1, label: "90°" },
        { v: 2, label: "180°" },
        { v: 3, label: "270°" }
    ]
    readonly property var vrrChoices: [
        { v: vrrKeep, label: "Keep config" },
        { v: -1, label: "Global" },
        { v: 0, label: "Off" },
        { v: 2, label: "Fullscreen" },
        { v: 3, label: "Fullscreen + video" },
        { v: 1, label: "Always" }
    ]
    readonly property string rulePreview: {
        if (!monitor) return ""
        if (!pickEnabled) return monitor.name + ",disable"
        var pos = (monitor.x || 0) + "x" + (monitor.y || 0)
        var parts = [monitor.name, pickRes + "@" + fmtHz(pickHz), pos,
                     fmtScale(pickScale), String(pickTransform)]
        if (pickVrr !== vrrKeep) parts.push(String(pickVrr))
        return parts.join(",")
    }

    function luaRule() {
        if (!monitor) return "{}"
        var parts = ["output = " + JSON.stringify(monitor.name)]
        if (!pickEnabled) {
            parts.push("disabled = true")
            return "{ " + parts.join(", ") + " }"
        }
        var pos = (monitor.x || 0) + "x" + (monitor.y || 0)
        parts.push("disabled = false")
        parts.push("mode = " + JSON.stringify(pickRes + "@" + fmtHz(pickHz)))
        parts.push("position = " + JSON.stringify(pos))
        parts.push("scale = " + fmtScale(pickScale))
        parts.push("transform = " + String(pickTransform))
        if (pickVrr !== vrrKeep) parts.push("vrr = " + String(pickVrr))
        return "{ " + parts.join(", ") + " }"
    }

    function legacyRule() {
        if (!monitor) return ""
        if (!pickEnabled) return monitor.name + ",disable"
        var pos = (monitor.x || 0) + "x" + (monitor.y || 0)
        var parts = [monitor.name, pickRes + "@" + fmtHz(pickHz), pos,
                     fmtScale(pickScale), String(pickTransform)]
        if (pickVrr !== vrrKeep) parts.push(String(pickVrr))
        return parts.join(",")
    }

    function fmtHz(hz) {
        return String(Math.round(hz * 100) / 100)
    }

    function fmtScale(s) {
        return String(Math.round(s * 100) / 100)
    }

    function parseModes(m) {
        var raw = m.availableModes || []
        var seen = {}
        var list = []
        for (var i = 0; i < raw.length; i++) {
            var match = /^(\d+)x(\d+)@([0-9.]+)Hz$/.exec(raw[i])
            if (!match) continue
            var res = match[1] + "x" + match[2]
            var hz = parseFloat(match[3])
            var key = res + "@" + hz.toFixed(2)
            if (seen[key]) continue
            seen[key] = true
            list.push({
                res: res,
                w: parseInt(match[1]),
                h: parseInt(match[2]),
                hz: hz,
                hzLabel: fmtHz(hz),
                mode: res + "@" + match[3]
            })
        }
        var curRes = (m.width > 0 && m.height > 0) ? m.width + "x" + m.height : ""
        if (curRes !== "" && !list.some(function (x) { return x.res === curRes })) {
            var curHz = m.refreshRate > 0 ? m.refreshRate : 60
            list.push({
                res: curRes,
                w: m.width,
                h: m.height,
                hz: curHz,
                hzLabel: fmtHz(curHz),
                mode: curRes + "@" + fmtHz(curHz)
            })
        }
        list.sort(function (a, b) {
            if (b.w * b.h !== a.w * a.h) return b.w * b.h - a.w * a.h
            return b.hz - a.hz
        })
        var resSeen = {}
        var resList = []
        for (var j = 0; j < list.length; j++) {
            if (resSeen[list[j].res]) continue
            resSeen[list[j].res] = true
            resList.push(list[j].res)
        }
        return { modes: list, resolutions: resList }
    }

    function ratesFor(res) {
        var out = []
        for (var i = 0; i < modes.length; i++) {
            if (modes[i].res !== res) continue
            out.push({ hz: modes[i].hz, label: modes[i].hzLabel + " Hz" })
        }
        out.sort(function (a, b) { return b.hz - a.hz })
        return out
    }

    function loadDraft() {
        var m = monitor
        if (!m) {
            modes = []
            resolutions = []
            rates = []
            return
        }
        var parsed = parseModes(m)
        modes = parsed.modes
        resolutions = parsed.resolutions
        var curRes = (m.width > 0 && m.height > 0) ? m.width + "x" + m.height : ""
        if (resolutions.indexOf(curRes) < 0) curRes = resolutions.length ? resolutions[0] : ""
        pickRes = curRes
        baseRes = curRes
        var list = ratesFor(curRes)
        rates = list
        var wanted = m.refreshRate > 0 ? m.refreshRate : 60
        var chosen = wanted
        if (list.length > 0) {
            var best = list[0]
            var bestDiff = Math.abs(best.hz - wanted)
            for (var i = 1; i < list.length; i++) {
                var diff = Math.abs(list[i].hz - wanted)
                if (diff < bestDiff - 0.001) {
                    best = list[i]
                    bestDiff = diff
                }
            }
            chosen = best.hz
        }
        pickHz = chosen
        baseHz = chosen
        pickScale = m.scale > 0 ? m.scale : 1
        baseScale = pickScale
        pickTransform = typeof m.transform === "number" ? m.transform : 0
        baseTransform = pickTransform
        pickVrr = vrrKeep
        baseVrr = pickVrr
        pickEnabled = !m.disabled
    }

    function refresh() {
        if (monitorsProc.running || evalProc.running || legacyProc.running) return
        error = ""
        loading = true
        monitorsProc.running = true
    }

    function finishRefresh(exitCode) {
        loading = false
        if (exitCode !== 0) {
            error = (monErr.text || "hyprctl monitors failed").trim()
            return
        }
        var arr
        try { arr = JSON.parse(monOut.text) }
        catch (e) {
            error = "Could not parse Hyprland monitor list"
            return
        }
        if (!Array.isArray(arr)) {
            error = "Unexpected monitor list from Hyprland"
            return
        }
        monitors = arr
        if (selected >= monitors.length) selected = 0
        loadDraft()
    }

    function selectMonitor(i) {
        if (i === selected) return
        selected = i
        error = ""
        notice = ""
        loadDraft()
    }

    function chooseRes(res) {
        pickRes = res
        rates = ratesFor(res)
        if (rates.length > 0 && !rates.some(function (r) { return Math.abs(r.hz - pickHz) < 0.05 }))
            pickHz = rates[0].hz
        notice = ""
    }

    function chooseHz(hz) { pickHz = hz; notice = "" }
    function chooseScale(v) { pickScale = v; notice = "" }
    function chooseTransform(v) { pickTransform = v; notice = "" }
    function chooseVrr(v) { pickVrr = v; notice = "" }

    function applyDraft() {
        if (!monitor || !dirty || busy || evalProc.running || legacyProc.running) return
        error = ""
        notice = ""
        busy = true
        evalProc.command = ["hyprctl", "eval", "hl.monitor(" + luaRule() + ")"]
        evalProc.running = true
    }

    function processText(out, err) {
        return ((err.text || "") + " " + (out.text || "")).trim()
    }

    function finishApply(ok, message) {
        busy = false
        if (!ok) {
            error = message || "Failed to apply monitor rule"
            return
        }
        notice = "Applied live through Hyprland."
        applyTimer.restart()
    }

    function handleEvalResult(exitCode) {
        var out = processText(evalOut, evalErr)
        if (/eval is only supported|only supported with the lua config manager/i.test(out)) {
            legacyProc.command = ["hyprctl", "keyword", "monitor", legacyRule()]
            legacyProc.running = true
            return
        }
        if (exitCode !== 0 || /(^|\s)error:/i.test(out)) {
            finishApply(false, out || "hyprctl eval hl.monitor failed")
            return
        }
        finishApply(true, "")
    }

    function handleLegacyResult(exitCode) {
        var out = processText(legacyOut, legacyErr)
        if (exitCode !== 0 || /(^|\s)error:|can't work|not found|unknown request|invalid/i.test(out)) {
            finishApply(false, out || "hyprctl keyword monitor failed")
            return
        }
        finishApply(true, "")
    }

    function modeLabel(m) {
        if (!m) return ""
        if (m.disabled) return "Output disabled"
        return (m.width || 0) + "×" + (m.height || 0) + " · " + fmtHz(m.refreshRate || 0) + " Hz · "
            + fmtScale(m.scale || 1) + "x"
    }

    onActiveChanged: if (active) refresh()
    Component.onCompleted: if (active) refresh()

    Process {
        id: monitorsProc
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector { id: monOut }
        stderr: StdioCollector { id: monErr }
        onExited: exitCode => root.finishRefresh(exitCode)
    }

    Process {
        id: evalProc
        stdout: StdioCollector { id: evalOut }
        stderr: StdioCollector { id: evalErr }
        onExited: exitCode => root.handleEvalResult(exitCode)
    }

    Process {
        id: legacyProc
        stdout: StdioCollector { id: legacyOut }
        stderr: StdioCollector { id: legacyErr }
        onExited: exitCode => root.handleLegacyResult(exitCode)
    }

    Timer {
        id: applyTimer
        interval: 250
        onTriggered: root.refresh()
    }

    // ── monitors ──
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "Monitors"
            color: root.theme.text
            font.pixelSize: root.theme.fontSize
            font.bold: true
            font.family: root.theme.fontUi
        }

        Item { Layout.fillWidth: true }

        Text {
            visible: root.loading || root.busy
            text: "working\u2026"
            color: root.theme.blue
            font.pixelSize: root.theme.fontSizeMin
            font.family: root.theme.fontUi
        }

        ChoiceChip {
            theme: root.theme
            glyph: Glyphs.refresh
            text: "Refresh"
            enabled: !root.loading && !root.busy
            onClicked: root.refresh()
        }
    }

    Text {
        visible: root.error !== ""
        Layout.fillWidth: true
        text: root.error
        color: root.theme.red
        font.pixelSize: root.theme.fontSizeMin
        font.family: root.theme.fontUi
        wrapMode: Text.WordWrap
    }

    Text {
        visible: !root.loading && root.monitors.length === 0 && root.error === ""
        Layout.fillWidth: true
        text: "No monitors reported by Hyprland."
        color: root.theme.overlay2
        font.pixelSize: root.theme.fontSizeMin
        font.family: root.theme.fontUi
    }

    GridLayout {
        id: monitorGrid
        visible: root.monitors.length > 0
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 10
        rowSpacing: 10

        Repeater {
            model: root.monitors

            Rectangle {
                id: card
                required property var modelData
                required property int index
                readonly property bool chosen: index === root.selected
                readonly property bool off: !!modelData.disabled

                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredWidth: 0
                Layout.preferredHeight: 62
                radius: 11
                color: chosen ? Qt.alpha(root.theme.highlight, 0.14)
                     : cardMa.containsMouse ? Qt.alpha(root.theme.surface0, 0.55)
                     : Qt.alpha(root.theme.crust, 0.34)
                border.width: 1
                border.color: chosen ? Qt.alpha(root.theme.highlight, 0.48)
                            : cardMa.containsMouse ? Qt.alpha(root.theme.text, 0.22)
                            : Qt.alpha(root.theme.text, 0.08)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on border.color { ColorAnimation { duration: 120 } }

                MouseArea {
                    id: cardMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectMonitor(card.index)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 31
                        Layout.preferredHeight: 31
                        radius: 9
                        color: Qt.alpha(root.theme.blue, card.chosen ? 0.16 : 0.08)

                        Text {
                            anchors.centerIn: parent
                            text: "\uf108"
                            color: card.chosen ? root.theme.blue : root.theme.subtext0
                            font.pixelSize: root.theme.fontSize + 3
                            font.family: root.theme.font
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            spacing: 6

                            Text {
                                text: card.modelData.name || "output"
                                color: root.theme.text
                                font.pixelSize: root.theme.fontSize
                                font.bold: true
                                font.family: root.theme.font
                            }

                            Text {
                                visible: !!card.modelData.focused
                                text: "focused"
                                color: root.theme.highlight
                                font.pixelSize: root.theme.fontSizeMin - 1
                                font.family: root.theme.fontUi
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.modeLabel(card.modelData)
                            color: root.theme.overlay2
                            font.pixelSize: root.theme.fontSizeMin
                            font.family: root.theme.fontUi
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: !!(card.modelData.description || card.modelData.make || card.modelData.model)
                            text: card.modelData.description || [card.modelData.make, card.modelData.model].filter(Boolean).join(" ")
                            color: root.theme.overlay2
                            font.pixelSize: root.theme.fontSizeMin - 1
                            font.family: root.theme.fontUi
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 8
                        Layout.preferredHeight: 8
                        radius: 4
                        color: card.chosen ? root.theme.blue
                             : card.off ? root.theme.overlay0
                             : Qt.alpha(root.theme.green, 0.85)
                        border.width: 1
                        border.color: card.chosen ? Qt.alpha(root.theme.highlight, 0.6)
                                    : Qt.alpha(root.theme.text, 0.25)
                    }
                }
            }
        }
    }

    // ── output mode & layout ──
    SettingsSection {
        visible: !!root.monitor
        theme: root.theme
        title: "Output"
        note: root.monitor
              ? root.monitor.name + " \u00b7 "
                + (root.monitor.description
                   || [root.monitor.make, root.monitor.model].filter(Boolean).join(" ")
                   || "Unknown display")
                + (root.monitor.focused ? " \u00b7 focused display" : "")
              : ""

        actions: RowLayout {
            spacing: 7

            Text {
                text: "Enabled"
                color: root.theme.subtext1
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
            }

            ToggleSwitch {
                theme: root.theme
                checked: root.pickEnabled
                onToggled: function (value) { root.pickEnabled = value; root.notice = "" }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 24
            rowSpacing: 14
            enabled: root.pickEnabled
            opacity: root.pickEnabled ? 1 : 0.42

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                spacing: 7

                Text {
                    text: "Resolution"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.resolutions

                        ChoiceChip {
                            required property string modelData
                            theme: root.theme
                            text: modelData.replace("x", "\u00d7")
                            selected: modelData === root.pickRes
                            onClicked: root.chooseRes(modelData)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                spacing: 7

                Text {
                    text: "Refresh rate"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.rates

                        ChoiceChip {
                            required property var modelData
                            theme: root.theme
                            text: modelData.label
                            selected: Math.abs(modelData.hz - root.pickHz) < 0.05
                            onClicked: root.chooseHz(modelData.hz)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                spacing: 7

                Text {
                    text: "Scale"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.scaleOptions

                        ChoiceChip {
                            required property real modelData
                            theme: root.theme
                            text: Math.round(modelData * 100) + "%"
                            selected: Math.abs(modelData - root.pickScale) < 0.001
                            onClicked: root.chooseScale(modelData)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                spacing: 7

                Text {
                    text: "Rotation"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.rotations

                        ChoiceChip {
                            required property var modelData
                            theme: root.theme
                            text: modelData.label
                            selected: modelData.v === root.pickTransform
                            onClicked: root.chooseTransform(modelData.v)
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignTop
                spacing: 7

                Text {
                    text: "Variable refresh"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                Flow {
                    visible: root.vrrCapable
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: root.vrrChoices

                        ChoiceChip {
                            required property var modelData
                            theme: root.theme
                            text: modelData.label
                            selected: modelData.v === root.pickVrr
                            onClicked: root.chooseVrr(modelData.v)
                        }
                    }
                }

                Text {
                    visible: !root.vrrCapable
                    Layout.fillWidth: true
                    text: "Not supported by this output."
                    color: root.theme.overlay2
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                }
            }
        }
    }

    // ── monitor rule & apply ──
    Rectangle {
        visible: !!root.monitor
        Layout.fillWidth: true
        implicitHeight: ruleLayout.implicitHeight + 24
        radius: 12
        color: Qt.alpha(root.theme.crust, 0.52)
        border.width: 1
        border.color: Qt.alpha(root.theme.text, 0.08)

        ColumnLayout {
            id: ruleLayout
            anchors.fill: parent
            anchors.leftMargin: 15
            anchors.rightMargin: 15
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: "Hyprland monitor rule"
                        color: root.theme.subtext1
                        font.pixelSize: root.theme.fontSizeMin
                        font.bold: true
                        font.family: root.theme.fontUi
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.rulePreview
                        color: root.theme.text
                        font.pixelSize: root.theme.fontSizeMin
                        font.family: root.theme.font
                        wrapMode: Text.WrapAnywhere
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Text {
                        visible: root.dirty
                        text: "Unsaved changes"
                        color: root.theme.yellow
                        font.pixelSize: root.theme.fontSizeMin - 1
                        font.family: root.theme.fontUi
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: "Reset"
                        clickable: root.dirty && !root.busy
                        onClicked: root.loadDraft()
                    }

                    ChoiceChip {
                        theme: root.theme
                        glyph: Glyphs.check
                        text: "Apply"
                        selected: root.dirty
                        clickable: root.dirty && !root.busy
                        onClicked: root.applyDraft()
                    }
                }
            }

            Text {
                visible: root.error !== ""
                Layout.fillWidth: true
                text: root.error
                color: root.theme.red
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
                wrapMode: Text.WordWrap
            }

            Text {
                visible: root.notice !== ""
                Layout.fillWidth: true
                text: root.notice
                color: root.theme.green
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
                wrapMode: Text.WordWrap
            }

            Text {
                visible: root.dirty && root.notice !== ""
                Layout.fillWidth: true
                text: "Rule applies live. Add it to hypr/lua/monitors.lua to keep it after a Hyprland restart."
                color: root.theme.overlay2
                font.pixelSize: root.theme.fontSizeMin - 1
                font.family: root.theme.fontUi
                wrapMode: Text.WordWrap
            }
        }
    }
}
