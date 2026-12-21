import QtQuick
import QtQuick.Layouts
import qs.common

// Style B settings card: dark translucent surface, normal-case title and
// subtitle, optional header actions, and a body supplied as the default property.
Rectangle {
    id: root

    property Theme theme: ThemeStore
    property string title: ""
    property string note: ""
    property alias actions: actionRow.data
    default property alias content: body.data

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + 26
    radius: theme.radiusXl
    color: Qt.alpha(theme.surface0, 0.36)
    border.width: 1
    border.color: Qt.alpha(theme.text, 0.075)

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.leftMargin: 15
        anchors.rightMargin: 15
        anchors.topMargin: 13
        anchors.bottomMargin: 13
        spacing: header.visible ? 10 : 0

        RowLayout {
            id: header
            visible: root.title !== "" || root.note !== "" || actionRow.children.length > 0
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    visible: root.title !== ""
                    Layout.fillWidth: true
                    text: root.title
                    color: root.theme.text
                    font.pixelSize: root.theme.fontSize
                    font.bold: true
                    font.family: root.theme.fontUi
                    elide: Text.ElideRight
                }

                Text {
                    visible: root.note !== ""
                    Layout.fillWidth: true
                    text: root.note
                    color: root.theme.overlay2
                    font.pixelSize: root.theme.fontSizeMin - 1
                    font.family: root.theme.fontUi
                    wrapMode: Text.WordWrap
                }
            }

            RowLayout {
                id: actionRow
                Layout.alignment: Qt.AlignVCenter
                spacing: 6
            }
        }

        ColumnLayout {
            id: body
            Layout.fillWidth: true
            spacing: 8
        }
    }
}
