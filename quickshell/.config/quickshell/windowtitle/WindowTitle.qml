import Quickshell
import Quickshell.Hyprland._Ipc
import QtQuick
import qs.common

Item {
    id: root
    property Theme theme: ThemeStore
    property bool iconOnly: false
    property real maxTextWidth: 220
    signal clicked()

    readonly property var tl: Hyprland.activeToplevel
    property string _activeAppId: tl?.wayland?.appId ?? tl?.class ?? ""
    readonly property string title: tl?.title ?? "Quickshell"

    implicitWidth: titleRow.implicitWidth
    implicitHeight: titleRow.implicitHeight
    clip: true

    Row {
        id: titleRow
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.iconOnly ? 0 : 6

        AppIcon {
            appId: root._activeAppId
            size: 15
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -1
        }

        Text {
            id: titleText
            visible: !root.iconOnly
            text: root.title
            width: visible ? Math.min(implicitWidth, Math.max(0, root.maxTextWidth)) : 0
            color: theme.subtext1
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.family: theme.fontUi
            elide: Text.ElideRight
            clip: true
            // Optical centering: Inter's x-height mass sits ~1px low against the
            // workspace pills / app icon at this size.
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -0.5
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: hover.hovered && root._activeAppId !== ""
        delay: 700
        text: root.title + "\n" + root._activeAppId
              + (root.tl?.workspace ? " \u00b7 workspace " + root.tl.workspace.name : "")
              + "\nClick: window list"
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
