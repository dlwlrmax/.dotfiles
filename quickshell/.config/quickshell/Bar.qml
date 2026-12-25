import Quickshell
import Quickshell.Hyprland._Ipc
import QtQuick
import QtQuick.Layouts
import qs.common
import qs.workspaces
import qs.windowtitle
import qs.clock
import qs.mpris
import qs.cpu
import qs.netspeed
import qs.weather
import qs.todo
import qs.zalotriage
import qs.volume
import qs.battery
import qs.idleinhibitor
import qs.kdeconnect
import qs.notification
import qs.systemtray
import qs.controls

Item {
    id: bar
    property Theme theme: ThemeStore
    required property var monitor
    // name: Panels name; centerX: window-space x of the clicked widget (0 = unknown)
    signal togglePanel(string name, int centerX)
    property var weatherWidget: null
    readonly property var orderedKeys: {
        var _rev = Prefs.barOrder
        return Prefs.resolvedBarOrder()
    }
    property var kdeDataSource: null
    property var notifDataSource: null
    property var cpuDataSource: null
    property var netDataSource: null
    property var weatherDataSource: null
    property var todoDataSource: null
    property var zaloDataSource: null
    property var volumeDataSource: null
    property var batteryDataSource: null
    property var healthDataSource: null
    // CPU/RAM/net stats only on the primary screen; secondary bars stay quiet.
    property bool showStats: true
    // Narrow screens (portrait 1080, 1280-1366 laptops): move tray left of the
    // clock and trim the media/CPU widgets so nothing clips off the right edge.
    readonly property bool compact: width < 1400

    // Window-space x of an item's centre (bars span the full screen width),
    // used to anchor panels under the widget that opened them.
    function centerOf(item) {
        return item.mapToItem(null, item.width / 2, 0).x
    }

    // One tray capsule, loaded either on the right (wide bars) or left of the
    // clock (compact bars); only one instance is active at a time.
    property Component trayCapsule: Component {
        Capsule {
            theme: bar.theme
            readonly property bool shown: Prefs.show("tray")

            SystemTray {
                id: trayWidget
                Layout.alignment: Qt.AlignVCenter
                theme: bar.theme
                onToggleOverflow: bar.togglePanel("tray", bar.centerOf(trayWidget))
            }
        }
    }

    // Ordered right-side widgets. Every capsule is its own component so the
    // Settings panel can reorder and hide them without touching bar layout.
    function shouldLoad(key) {
        var _hidden = Prefs.hidden
        if (key === "stats") return bar.showStats
        if (key === "tray") return !bar.compact && Prefs.show("tray")
        return Prefs.show(key)
    }

    function componentFor(key) {
        switch (key) {
        case "mpris": return mprisComp
        case "stats": return statsComp
        case "weather": return weatherComp
        case "todo": return todoComp
        case "zalo": return zaloComp
        case "volume": return volumeComp
        case "phone": return phoneComp
        case "battery": return batteryComp
        case "idle": return idleComp
        case "controls": return controlsComp
        case "tray": return trayCapsule
        }
        return null
    }

    property Component mprisComp: Component {
        Item {
            id: mprisWrap
            readonly property bool shown: mprisWidget.currentPlayer !== null
            implicitWidth: mprisWidget.implicitWidth
            implicitHeight: mprisWidget.implicitHeight
            Layout.alignment: Qt.AlignVCenter

            Mpris {
                id: mprisWidget
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                theme: bar.theme
                compact: bar.compact
                maxWidth: rightSection.mprisMaxWidth
                onTogglePanel: centerX => bar.togglePanel("mpris", centerX)
            }
        }
    }

    property Component statsComp: Component {
        Capsule {
            theme: bar.theme
            readonly property bool shown: true

            Cpu {
                theme: bar.theme
                compact: bar.compact
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.cpuDataSource
                onTogglePanel: bar.togglePanel("sysUsage", bar.centerOf(this))
            }

            Separator {
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
            }

            NetSpeed {
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.netDataSource
                onTogglePanel: bar.togglePanel("net", bar.centerOf(this))
            }
        }
    }

    property Component weatherComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            Weather {
                id: weatherItem
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.weatherDataSource
                onTogglePanel: bar.togglePanel("weather", bar.centerOf(weatherItem))
            }
        }
    }

    property Component todoComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            Todo {
                id: todoItem
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.todoDataSource
                onTogglePanel: bar.togglePanel("todo", bar.centerOf(todoItem))
            }
        }
    }

    property Component zaloComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            ZaloTriage {
                id: zaloItem
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.zaloDataSource
            }
        }
    }

    property Component volumeComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            Volume {
                id: volumeItem
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
                dataSource: bar.volumeDataSource
                onTogglePanel: bar.togglePanel("volume", bar.centerOf(volumeItem))
            }
        }
    }

    property Component phoneComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            KDEConnect {
                id: kdeItem
                theme: bar.theme
                dataSource: bar.kdeDataSource
                Layout.alignment: Qt.AlignVCenter
                onTogglePanel: centerX => bar.togglePanel("kde", centerX)
            }
        }
    }

    property Component batteryComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: !!batteryItem.dev

            Battery {
                id: batteryItem
                theme: bar.theme
                dataSource: bar.batteryDataSource
                onTogglePanel: centerX => bar.togglePanel("battery", centerX)
            }
        }
    }

    property Component idleComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            IdleInhibitorWidget {
                id: idleItem
                visible: Prefs.show("idle")
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    property Component controlsComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6
            readonly property bool shown: true

            ControlsWidget {
                id: controlsItem
                visible: Prefs.show("controls")
                issueCount: bar.healthDataSource ? bar.healthDataSource.count : 0
                hasErrors: !!bar.healthDataSource && bar.healthDataSource.hasErrors
                theme: bar.theme
                onTogglePanel: bar.togglePanel("settings", bar.centerOf(controlsItem))
            }
        }
    }

    // Non-configurable status indicators stay grouped at the end of the row.
    property Component utilityComp: Component {
        Capsule {
            theme: bar.theme
            spacing: 6

            Text {
                id: gamingIndicator
                visible: ShellState.gamingMonitor !== ""
                text: "\uf11b"   // nf-fa-gamepad
                color: bar.theme.peach
                font.pixelSize: bar.theme.fontSize + 4
                font.family: bar.theme.font
                Layout.alignment: Qt.AlignVCenter

                HoverHandler { id: gamingHover }

                BarTooltip {
                    target: gamingIndicator
                    theme: bar.theme
                    hovered: gamingHover.hovered
                    ignoreQuiet: true
                    text: "Gaming mode on"
                          + (ShellState.gamingMonitor !== "*" ? " (" + ShellState.gamingMonitor + ")" : "")
                          + "\nPopups hidden on the game's screen, except critical ones"
                }
            }

            Notification {
                id: barNotif
                theme: bar.theme
                dataSource: bar.notifDataSource
                Layout.alignment: Qt.AlignVCenter
                onTogglePanel: bar.togglePanel("notif", bar.centerOf(barNotif))
            }
        }
    }

    Rectangle {
        id: barRect
        anchors.fill: parent
        color: theme.barColor
        radius: theme.radiusXl

        RowLayout {
            id: leftSection
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12

            Workspaces {
                id: workspaces
                monitor: bar.monitor
                Layout.alignment: Qt.AlignVCenter
            }

            WindowTitle {
                Layout.alignment: Qt.AlignVCenter
                Layout.maximumWidth: {
                    if (!bar.compact) return Math.max(0, (bar.width / 2) - 150 - workspaces.width)
                    var trayReserve = Prefs.show("tray")
                        ? (trayLeft.item ? trayLeft.item.implicitWidth : 0) + leftSection.spacing * 2
                        : leftSection.spacing
                    return Math.max(0, bar.width / 2 - centerClock.width / 2 - 24
                                       - workspaces.width - trayReserve)
                }
            }

            Loader {
                id: trayLeft
                active: bar.compact
                visible: active && Prefs.show("tray")
                sourceComponent: bar.trayCapsule
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: item ? item.implicitWidth : 0
                Layout.preferredHeight: item ? item.implicitHeight : 0
            }
        }

        Clock {
            id: centerClock
            anchors.centerIn: parent
            onTogglePanel: bar.togglePanel("calendar", bar.centerOf(centerClock))
        }

        RowLayout {
            id: rightSection
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, parent.width / 2 - centerClock.width / 2 - 32)
            spacing: 6
            clip: true

            readonly property real availableWidth: parent.width / 2 - centerClock.width / 2 - 32
            property real mprisMaxWidth: {
                let used = 0
                let shown = 0
                for (let i = 0; i < children.length; i++) {
                    let c = children[i]
                    if (!c || c.isMprisWidget || !c.visible) continue
                    used += c.contentWidth || 0
                    shown++
                }
                used += spacing * Math.max(0, shown - 1)
                return Math.max(60, availableWidth - used - 24)
            }

            Repeater {
                model: bar.orderedKeys

                Loader {
                    id: widgetLoader
                    required property string modelData
                    readonly property bool isMprisWidget: modelData === "mpris"
                    readonly property bool wanted: bar.shouldLoad(modelData)
                    readonly property bool widgetShown: item ? item.shown : false
                    readonly property real contentWidth: item ? item.implicitWidth : 0
                    readonly property real contentHeight: item ? item.implicitHeight : 0
                    active: wanted
                    sourceComponent: wanted ? bar.componentFor(modelData) : null
                    visible: active && (item === null || widgetShown)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: isMprisWidget
                    Layout.minimumWidth: isMprisWidget ? 60 : contentWidth
                    Layout.preferredWidth: isMprisWidget
                        ? Math.min(contentWidth, rightSection.mprisMaxWidth)
                        : contentWidth
                    Layout.maximumWidth: isMprisWidget ? rightSection.mprisMaxWidth : contentWidth
                    Layout.preferredHeight: contentHeight
                    onLoaded: if (modelData === "weather") bar.weatherWidget = item
                    onItemChanged: if (modelData === "weather") bar.weatherWidget = item
                }
            }

            Loader {
                id: utilityLoader
                active: true
                readonly property real contentWidth: item ? item.implicitWidth : 0
                readonly property real contentHeight: item ? item.implicitHeight : 0
                sourceComponent: bar.utilityComp
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: contentWidth
                Layout.preferredHeight: contentHeight
            }
        }
    }
}
