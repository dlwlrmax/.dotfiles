import QtQuick
import QtQuick.Layouts
import qs.common

// Bar settings tab: live ordered preview, widget visibility + order, and bar
// behaviour. Widget order persists in Prefs.barOrder and drives Bar.qml.
ColumnLayout {
    id: root

    property Theme theme: ThemeStore
    property bool active: false

    Layout.fillWidth: true
    spacing: 12

    readonly property var widgets: [
        { key: "mpris",    glyph: "", label: "Now playing",        hint: "Track title and playback controls" },
        { key: "stats",    glyph: "", label: "CPU / RAM / net",   hint: "Live system load and network rate" },
        { key: "weather",  glyph: "", label: "Weather",           hint: "Current temperature and conditions" },
        { key: "todo",     glyph: Glyphs.todo, label: "Todo list", hint: "Pending and overdue tasks" },
        { key: "zalo",     glyph: Glyphs.bug, label: "Zalo Triage bugs", hint: "Số bug cần check từ Zalo Triage" },
        { key: "volume",   glyph: "󰕾", label: "Volume",          hint: "Output volume and mute state" },
        { key: "phone",    glyph: "", label: "Phone · KDE Connect", hint: "Phone battery and notifications" },
        { key: "battery",  glyph: "󰁺", label: "Battery alerts",    hint: "Low or charging battery warning" },
        { key: "idle",     glyph: "󰈈", label: "Stay awake",       hint: "Idle inhibitor toggle" },
        { key: "tray",     glyph: "\uf00a", label: "System tray",  hint: "StatusNotifier tray icons" },
        { key: "controls", glyph: "\udb81\udc93", label: "Settings", hint: "Quick access button on bar" },
        { key: "launcher", glyph: "\uf002", label: "Launcher", hint: "App launcher button (off by default)" },
        { key: "clipboard", glyph: "\uf0c5", label: "Clipboard", hint: "Clipboard history button (off by default)" },
        { key: "power", glyph: "\uf011", label: "Power", hint: "Power menu button (off by default)" },
        { key: "privacy", glyph: "\udb80\udf6c", label: "Mic / camera", hint: "Appears while mic is muted/in use or camera is active" }
    ]

    readonly property int shownCount: {
        var _rev = Prefs.hidden
        var n = 0
        for (var i = 0; i < widgets.length; i++) if (Prefs.show(widgets[i].key)) n++
        return n
    }

    readonly property var previewOrder: {
        var _rev = Prefs.barOrder
        return Prefs.resolvedBarOrder()
    }

    readonly property var previewWidgets: {
        var order = previewOrder
        var out = []
        for (var i = 0; i < order.length; i++) {
            for (var j = 0; j < widgets.length; j++) {
                if (widgets[j].key === order[i]) {
                    out.push(widgets[j])
                    break
                }
            }
        }
        return out
    }

    function orderIndex(key) {
        var order = previewOrder
        return order.indexOf(key)
    }

    SettingsSection {
        theme: root.theme
        title: "Live preview"
        note: "Visible capsules update immediately."

        actions: Badge {
            theme: root.theme
            text: root.shownCount + " / " + root.widgets.length + " visible"
            clr: root.theme.blue
            pixelSize: root.theme.fontSizeMin - 1
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: previewFlow.implicitHeight + 20
            radius: 11
            color: Qt.alpha(root.theme.crust, 0.56)
            border.width: 1
            border.color: Qt.alpha(root.theme.text, 0.07)

            Flow {
                id: previewFlow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 5

                Repeater {
                    model: [1, 2, 3]

                    Rectangle {
                        required property int modelData
                        width: 22
                        height: 24
                        radius: root.theme.radiusSm
                        color: modelData === 1 ? Qt.alpha(root.theme.blue, 0.22)
                                               : "transparent"
                        border.width: 1
                        border.color: modelData === 1 ? Qt.alpha(root.theme.blue, 0.42)
                                                      : Qt.alpha(root.theme.text, 0.1)

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            color: modelData === 1 ? root.theme.text : root.theme.subtext0
                            font.pixelSize: root.theme.fontSizeMin
                            font.family: root.theme.fontUi
                        }
                    }
                }

                Text {
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    text: "kienct@hbr: dotfiles"
                    color: root.theme.subtext0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.fontUi
                }

                Repeater {
                    model: root.previewWidgets

                    Rectangle {
                        id: chip
                        required property var modelData
                        visible: {
                            var _rev = Prefs.hidden
                            return Prefs.show(modelData.key)
                        }
                        width: previewRow.implicitWidth + 16
                        height: 24
                        radius: root.theme.radiusMd
                        color: Qt.alpha(root.theme.surface0, 0.55)

                        RowLayout {
                            id: previewRow
                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                text: chip.modelData.glyph
                                color: root.theme.blue
                                font.pixelSize: root.theme.fontSize
                                font.family: root.theme.font
                            }

                            Text {
                                text: chip.modelData.label
                                color: root.theme.subtext1
                                font.pixelSize: root.theme.fontSizeMin - 1
                                font.family: root.theme.fontUi
                            }
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        theme: root.theme
        title: "Bar widgets"
        note: "Toggle a widget to show or hide it. Drag widgets on the bar (grip on hover) or use the arrows to reorder."

        actions: ChoiceChip {
            theme: root.theme
            text: root.shownCount === root.widgets.length ? "Hide all" : "Show all"
            onClicked: Prefs.setAllShown(root.shownCount < root.widgets.length)
        }

        GridLayout {
            id: widgetGrid
            Layout.fillWidth: true
            columns: 3
            columnSpacing: 7
            rowSpacing: 7

            Repeater {
                model: root.widgets

                Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool shown: {
                        var _rev = Prefs.hidden
                        return Prefs.show(modelData.key)
                    }
                    readonly property int position: root.orderIndex(modelData.key)
                    readonly property int total: root.previewOrder.length

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 0
                    Layout.preferredHeight: 62
                    radius: 9
                    color: rowMa.containsMouse ? Qt.alpha(root.theme.surface0, 0.42)
                                               : Qt.alpha(root.theme.mantle, 0.26)
                    border.width: 1
                    border.color: rowMa.containsMouse ? Qt.alpha(root.theme.text, 0.11)
                                                      : Qt.alpha(root.theme.text, 0.05)
                    Behavior on color { ColorAnimation { duration: 110 } }

                    MouseArea {
                        id: rowMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 28
                            radius: root.theme.radiusMd
                            color: row.shown ? Qt.alpha(root.theme.blue, 0.14)
                                             : Qt.alpha(root.theme.surface0, 0.45)

                            Text {
                                anchors.centerIn: parent
                                text: row.modelData.glyph
                                color: row.shown ? root.theme.blue : root.theme.overlay2
                                font.pixelSize: root.theme.fontSize + 2
                                font.family: root.theme.font
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.label
                                color: row.shown ? root.theme.text : root.theme.subtext0
                                font.pixelSize: root.theme.fontSizeMin
                                font.bold: row.shown
                                font.family: root.theme.fontUi
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: row.modelData.hint
                                color: root.theme.overlay2
                                font.pixelSize: root.theme.fontSizeMin - 1
                                font.family: root.theme.fontUi
                                elide: Text.ElideRight
                            }
                        }

                        ColumnLayout {
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 1

                            ToggleSwitch {
                                Layout.alignment: Qt.AlignHCenter
                                theme: root.theme
                                checked: row.shown
                                onToggled: function (value) { Prefs.setShown(row.modelData.key, value) }
                            }

                            RowLayout {
                                spacing: 0

                                IconButton {
                                    theme: root.theme
                                    text: Glyphs.prev
                                    glyphSize: root.theme.fontSizeMin
                                    enabled: row.position > 0
                                    onClicked: Prefs.moveBarWidget(row.modelData.key, -1)
                                }

                                IconButton {
                                    theme: root.theme
                                    text: Glyphs.next
                                    glyphSize: root.theme.fontSizeMin
                                    enabled: row.position >= 0 && row.position < row.total - 1
                                    onClicked: Prefs.moveBarWidget(row.modelData.key, 1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        theme: root.theme

        RowLayout {
            Layout.fillWidth: true
            spacing: 22

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "System stats screen"
                        color: root.theme.text
                        font.pixelSize: root.theme.fontSizeMin
                        font.bold: true
                        font.family: root.theme.fontUi
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Primary only, or mirror on every monitor."
                        color: root.theme.overlay2
                        font.pixelSize: root.theme.fontSizeMin - 1
                        font.family: root.theme.fontUi
                        wrapMode: Text.WordWrap
                    }
                }

                RowLayout {
                    spacing: 6

                    ChoiceChip {
                        theme: root.theme
                        text: "Primary"
                        selected: !Prefs.statsAllScreens
                        onClicked: Prefs.setStatsAllScreens(false)
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: "All screens"
                        selected: Prefs.statsAllScreens
                        onClicked: Prefs.setStatsAllScreens(true)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: false
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Qt.alpha(root.theme.text, 0.07)
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: "Panel wheel speed"
                        color: root.theme.text
                        font.pixelSize: root.theme.fontSizeMin
                        font.bold: true
                        font.family: root.theme.fontUi
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Faster step for hi-res mice."
                        color: root.theme.overlay2
                        font.pixelSize: root.theme.fontSizeMin - 1
                        font.family: root.theme.fontUi
                        wrapMode: Text.WordWrap
                    }
                }

                RowLayout {
                    spacing: 6

                    ChoiceChip {
                        theme: root.theme
                        text: "Native"
                        selected: Prefs.wheelStep <= 0
                        onClicked: Prefs.setWheelStep(0)
                    }

                    ChoiceChip {
                        theme: root.theme
                        text: "120 px"
                        selected: Prefs.wheelStep > 0
                        onClicked: Prefs.setWheelStep(120)
                    }
                }
            }
        }
    }
}
