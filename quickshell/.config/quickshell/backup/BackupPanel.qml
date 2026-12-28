import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.common

// Backup config panel. Snapshots the manifest configs via
// scripts/backup-configs.sh (backup / rollback <stamp> / list) and rolls the
// live files back to a chosen snapshot. The engine processes live in the
// BackupRunner singleton, so closing this panel mid-run — including a
// destructive rollback — does not abort it; this file is visuals only and
// binds to the runner's state. Prefs keeps the stamp of the last run.
Item {
    id: root
    property Theme theme: ThemeStore
    property bool active: false
    signal close()

    // Capped to the screen under the bar; the list scrolls beyond that.
    readonly property real maxHeight: {
        var scr = root.QsWindow.window ? root.QsWindow.window.screen : null
        return Math.min(720, scr ? scr.height - theme.barHeight - theme.barPanelGap - 24 : 720)
    }

    clip: true
    implicitWidth: theme.panelWidthM
    implicitHeight: Math.min(maxHeight, content.implicitHeight + 2 * theme.panelMargin)

    onActiveChanged: {
        if (!active) return
        scroll.contentY = 0
        BackupRunner.refreshList()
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
                title: "Backup config"
                onClose: root.close()
            }

            // ── snapshot ──
            SectionCard {
                theme: root.theme
                title: "Snapshot"

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Spinner {
                        theme: root.theme
                        visible: BackupRunner.running
                        running: BackupRunner.running
                        size: root.theme.fontSize
                    }

                    Badge {
                        visible: !BackupRunner.running && Prefs.backupLastRun !== ""
                        theme: root.theme
                        text: Prefs.backupLastExit ? Glyphs.check + " ok" : Glyphs.close + " fail"
                        clr: Prefs.backupLastExit ? root.theme.green : root.theme.red
                        solid: true
                    }

                    Text {
                        visible: !BackupRunner.running && Prefs.backupLastRun !== ""
                        text: Prefs.backupLastRun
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
                        text: Glyphs.copy + " Backup now"
                        clr: root.theme.highlight
                        solid: true
                        pixelSize: root.theme.fontSize - 1
                        implicitHeight: 26
                        clickable: !BackupRunner.running
                        opacity: BackupRunner.running ? 0.5 : 1
                        onClicked: BackupRunner.runBackup(["backup"])
                    }

                    Badge {
                        theme: root.theme
                        text: Glyphs.refresh + " Dry-run"
                        clr: root.theme.blue
                        solid: true
                        pixelSize: root.theme.fontSize - 1
                        implicitHeight: 26
                        clickable: !BackupRunner.running
                        opacity: BackupRunner.running ? 0.5 : 1
                        onClicked: BackupRunner.runBackup(["backup", "--dry-run"])
                    }
                }

                // Last lines of the finished run, monospace, capped at ~8 lines.
                Rectangle {
                    visible: BackupRunner.lastLog !== ""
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
                        text: BackupRunner.lastLog
                        color: root.theme.subtext0
                        selectionColor: root.theme.highlight
                        font.pixelSize: root.theme.fontSizeMin
                        font.family: root.theme.font
                        background: null
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    }
                }
            }

            // ── snapshots ──
            SectionCard {
                theme: root.theme
                title: "Snapshots có sẵn"

                Text {
                    visible: BackupRunner.snapRows.length === 0 && !BackupRunner.listing
                    Layout.fillWidth: true
                    text: "Chưa có snapshot nào — bấm Backup now."
                    color: root.theme.overlay0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                    wrapMode: Text.WordWrap
                }

                Repeater {
                    model: BackupRunner.snapRows

                    Item {
                        id: snapRow
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 30

                        // Two-step rollback confirm: the first click arms the
                        // row ("Chắc chắn?") and auto-resets after 5s; the
                        // armed click runs the rollback. A list refresh (which
                        // rebuilds rows) also disarms — fine, the destructive
                        // click is the one that must be deliberate.
                        property bool confirming: false

                        Timer {
                            id: confirmTimer
                            interval: 5000
                            onTriggered: snapRow.confirming = false
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 8

                            Text {
                                Layout.fillWidth: true
                                text: snapRow.modelData.stamp
                                color: root.theme.text
                                font.pixelSize: root.theme.fontSize - 1
                                font.family: root.theme.fontUi
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: (snapRow.modelData.entries || "—") + " mục · " + snapRow.modelData.size
                                color: root.theme.overlay0
                                font.pixelSize: root.theme.fontSizeMin
                                font.family: root.theme.fontUi
                            }

                            Badge {
                                Layout.alignment: Qt.AlignVCenter
                                theme: root.theme
                                text: snapRow.confirming ? Glyphs.trash + " Chắc chắn?" : Glyphs.reply + " Rollback"
                                clr: snapRow.confirming ? root.theme.red : root.theme.peach
                                solid: true
                                pixelSize: root.theme.fontSizeMin
                                implicitHeight: 22
                                clickable: !BackupRunner.running
                                opacity: BackupRunner.running ? 0.5 : 1
                                onClicked: {
                                    if (!snapRow.confirming) {
                                        snapRow.confirming = true
                                        confirmTimer.restart()
                                    } else {
                                        confirmTimer.stop()
                                        snapRow.confirming = false
                                        BackupRunner.runRollback(snapRow.modelData.stamp)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                // Same safety guarantee as the sync panel: the run is owned by
                // the BackupRunner singleton, so closing mid-run is safe.
                text: BackupRunner.running
                    ? "Đang chạy — đóng panel không hủy backup/rollback."
                    : "Snapshot nằm trong ~/.cache/dotfiles-backup/ (rollback tự tạo snapshot pre-rollback-*)."
                color: root.theme.subtext0
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
                wrapMode: Text.WordWrap
            }
        }
    }
}
