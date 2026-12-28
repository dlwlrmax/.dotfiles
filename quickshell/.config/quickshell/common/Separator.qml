import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    property Theme theme: ThemeStore

    color: theme.hairline
    width: 1
    implicitHeight: 16
    Layout.alignment: Qt.AlignVCenter
}
