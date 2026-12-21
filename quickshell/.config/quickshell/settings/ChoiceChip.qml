import QtQuick
import QtQuick.Layouts
import qs.common

// Style B selectable pill / button: compact rounded rectangle, accent fill
// when selected, quiet dark outline otherwise.
Rectangle {
    id: root

    property Theme theme: ThemeStore
    property string text: ""
    property string glyph: ""
    property bool selected: false
    property bool clickable: true
    property color accent: theme.highlight
    signal clicked()

    implicitWidth: row.implicitWidth + 22
    implicitHeight: 30
    radius: theme.radiusLg
    opacity: enabled ? 1 : 0.42
    color: selected ? accent
         : clickable && ma.containsMouse ? Qt.alpha(theme.surface0, 0.68)
         : Qt.alpha(theme.crust, 0.28)
    border.width: 1
    border.color: selected ? accent
                : clickable && ma.containsMouse ? Qt.alpha(theme.text, 0.2)
                : Qt.alpha(theme.text, 0.11)
    scale: clickable && ma.pressed ? 0.96 : 1
    Behavior on color { ColorAnimation { duration: 110 } }
    Behavior on border.color { ColorAnimation { duration: 110 } }
    Behavior on scale {
        SpringAnimation {
            spring: root.theme.springPress
            damping: root.theme.dampingPress
            epsilon: root.theme.epsilonPress
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 5

        Text {
            visible: root.glyph !== ""
            text: root.glyph
            color: root.selected ? root.theme.base : root.theme.subtext0
            font.pixelSize: root.theme.fontSize - 1
            font.family: root.theme.font
        }

        Text {
            text: root.text
            color: root.selected ? root.theme.base : root.theme.subtext1
            font.pixelSize: root.theme.fontSize - 1
            font.bold: root.selected
            font.family: root.theme.fontUi
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        enabled: root.enabled && root.clickable
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
