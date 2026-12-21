import QtQuick
import qs.common

// Small animated on/off switch used by the settings tabs.
Item {
    id: root

    property Theme theme: ThemeStore
    property bool checked: false
    property color accent: theme.highlight
    signal toggled(bool value)

    implicitWidth: 36
    implicitHeight: 20

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? Qt.alpha(root.accent, 0.9) : root.theme.surface1
        border.width: 1
        border.color: root.checked ? "transparent" : Qt.alpha(root.theme.text, 0.08)
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    Rectangle {
        width: 14
        height: 14
        radius: 7
        anchors.verticalCenter: parent.verticalCenter
        x: root.checked ? parent.width - width - 3 : 3
        color: root.checked ? root.theme.base : root.theme.subtext0
        Behavior on x {
            SpringAnimation {
                spring: root.theme.springPress
                damping: root.theme.dampingPress
                epsilon: root.theme.epsilonPress
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled(!root.checked)
    }
}
