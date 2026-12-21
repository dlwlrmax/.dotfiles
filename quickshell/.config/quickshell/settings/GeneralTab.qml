import QtQuick
import QtQuick.Layouts
import qs.common
import qs.controls

// General settings tab: quick toggles, theme source, live wallpaper palette
// and the highlight accent colour.
ColumnLayout {
    id: root

    property Theme theme: ThemeStore
    property bool active: false
    property var wallpaper: null
    property var volumeData: null
    property var notifData: null

    Layout.fillWidth: true
    spacing: 12

    SettingsSection {
        theme: root.theme
        title: "Quick toggles"
        note: "Click a tile to flip the setting immediately."

        QuickTiles {
            theme: root.theme
            active: root.active
            volumeData: root.volumeData
            notifData: root.notifData
        }
    }

    SettingsSection {
        theme: root.theme
        title: "Theme"
        note: "Palette source for the shell and panels."

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ChoiceChip {
                Layout.fillWidth: true
                implicitHeight: 30
                theme: root.theme
                text: "Catppuccin"
                glyph: "\uf0d1"
                selected: Prefs.themeMode !== "wallpaper"
                onClicked: Prefs.setThemeMode("catppuccin")
            }

            ChoiceChip {
                Layout.fillWidth: true
                implicitHeight: 30
                theme: root.theme
                text: "From wallpaper"
                glyph: "\uf03e"
                selected: Prefs.themeMode === "wallpaper"
                onClicked: Prefs.setThemeMode("wallpaper")
            }

            ChoiceChip {
                theme: root.theme
                text: "Wallpapers"
                glyph: Glyphs.refresh
                clickable: true
                onClicked: Panels.toggle("wallpaper", Panels.screenName, 0)
            }
        }

        // Current wallpaper + follow / regenerate while in wallpaper mode.
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: Prefs.themeMode === "wallpaper"

            Rectangle {
                Layout.preferredWidth: 88
                Layout.preferredHeight: 50
                radius: root.theme.radiusMd
                color: root.theme.surface0
                clip: true

                Image {
                    anchors.fill: parent
                    source: root.wallpaper && root.wallpaper.current ? "file://" + root.wallpaper.current : ""
                    sourceSize.width: 176
                    sourceSize.height: 100
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text {
                    Layout.fillWidth: true
                    text: root.wallpaper ? root.wallpaper.nameOf(root.wallpaper.current || "") : ""
                    color: root.theme.text
                    font.pixelSize: root.theme.fontSize - 1
                    font.family: root.theme.fontUi
                    elide: Text.ElideRight
                }

                RowLayout {
                    spacing: 6

                    ChoiceChip {
                        theme: root.theme
                        text: Prefs.autoFollow ? Glyphs.check + " Follows wallpaper" : "Follow wallpaper"
                        selected: Prefs.autoFollow
                        onClicked: Prefs.setAutoFollow(!Prefs.autoFollow)
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: root.wallpaper && root.wallpaper.generating ? "working\u2026" : Glyphs.refresh + " Regenerate"
                        clickable: !!root.wallpaper && !root.wallpaper.generating
                        onClicked: root.wallpaper.regenerate()
                    }
                }
            }
        }

        // The whole palette as small readable tiles, not unlabeled dots.
        Flow {
            Layout.fillWidth: true
            spacing: 5

            Repeater {
                model: ["crust", "mantle", "base", "surface0", "surface1", "surface2", "overlay0", "overlay1", "overlay2",
                        "subtext0", "subtext1", "text", "rosewater", "flamingo", "pink", "mauve", "red", "maroon", "peach",
                        "yellow", "green", "teal", "sky", "sapphire", "blue", "lavender"]

                Rectangle {
                    required property string modelData
                    width: 22
                    height: 22
                    radius: 6
                    color: root.theme[modelData]
                    border.width: 1
                    border.color: Qt.alpha(root.theme.text, 0.18)
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: Prefs.themeMode === "wallpaper"
                  ? "Colours are generated from the wallpaper and update live."
                  : "The built-in Catppuccin Mocha palette."
            color: root.theme.overlay0
            font.pixelSize: root.theme.fontSizeMin
            font.family: root.theme.fontUi
            wrapMode: Text.WordWrap
        }
    }

    SettingsSection {
        theme: root.theme
        title: "Accent colour"
        note: "Used for today's date, the play button and focused search fields."

        Flow {
            Layout.fillWidth: true
            spacing: 8

            Repeater {
                model: Prefs.themeMode === "wallpaper" ? Prefs.accentChoices
                       : Prefs.accentChoices.filter(function (a) { return a !== "auto" })

                Rectangle {
                    id: sw
                    required property string modelData
                    readonly property bool picked: Prefs.accentName === modelData
                    width: 28
                    height: 28
                    radius: 14
                    color: modelData === "auto" ? ShellPalette.get("highlight", root.theme.mauve) : root.theme[modelData]
                    border.width: picked ? 3 : 1
                    border.color: picked ? root.theme.text : Qt.alpha(root.theme.text, 0.25)
                    scale: swMa.containsMouse ? 1.1 : 1
                    Behavior on scale {
                        SpringAnimation {
                            spring: root.theme.springPress
                            damping: root.theme.dampingPress
                            epsilon: root.theme.epsilonPress
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: sw.picked || sw.modelData === "auto"
                        text: sw.modelData === "auto" && !sw.picked ? "A" : Glyphs.check
                        color: root.theme.base
                        font.pixelSize: root.theme.fontSize
                        font.bold: true
                        font.family: root.theme.font
                    }

                    MouseArea {
                        id: swMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Prefs.setAccent(sw.modelData)
                    }
                }
            }
        }
    }
}
