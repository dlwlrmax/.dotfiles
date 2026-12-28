import Quickshell
import Quickshell.Hyprland._Ipc
import QtQuick
import qs.common

Row {
    id: root
    property Theme theme: ThemeStore
    property bool iconOnly: false
    property int maxTextWidth: 220
    spacing: root.iconOnly ? 0 : 6
    clip: true

    readonly property var tl: Hyprland.activeToplevel
    property string _activeAppId: tl?.wayland?.appId ?? tl?.class ?? ""
    readonly property string title: tl?.title ?? "Quickshell"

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
        width: visible ? Math.max(0, root.maxTextWidth) : 0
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

    HoverHandler { id: hover }

    // Full title and app id, only when the title is cut off or the app isn't obvious from it.
    BarTooltip {
        target: root
        theme: root.theme
        hovered: hover.hovered && root._activeAppId !== ""
        delay: 700
        text: root.title + "\n" + root._activeAppId
              + (root.tl?.workspace ? " \u00b7 workspace " + root.tl.workspace.name : "")
    }
}
