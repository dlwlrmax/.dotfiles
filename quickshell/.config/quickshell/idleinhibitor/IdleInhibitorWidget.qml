import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.common

MouseArea {
    id: root
    property Theme theme: ThemeStore
    implicitWidth: icon.implicitWidth
    implicitHeight: 22
    Layout.alignment: Qt.AlignVCenter
    cursorShape: Qt.PointingHandCursor
    hoverEnabled: true

    Text {
        id: icon
        anchors.centerIn: parent
        text: ShellState.idleInhibit ? "󰈈" : ""
        font.family: root.theme.font
        font.pixelSize: root.theme.fontSize + 5
        color: ShellState.idleInhibit ? root.theme.green : root.theme.overlay0
    }

    onClicked: {
        tip.suppressed = true
        ShellState.idleInhibit = !ShellState.idleInhibit
    }

    BarTooltip {
        id: tip
        target: root
        theme: root.theme
        hovered: root.containsMouse
        delay: 800

        Text {
            text: ShellState.idleInhibit ? "Idle inhibitor on" : "Idle inhibitor off"
            color: ShellState.idleInhibit ? root.theme.green : root.theme.text
            font.pixelSize: root.theme.fontSize - 1
            font.weight: Font.Medium
            font.family: root.theme.font
        }
        Text {
            text: ShellState.idleInhibit ? "Screen won't lock or sleep" : "Screen locks and sleeps normally"
            color: root.theme.subtext0
            font.pixelSize: root.theme.fontSize - 2
            font.family: root.theme.font
        }
    }
}
