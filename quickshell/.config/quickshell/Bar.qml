import Quickshell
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
import qs.kdeconnect
import qs.battery
import qs.controls
import qs.idleinhibitor
import qs.systemtray
import qs.notification

// Style 01 "Bến": three floating islands (workspaces + title / clock / utilities).
// Widgets are flat inside the right island — no per-widget capsule rectangles.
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
    // On-bar widget reorder (drag the little grip that appears at the top of a
    // hovered right-island widget).
    property string dragKey: ""
    property string dropKey: ""
    property bool dropAfter: false
    property real dropX: 0
    // CPU/RAM/net stats only on the primary screen; secondary bars stay quiet.
    property bool showStats: true
    // Compact (<1400): tray moves into the centre island, media loses its %,
    // CPU loses sparkline/meters. Narrow (<1200, 1080 portrait): tray moves to
    // the left island, title becomes icon-only, media shows % only, CPU % only,
    // net arrows only.
    readonly property bool compact: width < 1400
    readonly property bool narrow: width < 1200

    readonly property int leftCap: narrow ? 344 : compact ? 360 : 424
    readonly property int rightCap: narrow ? 440 : compact ? 552 : 858
    readonly property int islandGap: narrow ? 10 : compact ? 4 : 16
    readonly property int leftSpacing: narrow ? 4 : compact ? 6 : 8
    readonly property int rightSpacing: narrow ? 4 : compact ? 5 : 8
    readonly property int centerPad: narrow ? 10 : compact ? 14 : 24

    // Window-space x of an item's centre (bars span the full screen width),
    // used to anchor panels under the widget that opened them.
    function centerOf(item) {
        return item.mapToItem(null, item.width / 2, 0).x
    }

    // Plain tray widget (no capsule). Loaded either on the right (wide), left
    // of the clock (compact) or in the left island (narrow); one active at a time.
    property Component trayComp: Component {
        SystemTray {
            id: trayWidget
            theme: bar.theme
            onToggleOverflow: bar.togglePanel("tray", bar.centerOf(trayWidget))
        }
    }

    function shouldLoad(key) {
        if (key === "stats") return bar.showStats
        if (key === "tray") return !bar.compact && Prefs.show("tray")
        return Prefs.show(key)
    }

    // Visibility known outside widget-owned data (used only to place hairlines
    // and decide whether a separator exists between visible groups).
    function keyVisible(key) {
        if (key === "stats") return bar.showStats
        if (key === "tray") return !bar.compact && Prefs.show("tray")
        if (!Prefs.show(key)) return false
        if (key === "mpris") return MediaInfo.active !== null
        if (key === "battery") return bar.batteryDataSource ? !!bar.batteryDataSource.attention : false
        if (key === "privacy") return bar.privacyActive()
        return true
    }

    function privacyActive() {
        var v = bar.volumeDataSource
        return !!v && (v.micMuted || v.micInUse || v.cameraInUse)
    }

    function startWidgetDrag(key) {
        dragKey = key
        dropKey = ""
        dropAfter = false
        dropX = 0
    }

    function updateWidgetDrag(x) {
        if (dragKey === "") return
        var target = ""
        var after = false
        var targetItem = null
        for (var i = 0; i < rightSection.children.length; i++) {
            var c = rightSection.children[i]
            if (!c.isWidgetSlot || !c.visible || c.key === dragKey) continue
            if (x < c.x + c.width / 2) {
                target = c.key; after = false; targetItem = c
                break
            }
            target = c.key; after = true; targetItem = c
        }
        dropKey = target
        dropAfter = after
        dropX = targetItem ? targetItem.x + (after ? targetItem.width : 0) : 0
    }

    function finishWidgetDrag() {
        var from = dragKey
        var to = dropKey
        var after = dropAfter
        dragKey = ""; dropKey = ""; dropAfter = false; dropX = 0
        if (from !== "" && to !== "") Prefs.reorderBarWidget(from, to, after)
    }

    function cancelWidgetDrag() {
        dragKey = ""; dropKey = ""; dropAfter = false; dropX = 0
    }

    // Group boundaries used to place hairlines between visible right widgets.
    readonly property var rightGroups: ({
        mpris: "media", stats: "stats",
        weather: "status", todo: "status", zalo: "status",
        volume: "power", phone: "power", battery: "power", idle: "power",
        launcher: "quick", clipboard: "quick", power: "quick",
        privacy: "privacy",
        tray: "tray"
    })

    // True when `key` is visible and the previous visible widget belongs to a
    // different group. Bindings on this stay out of the Repeater model so media
    // / battery / pref changes never rebuild the right-side delegates.
    function needsSeparatorBefore(key) {
        var keys = bar.orderedKeys
        var prevGroup = ""
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            if (k === "controls") continue
            if (!bar.keyVisible(k)) continue
            var group = bar.rightGroups[k] || k
            if (k === key) return prevGroup !== "" && prevGroup !== group
            prevGroup = group
        }
        return false
    }

    readonly property bool rightHasItems: {
        for (var i = 0; i < orderedKeys.length; i++) {
            var k = orderedKeys[i]
            if (k !== "controls" && keyVisible(k)) return true
        }
        return false
    }

    // Available width on either side of the centred clock island.
    readonly property real sideAvailable: Math.max(0,
        width / 2 - centerIsland.width / 2 - islandGap)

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
        case "tray": return trayComp
        case "launcher": return launcherComp
        case "clipboard": return clipboardComp
        case "power": return powerComp
        case "privacy": return privacyComp
        }
        return null
    }

    property Component separatorComp: Component {
        Item {
            id: sepWrap
            readonly property bool shown: true
            implicitWidth: 1
            implicitHeight: bar.compact ? 14 : 16
            width: parent ? parent.width : implicitWidth
            Separator {
                anchors.centerIn: parent
                theme: bar.theme
                implicitHeight: bar.compact ? 14 : 16
            }
        }
    }

    property Component mprisComp: Component {
        Item {
            id: mprisWrap
            readonly property bool shown: mprisWidget.currentPlayer !== null
            implicitWidth: mprisWidget.implicitWidth
            implicitHeight: mprisWidget.implicitHeight
            width: parent ? parent.width : implicitWidth

            Mpris {
                id: mprisWidget
                anchors.fill: parent
                theme: bar.theme
                compact: bar.compact
                narrow: bar.narrow
                onTogglePanel: centerX => bar.togglePanel("mpris", centerX)
            }
        }
    }

    property Component statsComp: Component {
        RowLayout {
            readonly property bool shown: true
            spacing: bar.narrow ? 7 : bar.compact ? 9 : 10

            Cpu {
                theme: bar.theme
                compact: bar.compact
                dataSource: bar.cpuDataSource
                Layout.alignment: Qt.AlignVCenter
                onTogglePanel: bar.togglePanel("sysUsage", bar.centerOf(this))
            }

            Separator {
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
            }

            NetSpeed {
                theme: bar.theme
                narrow: bar.narrow
                dataSource: bar.netDataSource
                Layout.alignment: Qt.AlignVCenter
                onTogglePanel: bar.togglePanel("net", bar.centerOf(this))
            }
        }
    }

    property Component weatherComp: Component {
        Weather {
            id: weatherItem
            readonly property bool shown: true
            theme: bar.theme
            dataSource: bar.weatherDataSource
            onTogglePanel: bar.togglePanel("weather", bar.centerOf(weatherItem))
        }
    }

    property Component todoComp: Component {
        Todo {
            id: todoItem
            readonly property bool shown: true
            theme: bar.theme
            dataSource: bar.todoDataSource
            onTogglePanel: {
                ShellState.todoFocusKey = 0
                bar.togglePanel("todo", bar.centerOf(todoItem))
            }
        }
    }

    property Component zaloComp: Component {
        ZaloTriage {
            id: zaloItem
            readonly property bool shown: true
            theme: bar.theme
            dataSource: bar.zaloDataSource
        }
    }

    property Component volumeComp: Component {
        Volume {
            id: volumeItem
            readonly property bool shown: true
            theme: bar.theme
            dataSource: bar.volumeDataSource
            onTogglePanel: bar.togglePanel("volume", bar.centerOf(volumeItem))
        }
    }

    property Component phoneComp: Component {
        KDEConnect {
            id: kdeItem
            readonly property bool shown: true
            theme: bar.theme
            dataSource: bar.kdeDataSource
            onTogglePanel: centerX => bar.togglePanel("kde", centerX)
        }
    }

    property Component batteryComp: Component {
        Battery {
            id: batteryItem
            readonly property bool shown: !!dev
            theme: bar.theme
            dataSource: bar.batteryDataSource
            onTogglePanel: centerX => bar.togglePanel("battery", centerX)
        }
    }

    property Component idleComp: Component {
        IdleInhibitorWidget {
            readonly property bool shown: true
            theme: bar.theme
        }
    }

    property Component controlsComp: Component {
        ControlsWidget {
            id: controlsItem
            readonly property bool shown: true
            issueCount: bar.healthDataSource ? bar.healthDataSource.count : 0
            hasErrors: !!bar.healthDataSource && bar.healthDataSource.hasErrors
            theme: bar.theme
            onTogglePanel: bar.togglePanel("settings", bar.centerOf(controlsItem))
        }
    }

    property Component launcherComp: Component {
        BarAction {
            id: launcherAction
            readonly property bool shown: true
            theme: bar.theme
            glyph: "\uf002"   // nf-fa-search
            tip: "Launcher"
            onClicked: {
                ShellState.launcherSeed = ""
                bar.togglePanel("launcher", bar.centerOf(launcherAction))
            }
        }
    }

    property Component clipboardComp: Component {
        BarAction {
            id: clipboardAction
            readonly property bool shown: true
            theme: bar.theme
            glyph: "\uf0c5"   // nf-fa-clipboard
            tip: "Clipboard history"
            onClicked: bar.togglePanel("clipboard", bar.centerOf(clipboardAction))
        }
    }

    property Component powerComp: Component {
        BarAction {
            id: powerAction
            readonly property bool shown: true
            theme: bar.theme
            glyph: "\uf011"   // nf-fa-power_off
            tip: "Power menu"
            onClicked: bar.togglePanel("power", bar.centerOf(powerAction))
        }
    }

    property Component privacyComp: Component {
        PrivacyWidget {
            id: privacyWidget
            theme: bar.theme
            dataSource: bar.volumeDataSource
        }
    }

    // Non-configurable status indicators stay at the end of the right island.
    property Component utilityComp: Component {
        RowLayout {
            readonly property bool shown: true
            spacing: 4

            Text {
                id: gamingIndicator
                visible: ShellState.gamingMonitor !== ""
                text: "\uf11b"   // nf-fa-gamepad
                color: bar.theme.peach
                font.pixelSize: bar.theme.fontSize + 5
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

    // ── Left island: workspaces + window title (+ tray on narrow) ──────────
    Rectangle {
        id: leftIsland
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: theme.barIslandHeight
        width: Math.min(leftRow.implicitWidth + 24,
            bar.narrow ? bar.sideAvailable : bar.leftCap)
        radius: theme.barIslandRadius
        color: theme.islandColor
        border.width: 1
        border.color: theme.islandBorder
        clip: true

        RowLayout {
            id: leftRow
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: bar.leftSpacing

            Workspaces {
                id: workspaces
                monitor: bar.monitor
                compact: bar.compact
                theme: bar.theme
                Layout.alignment: Qt.AlignVCenter
            }

            Separator {
                theme: bar.theme
                implicitHeight: bar.compact ? 14 : 16
                Layout.alignment: Qt.AlignVCenter
            }

            WindowTitle {
                id: windowTitle
                theme: bar.theme
                iconOnly: bar.narrow
                maxTextWidth: bar.narrow ? 0 : Math.max(0, bar.leftCap - 24
                    - workspaces.width - (2 * bar.leftSpacing + 1) - 21)
                Layout.alignment: Qt.AlignVCenter
                onClicked: {
                    var scr = bar.QsWindow.window && bar.QsWindow.window.screen
                        ? bar.QsWindow.window.screen.name : ""
                    ShellState.launcherSeed = Panels.isOpen("launcher", scr) ? "" : "@"
                    bar.togglePanel("launcher", bar.centerOf(windowTitle))
                }
            }

            Separator {
                visible: trayLeft.active
                theme: bar.theme
                implicitHeight: 14
                Layout.alignment: Qt.AlignVCenter
            }

            Loader {
                id: trayLeft
                active: bar.narrow && Prefs.show("tray")
                visible: active
                sourceComponent: bar.trayComp
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: item ? item.implicitWidth : 0
                Layout.preferredHeight: item ? item.implicitHeight : 0
            }
        }
    }

    // ── Centre island: clock (+ tray on compact, left of the clock) ────────
    Rectangle {
        id: centerIsland
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        height: theme.barIslandHeight
        width: centerRow.implicitWidth + 2 * bar.centerPad
        radius: theme.barIslandRadius
        color: theme.islandColor
        border.width: 1
        border.color: theme.islandBorder
        clip: true

        RowLayout {
            id: centerRow
            anchors.centerIn: parent
            spacing: bar.narrow ? 6 : 7

            Loader {
                id: trayCenter
                active: bar.compact && !bar.narrow && Prefs.show("tray")
                visible: active
                sourceComponent: bar.trayComp
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: item ? item.implicitWidth : 0
                Layout.preferredHeight: item ? item.implicitHeight : 0
            }

            Separator {
                visible: trayCenter.active
                theme: bar.theme
                implicitHeight: 15
                Layout.alignment: Qt.AlignVCenter
            }

            Clock {
                id: centerClock
                theme: bar.theme
                onTogglePanel: bar.togglePanel("calendar", bar.centerOf(centerClock))
            }
        }
    }

    // ── Right island: flat widgets, hairline separators, flexible cluster gaps ─
    Rectangle {
        id: rightIsland
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: theme.barIslandHeight
        width: bar.narrow
            ? Math.min(bar.rightCap, bar.sideAvailable, rightSection.implicitWidth + 24)
            : Math.min(bar.rightCap, bar.sideAvailable)
        radius: theme.barIslandRadius
        color: theme.islandColor
        border.width: 1
        border.color: theme.islandBorder
        clip: true

        RowLayout {
            id: rightSection
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: bar.rightSpacing

            Repeater {
                model: bar.orderedKeys

                Item {
                    id: rightSlot
                    required property string modelData
                    readonly property string key: modelData
                    readonly property bool isControls: key === "controls"
                    readonly property bool isMprisWidget: !isControls && key === "mpris"
                    readonly property bool wanted: !isControls && bar.keyVisible(key)
                    readonly property bool showSep: wanted && bar.needsSeparatorBefore(key)
                    readonly property real sepSpace: showSep ? 1 + bar.rightSpacing : 0
                    readonly property real contentWidth: widgetLoader.item ? widgetLoader.item.implicitWidth : 0
                    readonly property real contentHeight: widgetLoader.item ? widgetLoader.item.implicitHeight : 0

                    readonly property bool isWidgetSlot: true

                    visible: wanted
                    implicitWidth: sepSpace + contentWidth
                    implicitHeight: Math.max(contentHeight, showSep ? (bar.compact ? 14 : 16) : 0)

                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillHeight: true
                    Layout.fillWidth: isMprisWidget && !bar.narrow
                    Layout.minimumWidth: isMprisWidget && !bar.narrow ? sepSpace + 60 : implicitWidth
                    Layout.preferredWidth: isMprisWidget && !bar.narrow ? sepSpace + 180 : implicitWidth
                    Layout.maximumWidth: isMprisWidget && !bar.narrow ? 9999 : implicitWidth
                    Layout.preferredHeight: implicitHeight

                    HoverHandler { id: slotHover }

                    Separator {
                        visible: rightSlot.showSep
                        x: 0
                        anchors.verticalCenter: parent.verticalCenter
                        theme: bar.theme
                        implicitHeight: bar.compact ? 14 : 16
                    }

                    Loader {
                        id: widgetLoader
                        x: rightSlot.sepSpace
                        anchors.verticalCenter: parent.verticalCenter
                        active: rightSlot.wanted
                        sourceComponent: !rightSlot.wanted ? null
                            : rightSlot.isMprisWidget ? bar.mprisComp
                            : bar.componentFor(rightSlot.key)
                        visible: active && item !== null
                        width: rightSlot.isMprisWidget && !bar.narrow
                            ? Math.max(0, rightSlot.width - x)
                            : (item ? item.implicitWidth : 0)
                        height: item ? item.implicitHeight : 0

                        onLoaded: if (rightSlot.key === "weather") bar.weatherWidget = item
                        onItemChanged: if (rightSlot.key === "weather") bar.weatherWidget = item
                    }

                    // Tiny hover grip at the top edge: drag to reorder this widget.
                    Item {
                        id: dragGrip
                        visible: rightSlot.wanted && (slotHover.hovered || bar.dragKey === rightSlot.key)
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 0
                        width: 28
                        height: 7
                        z: 20

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: 1
                            width: 16
                            height: 3
                            radius: 1.5
                            color: bar.dragKey === rightSlot.key ? bar.theme.blue : bar.theme.overlay0
                            opacity: bar.dragKey === rightSlot.key ? 0.95 : 0.7
                        }

                        MouseArea {
                            id: gripMa
                            property bool dragStarted: false
                            property real pressX: 0
                            property real pressY: 0
                            anchors.fill: parent
                            cursorShape: Qt.SizeHorCursor
                            preventStealing: true
                            onPressed: mouse => {
                                mouse.accepted = true
                                pressX = mouse.x
                                pressY = mouse.y
                                dragStarted = false
                            }
                            onPositionChanged: mouse => {
                                if (!pressed) return
                                if (!dragStarted) {
                                    if (Math.abs(mouse.x - pressX) <= 3
                                        && Math.abs(mouse.y - pressY) <= 3) return
                                    dragStarted = true
                                    bar.startWidgetDrag(rightSlot.key)
                                }
                                bar.updateWidgetDrag(gripMa.mapToItem(rightSection, mouse.x, 0).x)
                            }
                            onReleased: {
                                if (dragStarted) bar.finishWidgetDrag()
                                dragStarted = false
                            }
                            onCanceled: {
                                dragStarted = false
                                bar.cancelWidgetDrag()
                            }
                        }
                    }
                }
            }

            Separator {
                visible: bar.rightHasItems
                theme: bar.theme
                implicitHeight: bar.compact ? 14 : 16
                Layout.alignment: Qt.AlignVCenter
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

            Separator {
                visible: controlsLoader.active
                theme: bar.theme
                implicitHeight: bar.compact ? 14 : 16
                Layout.alignment: Qt.AlignVCenter
            }

            // Settings is pinned to the outer (right) edge.
            Loader {
                id: controlsLoader
                active: Prefs.show("controls")
                visible: active
                readonly property real contentWidth: item ? item.implicitWidth : 0
                readonly property real contentHeight: item ? item.implicitHeight : 0
                sourceComponent: bar.controlsComp
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredWidth: contentWidth
                Layout.preferredHeight: contentHeight
            }
        }

        Rectangle {
            visible: bar.dragKey !== "" && bar.dropKey !== ""
            x: rightSection.x + bar.dropX
            y: (rightIsland.height - height) / 2
            width: 2
            height: 22
            radius: 1
            color: bar.theme.blue
            z: 30
        }
    }
}