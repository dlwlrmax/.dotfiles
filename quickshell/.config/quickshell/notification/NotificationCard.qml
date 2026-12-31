import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import "Highlight.js" as Hl
import "Group.js" as Grp
import "Ledger.js" as Ledger
import "Otp.js" as Otp

// Style 02 "Sổ": flat ledger row. Mono time + app tile in the left gutter,
// hairline below, no box or shadow.
Rectangle {
    id: root
    property Theme theme: ThemeStore
    property var notifData: ({})
    property var notifTimes: ({})
    property bool read: false
    property bool unread: false
    // Notifications merged into this card (panel runs); shows a badge above 1.
    property int count: 1
    // Long bodies show 4 lines until expanded ("Show more").
    property bool bodyExpanded: false
    // Folded search needle from the panel; matches render highlighted.
    property string highlight: ""
    property var onDismissRequest: null
    property var onMarkRead: null
    readonly property string otpCode: Otp.extractFromNotification(notifData)
    property bool _otpCopied: false
    readonly property string appName: (notifData && notifData.appName) || "Unknown"
    readonly property color accentColor: {
        var key = Ledger.accentKey(root.appName, notifData ? notifData.urgency : 1)
        return key === "red" ? theme.red : key === "teal" ? theme.teal : theme.blue
    }
    color: "transparent"
    radius: 0
    border.width: 0
    opacity: root.read ? 0.55 : 1.0
    // implicitHeight so parent layouts follow size changes (see NotificationPopupCard).
    implicitHeight: Math.max(64, content.implicitHeight + 22)

    function getNotifTime(id) {
        var t = notifTimes[id]
        if (t) return t
        if (notifData && notifData.timestamp) return notifData.timestamp
        return 0
    }

    function actionLabel(action) {
        action = action || {}
        var t = action.text
        if (t && t.indexOf(":") > 0)
            return t.substring(t.indexOf(":") + 1)
        return t || action.identifier || ""
    }

    // Click anywhere on the row (outside × and action links) to mark it read.
    MouseArea {
        anchors.fill: parent
        z: -1
        cursorShape: root.onMarkRead ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (root.onMarkRead) root.onMarkRead()
        }
    }

    // Left gutter: time, tile, unread marker.
    Rectangle {
        x: 7
        y: 15
        width: 4
        height: 4
        radius: 2
        color: root.accentColor
        visible: root.unread
    }
    Text {
        x: 16
        y: 12
        text: Ledger.stampLabel(root.getNotifTime(root.notifData && root.notifData.id))
        color: root.theme.subtext1
        font.pixelSize: 10
        font.weight: Font.Medium
        font.family: root.theme.font
    }
    Rectangle {
        x: 16
        y: 28
        width: 16
        height: 16
        radius: root.theme.radiusSm
        color: root.accentColor
        Text {
            anchors.centerIn: parent
            text: root.appName.charAt(0).toUpperCase()
            color: root.theme.base
            font.pixelSize: 9
            font.weight: Font.Bold
            font.family: root.theme.fontUi
        }
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 64
        anchors.rightMargin: 14
        anchors.topMargin: 9
        spacing: 3

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                id: appNameText
                text: Hl.mark(Sanitize.escapePlain(root.appName), root.highlight, theme.yellow)
                textFormat: Text.StyledText
                color: root.theme.text
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.family: theme.fontUi
                Layout.fillWidth: true
                elide: Text.ElideRight

                MouseArea {
                    id: appNameHover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }

                BarTooltip {
                    target: appNameText
                    theme: root.theme
                    hovered: appNameHover.containsMouse && appNameText.truncated
                    delay: 500
                    text: root.appName
                }
            }

            Text {
                visible: root.count > 1
                text: "×" + root.count
                color: root.accentColor
                font.pixelSize: 10
                font.weight: Font.Medium
                font.family: root.theme.font
            }

            Text {
                text: Glyphs.close
                color: root.theme.subtext0
                font.pixelSize: 12
                font.family: root.theme.font

                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.onDismissRequest) root.onDismissRequest()
                        else if (notifData && notifData.dismiss) notifData.dismiss()
                    }
                }
            }
        }

        Text {
            id: summaryText
            text: Hl.mark(Sanitize.escapePlain(notifData && notifData.summary || ""), root.highlight, theme.yellow)
            color: root.theme.subtext0
            font.pixelSize: 10
            font.family: root.theme.fontUi
            Layout.fillWidth: true
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            visible: !!(notifData && notifData.summary) && notifData.summary.length > 0
            textFormat: Text.StyledText
        }

        // Capped to 4 lines unless expanded; short bodies are unaffected.
        NotifBody {
            id: bodyText
            theme: root.theme
            body: notifData && notifData.body || ""
            notif: notifData
            highlight: root.highlight
            Layout.fillWidth: true
            bodyList: notifData && notifData.bodyList || null
            newestFirst: !!notifData && !notifData.merged && Grp.flips(notifData)
            maxLines: root.bodyExpanded ? 0 : 4
            visible: !!(notifData && notifData.body) && notifData.body.length > 0
            color: root.theme.text
            textSize: 11
            lineHeightPx: 15.5
            paragraphSpacing: 4
        }

        Text {
            visible: bodyText.visible && (bodyText.truncated || root.bodyExpanded)
            text: root.bodyExpanded ? "Show less" : "Show more"
            color: root.accentColor
            font.pixelSize: 11
            font.weight: Font.Medium
            font.family: root.theme.fontUi
            font.underline: true

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: root.bodyExpanded = !root.bodyExpanded
            }
        }

        // One-click copy for OTP / verification codes.
        Text {
            id: otpLabel
            visible: root.otpCode !== ""
            text: root._otpCopied ? "Code copied ✓" : "Copy code " + root.otpCode
            color: root.accentColor
            font.pixelSize: 11
            font.weight: Font.Medium
            font.family: root.theme.fontUi
            font.underline: true

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Quickshell.execDetached(["wl-copy", "--", root.otpCode])
                    root._otpCopied = true
                    otpCopyTimer.restart()
                }
            }
        }
        Timer {
            id: otpCopyTimer
            interval: 1800
            onTriggered: root._otpCopied = false
        }

        // Action links
        Flow {
            id: actionFlow
            Layout.fillWidth: true
            Layout.topMargin: 1
            spacing: 16
            visible: !!(notifData && notifData.actions) && notifData.actions.length > 0

            Repeater {
                model: notifData && notifData.actions ? notifData.actions.length : 0

                delegate: Text {
                    required property int index
                    text: root.actionLabel(notifData && notifData.actions ? notifData.actions[index] : null)
                    color: root.accentColor
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    font.family: root.theme.fontUi
                    font.underline: true

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -3
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var action = notifData && notifData.actions ? notifData.actions[index] : null
                            if (action && action.invoke) action.invoke()
                        }
                    }
                }
            }
        }
    }

    // Hairline row divider, inset from the gutters.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: 14
        height: 1
        color: theme.surface0
    }
}
