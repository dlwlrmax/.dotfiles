import QtQuick
import qs.common

// Small flat action button used by optional bar shortcuts (launcher, clipboard,
// power menu). Same glyph size/baseline as the other right-island widgets.
Item {
    id: root
    property Theme theme: ThemeStore
    property string glyph: ""
    property string tip: ""
    property color tint: theme.subtext0
    signal clicked()

    implicitWidth: 22
    implicitHeight: 22

    Rectangle {
        anchors.centerIn: parent
        width: 26
        height: 26
        radius: theme.radiusLg
        color: hover.hovered ? Qt.alpha(theme.surface0, 0.7) : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    Text {
        anchors.centerIn: parent
        text: root.glyph
        color: hover.hovered ? root.theme.text : root.tint
        font.pixelSize: root.theme.fontSize + 5
        font.family: root.theme.font
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: hover.hovered
        text: root.tip
    }
}
