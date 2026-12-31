import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.common
import "Group.js" as Grp
import "Ledger.js" as Ledger
import "Otp.js" as Otp

// Style 02 "Sổ": ledger card. Left mono gutter (time, date, app tile) |
// 1px rule | content column; hairline bottom progress track.
Rectangle {
    id: root
    property Theme theme: ThemeStore
    property var groupData: ({})
    property var notifTimes: ({})
    // Long bodies show 5 lines until expanded ("Show more").
    property bool bodyExpanded: false
    property bool autoDismiss: !latest || latest.urgency !== 2
    property int dismissTimeoutMs: {
        if (latest && latest.expireTimeout > 0) return latest.expireTimeout
        return latest && latest.urgency === 0 ? 8000 : 10000
    }
    property bool _dismissing: false
    property bool _dismissed: false
    property bool _hoverPaused: false
    property real progressValue: 1.0
    property real _hoverElapsedBeforePause: 0
    readonly property var latest: groupData && groupData.latest ? groupData.latest : null
    // The whole run as one notification: every message, newest first.
    readonly property var view: groupData && groupData.messages && groupData.messages.length > 0
        ? Grp.mergedView(groupData.messages) : null
    readonly property string otpCode: Otp.extractFromNotification(root.view)
    property bool _otpCopied: false
    readonly property string appName: (root.groupData && root.groupData.appName) || "Unknown"
    readonly property var stamp: root.latest
        ? (root.notifTimes[root.latest.id] || root.latest.timestamp || 0) : 0
    readonly property color accentColor: {
        var key = Ledger.accentKey(root.appName, root.latest ? root.latest.urgency : 1)
        return key === "red" ? theme.red : key === "teal" ? theme.teal : theme.blue
    }
    signal dismissed()
    signal dismissRequested()
    // function(notifId, text) -> bool; set by the popup. false = notification is gone.
    property var replyHandler: null
    property bool _replyFailed: false

    color: theme.panelColor
    radius: theme.radiusXl
    border.color: theme.surface0
    border.width: 1
    clip: true
    // implicitHeight, not height: the popup's ColumnLayout (and the window sized from it)
    // only follows implicit sizes. With a plain height, a card that grows (newer, longer
    // message in the group, reply box) got cut off at its first size.
    implicitHeight: Math.max(92, cardLayout.implicitHeight + 20)

    function formatTime(unixEpoch) {
        if (!unixEpoch) return ""
        var d = new Date(unixEpoch * 1000)
        var pad = function(n) { return n < 10 ? "0" + n : n }
        return pad(d.getHours()) + ":" + pad(d.getMinutes())
    }

    function stopTimers() {
        dismissTimer.stop()
        hoverSafety.stop()
        progressAnim.stop()
    }

    function resetTimer() {
        if (_dismissed) return
        if (replyField.activeFocus) return   // typing: stay up; focus loss restarts it
        _dismissing = false
        progressValue = 1.0
        dismissTimer.stop()
        progressAnim.stop()
        if (autoDismiss && dismissTimeoutMs > 0) {
            dismissTimer.interval = dismissTimeoutMs
            progressAnim.restart()
            // Cursor on the card (new message arrived mid-hover): hold the fresh
            // countdown paused; leaving the card resumes it from full.
            if (hoverArea.containsMouse) {
                _hoverElapsedBeforePause = 0
                _hoverPaused = true
                hoverSafety.restart()
            } else {
                dismissTimer.start()
            }
        }
    }

    function fadeOut() {
        if (_dismissed) return
        stopTimers()
        fadeAnim.to = 0
        fadeAnim.start()
        slideSpring.to = -16
        slideSpring.restart()
    }

    function requestDismiss() {
        if (_dismissing || _dismissed) return
        _dismissing = true
        stopTimers()
        dismissRequested()
        fadeOut()
    }

    onGroupDataChanged: resetTimer()

    Timer {
        id: dismissTimer
        interval: root.dismissTimeoutMs
        repeat: false
        onTriggered: {
            if (root._dismissing || root._dismissed) return
            root._dismissing = true
            root.dismissRequested()
            root.fadeOut()
        }
    }

    NumberAnimation on progressValue {
        id: progressAnim
        from: 1.0
        to: 0.0
        duration: root.dismissTimeoutMs
        running: root.autoDismiss && root.dismissTimeoutMs > 0 && !root._dismissing
        paused: root._hoverPaused
    }

    Timer {
        id: hoverSafety
        interval: 30000
        onTriggered: {
            if (root._dismissed || root._dismissing) return
            if (!dismissTimer.running && root.autoDismiss
                    && !hoverArea.containsMouse) {
                root._hoverPaused = false
                dismissTimer.interval = Math.max(100, root.dismissTimeoutMs * root.progressValue)
                dismissTimer.start()
            }
        }
    }

    Component.onCompleted: resetTimer()

    NumberAnimation {
        target: root
        property: "opacity"
        from: 0
        to: 1
        duration: 150
        running: true
    }

    transform: Translate { id: slideTransform; y: -24 }
    SpringAnimation {
        id: slideSpring
        target: slideTransform
        property: "y"
        to: 0
        spring: root.theme.springMove
        damping: root.theme.dampingMove
        epsilon: root.theme.epsilonMove
        running: true
    }

    PropertyAnimation {
        id: fadeAnim
        target: root
        property: "opacity"
        duration: 200
        // Never destroy the Repeater delegate directly: that leaves a dangling
        // model row and Qt warns "indestructible object". Emit dismissed();
        // NotificationPopup removes the model row, which destroys the delegate.
        onFinished: {
            if (root._dismissed) return
            root._dismissed = true
            root.stopTimers()
            root.dismissed()
        }
    }

    // Left gutter: time, date, app tile; ruled off from content.
    Item {
        id: gutter
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 54

        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 1
            color: theme.surface0
        }

        Text {
            x: 13
            y: 11
            text: root.formatTime(root.stamp)
            color: root.theme.text
            font.pixelSize: 9
            font.weight: Font.Medium
            font.family: root.theme.font
        }
        Text {
            x: 13
            y: 27
            text: Ledger.stampDate(root.stamp)
            color: root.theme.overlay1
            font.pixelSize: 8
            font.family: root.theme.font
        }

        Rectangle {
            x: 16
            y: 46
            width: 20
            height: 20
            radius: root.theme.radiusSm
            color: root.accentColor
            Text {
                anchors.centerIn: parent
                text: root.appName.charAt(0).toUpperCase()
                color: root.theme.base
                font.pixelSize: 8
                font.weight: Font.Bold
                font.family: root.theme.fontUi
            }
        }

    }

    ColumnLayout {
        id: cardLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 68
        anchors.rightMargin: 24
        anchors.topMargin: 11
        spacing: 4

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: root.appName
                color: root.theme.text
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.family: root.theme.fontUi
                elide: Text.ElideRight
                Layout.maximumWidth: 220
            }
            Text {
                visible: (root.groupData.count || 0) > 1
                text: "×" + (root.groupData.count || 0)
                color: root.accentColor
                font.pixelSize: 8
                font.weight: Font.Medium
                font.family: root.theme.font
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Glyphs.close
                color: root.theme.subtext0
                font.pixelSize: 12
                font.family: root.theme.font
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.requestDismiss()
                }
            }
        }

        Text {
            // Full title; with no title the body below shows everything.
            text: root.view && root.view.summary ? Sanitize.formatBody(root.view.summary) : ""
            visible: text !== ""
            color: root.theme.subtext0
            font.pixelSize: 9
            font.family: root.theme.fontUi
            lineHeight: 13
            lineHeightMode: Text.FixedHeight
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            Layout.fillWidth: true
            textFormat: Text.StyledText
        }

        NotifBody {
            id: bodyText
            Layout.fillWidth: true
            visible: !!(root.view && root.view.body)
            // Capped to 5 lines (newest first for chats) until "Show more".
            maxLines: root.bodyExpanded ? 0 : 5
            theme: root.theme
            body: root.view ? root.view.body : ""
            bodyList: root.view && root.view.bodyList || null
            notif: root.latest
            newestFirst: !!root.view && !root.view.merged && Grp.flips(root.latest)
            color: root.theme.text
            textSize: 11
            lineHeightPx: 15
            paragraphSpacing: 5
        }

        Text {
            visible: bodyText.visible && (bodyText.truncated || root.bodyExpanded)
            text: root.bodyExpanded ? "Show less" : "Show more"
            color: root.accentColor
            font.pixelSize: 10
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

        // One-click copy for OTP / verification codes (auto-copied on arrival too).
        Text {
            id: otpLabel
            visible: root.otpCode !== ""
            text: root._otpCopied ? "Code copied ✓" : "Copy code " + root.otpCode
            color: root.accentColor
            font.pixelSize: 10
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

        // Inline reply disabled: toast layer runs with keyboardFocus None so it
        // can never steal keyboard focus from a game. Reply from the app instead.
        TextField {
            id: replyField
            visible: false
            Layout.fillWidth: true
            placeholderText: root.latest && root.latest.replyPlaceholder ? root.latest.replyPlaceholder : "Reply…"
            color: theme.text
            placeholderTextColor: theme.surface1
            font.pixelSize: theme.fontSizeMin
            font.family: theme.font
            leftPadding: 8
            rightPadding: 8
            background: Rectangle {
                radius: theme.radiusMd
                color: theme.surface0
                border.color: root._replyFailed ? theme.red : replyField.activeFocus ? root.accentColor : "transparent"
                border.width: 1
            }

            onActiveFocusChanged: {
                if (root._dismissed || root._dismissing || !root.autoDismiss) return
                if (activeFocus) {
                    root.stopTimers()
                    root._hoverPaused = true
                    return
                }
                // Focus left: start a fresh countdown. If the cursor is still on the card,
                // hold it paused like a hover would; leaving the card resumes it.
                root.resetTimer()
                if (hoverArea.containsMouse) {
                    dismissTimer.stop()
                    root._hoverElapsedBeforePause = 0
                    root._hoverPaused = true
                } else {
                    root._hoverPaused = false
                }
            }
            onTextChanged: root._replyFailed = false
            onAccepted: {
                var t = text.trim()
                if (t === "" || !root.latest) return
                var ok = root.replyHandler ? root.replyHandler(root.latest.id, t) : false
                if (!ok) {
                    // Keep the draft so it can be copied elsewhere.
                    root._replyFailed = true
                    return
                }
                text = ""
                focus = false
                root.requestDismiss()
            }
            Keys.onEscapePressed: { text = ""; focus = false }
        }

        Text {
            visible: root._replyFailed
            text: "Couldn't send: the notification is gone. Reply in the app."
            color: theme.red
            font.pixelSize: 10
            font.family: theme.fontUi
            Layout.fillWidth: true
            wrapMode: Text.Wrap
        }
    }

    // Hairline progress track along the bottom edge, inset to the card's
    // straight section so it never pokes past the rounded corners.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: theme.radiusXl
        anchors.rightMargin: theme.radiusXl
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        height: 2
        radius: 1
        color: theme.trackOverlay
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * root.progressValue
            radius: 1
            color: root.accentColor
        }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        z: 999
        onContainsMouseChanged: {
            if (root._dismissed || root._dismissing || !root.autoDismiss) return
            if (replyField.activeFocus) return
            root._hoverPaused = containsMouse
            if (containsMouse) {
                root._hoverElapsedBeforePause = root.dismissTimeoutMs * (1 - root.progressValue)
                dismissTimer.stop()
                hoverSafety.start()
            } else {
                var remaining = root.dismissTimeoutMs - root._hoverElapsedBeforePause
                if (remaining > 0) {
                    dismissTimer.interval = Math.max(100, remaining)
                    dismissTimer.start()
                }
                hoverSafety.stop()
            }
        }
    }
}
