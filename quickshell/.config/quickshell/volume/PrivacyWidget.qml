import QtQuick
import QtQuick.Layouts
import qs.common

// Contextual privacy indicator: only takes space while the microphone is muted /
// captured or the camera is in use. Click toggles the microphone.
Item {
    id: root
    property Theme theme: ThemeStore
    property var dataSource: null
    readonly property bool micMuted: dataSource ? dataSource.micMuted : false
    readonly property bool micInUse: dataSource ? dataSource.micInUse : false
    readonly property bool cameraInUse: dataSource ? dataSource.cameraInUse : false
    readonly property bool showMic: micMuted || micInUse
    readonly property bool active: showMic || cameraInUse
    readonly property bool shown: active

    visible: active
    implicitWidth: active ? row.implicitWidth : 0
    implicitHeight: 22

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 4

        Text {
            visible: root.showMic
            text: root.micMuted ? "\udb80\udf6d" : "\udb80\udf6c"   // nf-md-microphone_off / microphone
            color: root.micMuted ? root.theme.red : root.theme.peach
            font.pixelSize: root.theme.fontSize + 5
            font.family: root.theme.font
            Layout.alignment: Qt.AlignVCenter
        }

        Text {
            visible: root.cameraInUse
            text: "\uf030"   // nf-fa-camera
            color: root.theme.red
            font.pixelSize: root.theme.fontSize + 5
            font.family: root.theme.font
            Layout.alignment: Qt.AlignVCenter
        }
    }

    HoverHandler { id: hover }

    MouseArea {
        anchors.fill: parent
        enabled: root.showMic
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.dataSource) root.dataSource.toggleMic()
    }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: hover.hovered && root.active
        text: {
            var lines = []
            if (root.micMuted) lines.push("Microphone: muted (click to unmute)")
            else if (root.micInUse) lines.push("Microphone: in use (click to mute)")
            if (root.cameraInUse) lines.push("Camera: in use")
            return lines.join("\n")
        }
    }
}
