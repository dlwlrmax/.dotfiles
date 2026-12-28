import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import "../common/CalendarLogic.js" as Cal

Item {
    property Theme theme: ThemeStore
    id: root
    signal togglePanel()
    implicitWidth: clockRow.implicitWidth
    implicitHeight: clockRow.implicitHeight

    readonly property var now: sysClock.date

    function dayShort(d) {
        return ["CN", "T2", "T3", "T4", "T5", "T6", "T7"][d.getDay()]
    }

    Row {
        id: clockRow
        anchors.centerIn: parent
        spacing: 6

        Text {
            id: timeText
            text: Qt.formatDateTime(root.now, "hh:mm")
            color: theme.text
            font.pixelSize: theme.fontSize
            font.family: theme.font
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: dateText
            text: root.dayShort(root.now) + " " + Qt.formatDateTime(root.now, "dd/MM")
            color: theme.subtext0
            font.pixelSize: theme.fontSize - 2
            font.family: theme.font
            font.weight: Font.Medium
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: clockMa.containsMouse
        text: Cal.tooltipText(Cal.keyOf(sysClock.date))
    }

    MouseArea {
        id: clockMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                root.togglePanel()
            }
        }
    }
}
