import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common

// System tab: health checks, config sync/backup, audio outputs, weather units.
ColumnLayout {
    id: root

    property Theme theme: ThemeStore
    property bool active: false
    property var health: null
    property var weather: null

    Layout.fillWidth: true
    spacing: 12

    // ── health ──
    SettingsSection {
        theme: root.theme
        title: "Health checks"
        note: "Dependencies and config validation."

        actions: ChoiceChip {
            theme: root.theme
            glyph: Glyphs.refresh
            text: "Re-check"
            enabled: !!root.health
            onClicked: {
                root.health.checkDeps()
                if (root.weather) root.weather.refresh()
            }
        }

        RowLayout {
            visible: !root.health || root.health.count === 0
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 8
                Layout.preferredHeight: 8
                radius: 4
                color: root.theme.green
            }

            Text {
                Layout.fillWidth: true
                text: "Everything looks fine"
                color: root.theme.text
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
            }

            Badge {
                theme: root.theme
                text: "OK"
                clr: root.theme.green
                pixelSize: root.theme.fontSizeMin - 1
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: !!root.health && root.health.count > 0
            spacing: 7

            Repeater {
                model: root.health ? root.health.issues : []

                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: issueLayout.implicitHeight + 14
                    radius: root.theme.radiusMd
                    color: Qt.alpha(root.theme.mantle, 0.26)
                    border.width: 1
                    border.color: Qt.alpha(root.theme.text, 0.05)

                    RowLayout {
                        id: issueLayout
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 9
                        spacing: 8

                        Rectangle {
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 4
                            color: modelData.level === "error" ? root.theme.red : root.theme.yellow
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: modelData.title
                                color: root.theme.text
                                font.pixelSize: root.theme.fontSizeMin
                                font.bold: true
                                font.family: root.theme.fontUi
                                wrapMode: Text.WordWrap
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.detail
                                color: root.theme.overlay2
                                font.pixelSize: root.theme.fontSizeMin - 1
                                font.family: root.theme.fontUi
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: !!root.health && root.health.missingDeps.length > 0
            text: "Install missing packages: scripts/check-deps.sh"
            color: root.theme.overlay2
            font.pixelSize: root.theme.fontSizeMin - 1
            font.family: root.theme.fontUi
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !!root.health
            spacing: 6

            ChoiceChip {
                visible: !!root.health && root.health.badConfigs.length > 0
                theme: root.theme
                glyph: Glyphs.check
                text: root.health && root.health.fixingConfigs ? "working\u2026" : "Stow configs"
                enabled: !!root.health && !root.health.fixingConfigs
                onClicked: root.health.fixConfigs()
            }

            ChoiceChip {
                theme: root.theme
                glyph: Glyphs.refresh
                text: "Reload shell"
                onClicked: Quickshell.reload(true)
            }

            Item { Layout.fillWidth: true }
        }
    }

    // ── config sync & backup ──
    SettingsSection {
        theme: root.theme
        title: "Config & backups"
        note: "Push shell config to dotfiles or archive a snapshot."

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ChoiceChip {
                theme: root.theme
                glyph: Glyphs.refresh
                text: "Sync config"
                onClicked: Panels.toggle("sync", Panels.screenName, 0)
            }

            ChoiceChip {
                theme: root.theme
                glyph: Glyphs.copy
                text: "Backup"
                onClicked: Panels.toggle("backup", Panels.screenName, 0)
            }

            Item { Layout.fillWidth: true }
        }
    }

    // ── audio ──
    SettingsSection {
        theme: root.theme
        title: "Audio"
        note: "Drop unused monitor audio outputs from the volume panel and output cycle."

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: "Hide HDMI / DisplayPort outputs"
                color: root.theme.text
                font.pixelSize: root.theme.fontSizeMin
                font.family: root.theme.fontUi
            }

            ToggleSwitch {
                theme: root.theme
                checked: Prefs.hideHdmiOutput
                onToggled: function (value) { Prefs.setHideHdmiOutput(value) }
            }
        }
    }

    // ── units ──
    SettingsSection {
        visible: !!root.weather
        theme: root.theme
        title: "Weather units"
        note: "Units used by the weather capsule and panel. Location is set in the weather panel."

        RowLayout {
            Layout.fillWidth: true
            spacing: 22

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Temperature"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                RowLayout {
                    spacing: 6

                    ChoiceChip {
                        theme: root.theme
                        text: "°C"
                        selected: !root.weather.fahrenheit
                        onClicked: root.weather.fahrenheit = false
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: "°F"
                        selected: root.weather.fahrenheit
                        onClicked: root.weather.fahrenheit = true
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Qt.alpha(root.theme.text, 0.07)
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Wind speed"
                    color: root.theme.subtext1
                    font.pixelSize: root.theme.fontSizeMin
                    font.bold: true
                    font.family: root.theme.fontUi
                }

                RowLayout {
                    spacing: 6

                    ChoiceChip {
                        theme: root.theme
                        text: "km/h"
                        selected: !root.weather.mph
                        onClicked: root.weather.mph = false
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: "mph"
                        selected: root.weather.mph
                        onClicked: root.weather.mph = true
                    }
                }
            }
        }
    }
}
