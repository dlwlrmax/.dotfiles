import QtQuick

// Compact solid count pill for the bar (style 01).
Rectangle {
    id: badge

    property Theme theme: ThemeStore
    property string text: ""
    property color clr: theme.red
    property color textColor: theme.crust

    implicitWidth: Math.max(15, label.implicitWidth + 8)
    implicitHeight: 15
    radius: 7.5
    color: clr

    Text {
        id: label
        anchors.centerIn: parent
        text: badge.text
        color: badge.textColor
        font.pixelSize: 10
        font.weight: Font.Bold
        font.family: badge.theme.font
        font.features: { "tnum": 1 }
    }
}
