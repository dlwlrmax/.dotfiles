import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.common

Item {
    id: root
    property Theme theme: ThemeStore
    property var dataSource: null
    // Portrait/narrow bar: arrows only, values stay in the tooltip.
    property bool narrow: false
    property string dlText: dataSource ? dataSource.dlText : "--"
    property string ulText: dataSource ? dataSource.ulText : "--"
    readonly property bool connected: dataSource ? dataSource.connected : false
    // A direction is tinted once it moves more than theme.netActiveBps.
    readonly property bool dlActive: connected && dataSource.dlBps > theme.netActiveBps
    readonly property bool ulActive: connected && dataSource.ulBps > theme.netActiveBps
    signal togglePanel()

    readonly property color dlClr: !connected ? theme.subtext0 : dlActive ? theme.blue : Qt.alpha(theme.blue, 0.72)
    readonly property color ulClr: !connected ? theme.subtext0 : ulActive ? theme.peach : Qt.alpha(theme.peach, 0.72)

    // Width only ever grows, so the bar doesn't jitter as "9.9K" becomes "10.0K".
    property int widest: 50
    readonly property int iconW: 10
    readonly property int wanted: iconW + 3 + Math.max(dlVal.implicitWidth, ulVal.implicitWidth)
    onWantedChanged: if (wanted > widest) widest = wanted

    // Hard containment: layout squeeze must never paint over neighbors.
    clip: true
    implicitWidth: root.narrow ? narrowRow.implicitWidth : Math.max(root.widest, col.implicitWidth)
    implicitHeight: root.narrow ? narrowRow.implicitHeight : col.implicitHeight

    Column {
        id: col
        visible: !root.narrow
        spacing: 0
        width: root.widest
        opacity: root.connected ? 1 : 0.5

        Row {
            spacing: 3
            width: parent.width

            Text {
                text: ""
                color: root.dlClr
                font.pixelSize: root.theme.fontSize - 2
                font.family: root.theme.font
                font.weight: Font.DemiBold
                width: root.iconW
                y: 0.25
            }

            Text {
                id: dlVal
                text: root.dlText
                color: root.dlActive ? root.theme.blue : root.theme.text
                font.pixelSize: root.theme.fontSize - 2
                font.family: root.theme.font
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                horizontalAlignment: Text.AlignRight
                width: root.widest - root.iconW - 3
            }
        }

        Row {
            spacing: 3
            width: parent.width

            Text {
                text: ""
                color: root.ulClr
                font.pixelSize: root.theme.fontSize - 2
                font.family: root.theme.font
                font.weight: Font.DemiBold
                width: root.iconW
                y: 0.25
            }

            Text {
                id: ulVal
                text: root.ulText
                color: root.ulActive ? root.theme.peach : root.theme.text
                font.pixelSize: root.theme.fontSize - 2
                font.family: root.theme.font
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                horizontalAlignment: Text.AlignRight
                width: root.widest - root.iconW - 3
            }
        }
    }

    Row {
        id: narrowRow
        visible: root.narrow
        spacing: 1
        opacity: root.connected ? 1 : 0.5

        Text {
            text: ""
            color: root.dlClr
            font.pixelSize: root.theme.fontSize - 2
            font.family: root.theme.font
            font.weight: Font.DemiBold
        }
        Text {
            text: ""
            color: root.ulClr
            font.pixelSize: root.theme.fontSize - 2
            font.family: root.theme.font
            font.weight: Font.DemiBold
        }
    }

    // ── Hover tooltip: interface, IP and DNS (fetched on demand, not polled) ──
    property string tipIface: ""
    property var tipIps: []
    property var tipDns: []

    readonly property string tipText: {
        if (!connected) return "Offline"
        var lines = []
        if (tipIface) lines.push(tipIface + (tipIps.length ? " · " + tipIps.join(", ") : ""))
        lines.push(" " + dlText + "/s    " + ulText + "/s")
        if (tipDns.length) lines.push("DNS " + tipDns.join(", "))
        return lines.join("\n")
    }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: ma.containsMouse
        text: root.tipText
    }

    Process {
        id: tipProc
        command: [root.theme.scriptDir + "/net-panel.sh", "info"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var data = JSON.parse(this.text.trim())
                    root.tipIface = data.iface || ""
                    root.tipIps = data.ips || []
                    root.tipDns = data.dns_servers || []
                } catch (e) {
                    // keep the previous tooltip contents
                }
            }
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: if (containsMouse && !tipProc.running) tipProc.running = true
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                root.togglePanel()
            }
        }
    }
}
