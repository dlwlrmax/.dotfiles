import Quickshell
import QtQuick
import QtQuick.Layouts
import qs.common

// Bar widget: bug glyph + number of Zalo Triage tickets waiting for a check.
// Red while there are bugs; click opens/focuses the review app, right-click refreshes.
Item {
    id: root
    property Theme theme: ThemeStore
    property var dataSource: null
    readonly property string openScript: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
        + "/quickshell/scripts/zalo-triage-open.sh"

    readonly property int bugs: dataSource ? dataSource.bug : 0
    readonly property bool connected: dataSource ? dataSource.ok : false
    readonly property bool hasData: dataSource ? dataSource.hasData : false
    readonly property color tone: !root.connected ? root.theme.overlay0
        : root.bugs > 0 ? root.theme.red : root.theme.text

    clip: true
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        spacing: 4

        Text {
            text: Glyphs.bug
            color: root.tone
            font.pixelSize: root.theme.fontSize + 5
            font.family: root.theme.font
            Layout.alignment: Qt.AlignVCenter
        }

        BarBadge {
            theme: root.theme
            text: root.hasData ? String(root.bugs) : "?"
            clr: root.connected && root.bugs > 0 ? root.theme.red : root.theme.overlay0
            textColor: root.connected && root.bugs > 0 ? root.theme.crust : root.theme.text
            Layout.alignment: Qt.AlignVCenter
        }
    }

    BarTooltip {
        target: root
        theme: root.theme
        hovered: ma.containsMouse
        text: {
            if (!root.dataSource) return "Zalo Triage chưa sẵn sàng"
            if (!root.hasData) {
                return root.connected ? "Đang tải Zalo Triage…"
                    : "Không đọc được Zalo Triage" + (root.dataSource.error ? "\n" + root.dataSource.error : "")
            }
            var lines = [
                root.bugs + " bug cần check",
                root.dataSource.unclear + " cần xem · " + root.dataSource.pending + " chưa phân tích"
            ]
            if (!root.connected && root.dataSource.error)
                lines.push("Lỗi cập nhật: " + root.dataSource.error)
            lines.push("Click: mở Zalo Triage · Chuột phải: làm mới")
            return lines.join("\n")
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton)
                Quickshell.execDetached([root.openScript])
            else if (mouse.button === Qt.RightButton && root.dataSource)
                root.dataSource.refresh()
        }
    }
}
