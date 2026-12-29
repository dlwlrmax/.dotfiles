import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import qs.common
import "../common/ListSync.js" as Sync

Item {
    id: root
    property Theme theme: ThemeStore
    property bool active: false
    property var dataSource: null  // shared KdeData instance
    property var actions: null     // shared KdeActions controller
    signal close()

    property var devices: dataSource ? dataSource.devices : []
    readonly property bool daemonUp: dataSource ? dataSource.daemonUp : true
    readonly property bool busy: !!(actions && actions.busy)

    // Device keys are held in a ListModel and updated in place, like the
    // notification panel: a new notification or battery tick only updates the
    // affected card instead of rebuilding every card and losing expanded state.
    ListModel { id: deviceModel }
    property var devicesByKey: ({})

    function syncDevices() {
        var list = root.devices || []
        var map = {}, keys = []
        for (var i = 0; i < list.length; i++) {
            var d = list[i] || {}
            var key = d.id !== undefined && d.id !== null ? String(d.id) : "device-" + i
            if (map[key] !== undefined) key = key + "#" + i
            map[key] = d
            keys.push(key)
        }
        devicesByKey = map
        Sync.sync(deviceModel, keys)
    }
    onDevicesChanged: syncDevices()
    Component.onCompleted: syncDevices()

    // Capped like the notification panel: content height up to the screen under the bar.
    readonly property real maxHeight: {
        var scr = root.QsWindow.window ? root.QsWindow.window.screen : null
        return Math.min(640, scr ? scr.height - theme.barHeight - theme.barPanelGap - 24 : 640)
    }

    onActiveChanged: {
        if (!active) return
        scrollView.contentY = 0
        if (root.dataSource && root.dataSource.refresh) root.dataSource.refresh()
    }

    clip: true
    implicitWidth: theme.panelWidthS
    implicitHeight: Math.min(maxHeight, content.implicitHeight + 2 * theme.panelMargin)

    PanelBackground {
        anchors.fill: parent
    }

    Flickable {
        id: scrollView
        anchors.fill: parent
        anchors.margins: theme.panelMargin
        contentWidth: width
        contentHeight: content.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        WheelScroll { flick: scrollView }

        ColumnLayout {
            id: content
            width: scrollView.width
            spacing: 10

            PanelHeader {
                theme: root.theme
                title: "KDE Connect"
                onClose: root.close()

                Spinner {
                    visible: root.busy
                    theme: root.theme
                    size: theme.fontSizeMin
                }

                Badge {
                    theme: root.theme
                    text: Glyphs.refresh + " Search"
                    clr: theme.blue
                    clickable: true
                    visible: root.daemonUp
                    onClicked: if (root.actions) root.actions.refreshDevices()
                }
            }

            // Last action result (ping sent, reply failed, ...).
            Badge {
                visible: !!root.actions && root.actions.status !== ""
                theme: root.theme
                text: root.actions ? root.actions.status : ""
                clr: root.actions && root.actions.statusOk ? theme.green : theme.red
                Layout.maximumWidth: content.width
            }

            // kdeconnectd not on the session bus.
            ColumnLayout {
                Layout.fillWidth: true
                visible: !root.daemonUp
                spacing: 8

                Text {
                    text: "KDE Connect isn't running"
                    color: theme.text
                    font.pixelSize: theme.fontSize
                    font.family: theme.fontUi
                }

                Badge {
                    theme: root.theme
                    text: "Start KDE Connect"
                    clr: theme.blue
                    solid: true
                    pixelSize: theme.fontSize - 1
                    implicitHeight: 26
                    clickable: true
                    onClicked: if (root.actions) root.actions.startDaemon()
                }
            }

            // Daemon up, nothing paired or in range.
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.daemonUp && root.devices.length === 0
                spacing: 8

                Text {
                    text: "No devices found"
                    color: theme.text
                    font.pixelSize: theme.fontSize
                    font.family: theme.fontUi
                }

                Text {
                    Layout.fillWidth: true
                    text: "Open KDE Connect on the phone (same network) and press Search."
                    color: theme.subtext0
                    font.pixelSize: theme.fontSizeMin
                    font.family: theme.fontUi
                    wrapMode: Text.WordWrap
                }
            }

            Repeater {
                model: deviceModel

                DeviceCard {
                    required property string k
                    theme: root.theme
                    device: root.devicesByKey[k] || ({})
                    actions: root.actions
                }
            }
        }
    }
}
