import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.common

// Settings — Style B "card dashboard": 940px panel, horizontal tabs in the
// header, cards stacked in a scrollable content area. Keeps the panel contract
// (theme, active, health/weather/volume/notif/wallpaper, close()) intact.
Item {
    id: root

    property Theme theme: ThemeStore
    property bool active: false
    property var health: null
    property var weather: null
    property var volumeData: null
    property var notifData: null
    property var wallpaper: null
    signal close()

    readonly property var tabDefs: [
        { id: "display", label: "Display", glyph: "\uf108", desc: "Monitors, refresh rate, scaling, rotation and VRR." },
        { id: "bar",     label: "Bar",     glyph: "\uf0c9", desc: "Choose what the bar shows and how it behaves." },
        { id: "general", label: "General", glyph: "\uf013", desc: "Quick toggles, palette, wallpaper colour and accent." },
        { id: "system",  label: "System",  glyph: "\uf085", desc: "Health checks, config sync, audio and units." }
    ]
    property int currentTab: 0
    readonly property var activeTab: tabDefs[Math.max(0, Math.min(root.currentTab, tabDefs.length - 1))]

    readonly property real maxHeight: {
        var scr = root.QsWindow.window ? root.QsWindow.window.screen : null
        return Math.min(820, scr ? scr.height - theme.barHeight - 32 : 820)
    }

    clip: true
    implicitWidth: {
        var scr = root.QsWindow.window ? root.QsWindow.window.screen : null
        return scr ? Math.min(940, scr.width - 32) : 940
    }
    implicitHeight: {
        var content = pageLoader ? pageLoader.height : 0
        return Math.min(maxHeight, Math.max(560, content + 110))
    }

    onActiveChanged: {
        if (active) {
            if (health) health.checkDeps()
        }
    }
    onCurrentTabChanged: page.contentY = 0

    function componentFor(index) {
        if (index === 0) return displayComp
        if (index === 1) return barComp
        if (index === 2) return generalComp
        return systemComp
    }

    PanelBackground { anchors.fill: parent }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // ── header: brand · title/sub · horizontal tabs · close ──
        Rectangle {
            id: header
            Layout.fillWidth: true
            Layout.preferredHeight: 72
            color: Qt.alpha(theme.mantle, 0.55)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 14

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 10
                    color: Qt.alpha(theme.highlight, 0.14)
                    border.width: 1
                    border.color: Qt.alpha(theme.highlight, 0.35)

                    Text {
                        anchors.centerIn: parent
                        text: "\udb81\udc93"
                        color: theme.text
                        font.pixelSize: theme.fontSize + 5
                        font.family: theme.font
                    }
                }

                ColumnLayout {
                    Layout.preferredWidth: 320
                    Layout.maximumWidth: 320
                    Layout.minimumWidth: 120
                    Layout.fillHeight: true
                    spacing: 2

                    Item { Layout.fillHeight: true }

                    Text {
                        Layout.fillWidth: true
                        text: root.activeTab ? root.activeTab.label : "Settings"
                        color: root.theme.text
                        font.pixelSize: root.theme.fontSize + 2
                        font.bold: true
                        font.family: root.theme.fontUi
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.activeTab ? root.activeTab.desc : ""
                        color: root.theme.overlay2
                        font.pixelSize: root.theme.fontSizeMin - 0.5
                        font.family: root.theme.fontUi
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true }
                }

                Rectangle {
                    Layout.preferredWidth: tabRow.implicitWidth + 8
                    Layout.preferredHeight: 39
                    radius: 11
                    color: Qt.alpha(theme.crust, 0.55)
                    border.width: 1
                    border.color: Qt.alpha(theme.text, 0.07)

                    RowLayout {
                        id: tabRow
                        anchors.centerIn: parent
                        spacing: 4

                        Repeater {
                            model: root.tabDefs

                            Rectangle {
                                id: tabBtn
                                required property var modelData
                                required property int index
                                readonly property bool chosen: root.currentTab === index
                                Layout.preferredWidth: 80
                                Layout.preferredHeight: 31
                                radius: 8
                                color: chosen ? Qt.alpha(root.theme.highlight, 0.18)
                                     : tabMa.containsMouse ? Qt.alpha(root.theme.surface0, 0.45)
                                     : "transparent"
                                border.width: chosen ? 1 : 0
                                border.color: Qt.alpha(root.theme.highlight, 0.36)
                                Behavior on color { ColorAnimation { duration: 120 } }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        text: tabBtn.modelData.glyph
                                        color: tabBtn.chosen ? root.theme.highlight : root.theme.subtext0
                                        font.pixelSize: root.theme.fontSize
                                        font.family: root.theme.font
                                    }

                                    Text {
                                        text: tabBtn.modelData.label
                                        color: tabBtn.chosen ? root.theme.text : root.theme.subtext0
                                        font.pixelSize: root.theme.fontSize - 1
                                        font.bold: tabBtn.chosen
                                        font.family: root.theme.fontUi
                                    }
                                }

                                MouseArea {
                                    id: tabMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.currentTab = tabBtn.index
                                }
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                IconButton {
                    theme: root.theme
                    text: Glyphs.close
                    onClicked: root.close()
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Qt.alpha(theme.text, 0.07)
            }

            // Style B accent line across the very top of the panel.
            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 2
                spacing: 0

                Rectangle { width: parent.width * 0.46; height: 2; color: Qt.alpha(root.theme.highlight, 0.85) }
                Rectangle { width: parent.width * 0.27; height: 2; color: Qt.alpha(root.theme.teal, 0.7) }
                Rectangle { width: parent.width * 0.27; height: 2; color: Qt.alpha(root.theme.mauve, 0.75) }
            }
        }

        // ── scrollable card dashboard ──
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.alpha(theme.base, 0.35) }
                    GradientStop { position: 1.0; color: Qt.alpha(theme.mantle, 0.15) }
                }
            }

            Flickable {
                id: page
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                anchors.topMargin: 18
                anchors.bottomMargin: 12
                contentWidth: width
                contentHeight: pageLoader.height + 20
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                WheelScroll { flick: page }

                Loader {
                    id: pageLoader
                    width: Math.max(0, page.width - 8)
                    height: item ? item.implicitHeight : 0
                    sourceComponent: root.componentFor(root.currentTab)
                }
            }
        }
    }

    // ── tab pages ──
    property Component displayComp: Component {
        DisplayTab {
            theme: root.theme
            active: root.active
        }
    }

    property Component barComp: Component {
        BarTab {
            theme: root.theme
            active: root.active
        }
    }

    property Component generalComp: Component {
        GeneralTab {
            theme: root.theme
            active: root.active
            wallpaper: root.wallpaper
            volumeData: root.volumeData
            notifData: root.notifData
        }
    }

    property Component systemComp: Component {
        SystemTab {
            theme: root.theme
            active: root.active
            health: root.health
            weather: root.weather
        }
    }
}
