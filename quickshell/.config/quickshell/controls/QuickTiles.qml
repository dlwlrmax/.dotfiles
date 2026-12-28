import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.common

// Quick toggles: output/mic mute, do not disturb, idle inhibit, power profile,
// bluetooth, wi-fi, brightness. State is read when `active` becomes true
// (plus a slow poll while active) and after each action.
Item {
    id: root
    property Theme theme: ThemeStore
    property bool active: false
    property var volumeData: null   // DataProviders.volumeData
    property var notifData: null    // DataProviders.notifData

    readonly property bool outMuted: volumeData ? volumeData.muted : false
    readonly property bool dnd: notifData ? notifData.dnd : false
    readonly property var micNode: volumeData ? volumeData.source : null
    readonly property bool micMuted: volumeData ? volumeData.micMuted : false

    property string profile: ""          // power-saver | balanced | performance
    property bool btAvailable: false
    property bool btPowered: false

    property bool wifiAvailable: false
    property bool wifiRadioOn: false
    property string wifiSsid: ""

    property bool brightnessAvailable: false
    property string brightnessDevice: ""
    property int brightness: 0
    property int pendingBrightness: -1
    property int brightnessWriteGen: 0
    property int brightnessPollGen: 0
    property bool brightnessRefreshQueued: false
    property int wifiWriteGen: 0
    property int wifiPollGen: 0
    property bool wifiRefreshQueued: false
    property bool wifiProbed: false

    readonly property var profiles: ["power-saver", "balanced", "performance"]

    function profileLabel(p) {
        return p === "power-saver" ? "Power saver" : p === "performance" ? "Performance" : p === "balanced" ? "Balanced" : "--"
    }

    function refresh() {
        if (!profileProc.running) profileProc.running = true
        if (!btProc.running) btProc.running = true
        if (brightnessProc.running || brightnessSetProc.running) {
            brightnessRefreshQueued = true
        } else {
            brightnessRefreshQueued = false
            brightnessProc.running = true
        }
        if (!wifiProbed) {
            wifiRefreshQueued = wifiProbeProc.running
            if (!wifiProbeProc.running) wifiProbeProc.running = true
        } else if (!wifiAvailable) {
            wifiRefreshQueued = false
        } else if (wifiProc.running || wifiSetProc.running) {
            wifiRefreshQueued = true
        } else {
            wifiRefreshQueued = false
            wifiProc.running = true
        }
    }

    function _continueBrightnessPoll() {
        if (!brightnessRefreshQueued || brightnessProc.running || brightnessSetProc.running) return
        brightnessRefreshQueued = false
        brightnessProc.running = true
    }

    function _continueWifiPoll() {
        if (!wifiRefreshQueued || wifiProc.running || wifiSetProc.running) return
        if (!wifiProbed || !wifiAvailable) return
        wifiRefreshQueued = false
        wifiProc.running = true
    }

    function cycleProfile() {
        var i = profiles.indexOf(profile)
        var next = profiles[(i + 1) % profiles.length]
        profileSetProc.command = ["timeout", "5", "powerprofilesctl", "set", next]
        profile = next   // optimistic; re-read below
        profileSetProc.running = true
    }

    function toggleBluetooth() {
        btSetProc.command = ["timeout", "5", "bluetoothctl", "power", btPowered ? "off" : "on"]
        btPowered = !btPowered
        btSetProc.running = true
    }

    function toggleWifi() {
        if (!wifiAvailable) return
        var next = !wifiRadioOn
        wifiSetProc.command = ["timeout", "5", "nmcli", "radio", "wifi", next ? "on" : "off"]
        wifiRadioOn = next
        wifiWriteGen++
        wifiRefreshQueued = false
        wifiSetProc.running = true
    }

    function setBrightness(pct) {
        if (!brightnessAvailable) return
        var v = Math.max(0, Math.min(100, Math.round(pct)))
        pendingBrightness = v
        brightness = v
        brightnessDebounceTimer.restart()
    }

    function flushBrightnessDebounce() {
        brightnessDebounceTimer.stop()
        if (!brightnessAvailable || pendingBrightness < 0) return
        if (!brightnessSetProc.running) applyBrightness()
    }

    function applyBrightness() {
        if (!brightnessAvailable || pendingBrightness < 0) return
        var v = pendingBrightness
        pendingBrightness = -1
        brightnessSetProc.command = ["timeout", "5", "brightnessctl", "-d", brightnessDevice, "set", v + "%"]
        brightnessWriteGen++
        brightnessSetProc.running = true
    }

    implicitHeight: content.implicitHeight
    Layout.fillWidth: true

    onActiveChanged: if (active) refresh()

    Timer {
        interval: 15000
        repeat: true
        running: root.active
        onTriggered: root.refresh()
    }

    Timer {
        id: brightnessDebounceTimer
        interval: 100
        onTriggered: root.flushBrightnessDebounce()
    }

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 8

        GridLayout {
            id: grid
            Layout.fillWidth: true
            columns: 3
            rowSpacing: 8
            columnSpacing: 8

            Tile {
                theme: root.theme
                icon: root.outMuted ? "󰝟" : "󰕾"
                label: "Sound"
                state: root.outMuted ? "Muted" : (root.volumeData ? root.volumeData.volumeLevel + "%" : "On")
                active: !root.outMuted
                clr: theme.green
                onClicked: if (root.volumeData) root.volumeData.toggleMute()
            }

            Tile {
                theme: root.theme
                icon: root.micMuted ? "󰍭" : "󰍬"
                label: "Microphone"
                state: !root.micNode ? "No input" : root.micMuted ? "Muted" : "On"
                active: !!root.micNode && !root.micMuted
                clr: theme.blue
                onClicked: if (root.volumeData) root.volumeData.toggleMic()
            }

            Tile {
                theme: root.theme
                icon: root.dnd ? "󰂛" : "󰂚"
                label: "Do not disturb"
                state: root.dnd ? "On" : "Off"
                active: root.dnd
                clr: theme.mauve
                onClicked: if (root.notifData) root.notifData.toggleDnd()
            }

            Tile {
                theme: root.theme
                icon: ShellState.idleInhibit ? "󰈈" : "󰈉"
                label: "Stay awake"
                state: ShellState.idleInhibit ? "Screen won't lock" : "Normal"
                active: ShellState.idleInhibit
                clr: theme.yellow
                onClicked: ShellState.idleInhibit = !ShellState.idleInhibit
            }

            Tile {
                // Fills the last row when there is no Bluetooth tile beside it.
                Layout.columnSpan: root.btAvailable ? 1 : 2
                theme: root.theme
                icon: root.profile === "performance" ? "" : root.profile === "power-saver" ? "" : ""
                label: "Power profile"
                state: root.profileLabel(root.profile)
                active: root.profile === "performance"
                clr: theme.peach
                onClicked: root.cycleProfile()
            }

            Tile {
                theme: root.theme
                visible: root.btAvailable
                icon: ""
                label: "Bluetooth"
                state: root.btPowered ? "On" : "Off"
                active: root.btPowered
                clr: theme.sapphire
                onClicked: root.toggleBluetooth()
            }

            Tile {
                Layout.columnSpan: 3
                theme: root.theme
                visible: root.wifiAvailable
                icon: "\uf1eb"
                label: "Wi-Fi"
                state: !root.wifiRadioOn ? "Off" : (root.wifiSsid !== "" ? root.wifiSsid : "On")
                active: root.wifiRadioOn
                clr: theme.sky
                onClicked: root.toggleWifi()
            }
        }

        Rectangle {
            visible: root.brightnessAvailable
            Layout.fillWidth: true
            implicitHeight: 42
            radius: root.theme.radiusLg
            color: Qt.alpha(root.theme.surface0, 0.45)
            border.width: 1
            border.color: Qt.alpha(root.theme.text, 0.075)

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Text {
                    text: root.brightness < 25 ? "\uf186" : "\uf185"
                    color: root.theme.subtext0
                    font.pixelSize: root.theme.fontSize + 3
                    font.family: root.theme.font
                }

                Text {
                    text: root.brightness + "%"
                    color: root.theme.subtext0
                    font.pixelSize: root.theme.fontSizeMin
                    font.family: root.theme.font
                    Layout.preferredWidth: 34
                    horizontalAlignment: Text.AlignRight
                }

                Slider {
                    id: brightnessSlider
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                    from: 0
                    to: 100
                    stepSize: 1
                    onMoved: root.setBrightness(value)
                    onPressedChanged: if (!pressed) root.flushBrightnessDebounce()

                    Binding {
                        target: brightnessSlider
                        property: "value"
                        value: root.brightness
                        when: !brightnessSlider.pressed
                        restoreMode: Binding.RestoreNone
                    }

                    background: Rectangle {
                        x: brightnessSlider.leftPadding
                        y: brightnessSlider.topPadding + brightnessSlider.availableHeight / 2 - height / 2
                        width: brightnessSlider.availableWidth
                        height: 4
                        radius: 2
                        color: root.theme.trackColor

                        Rectangle {
                            width: brightnessSlider.visualPosition * parent.width
                            height: parent.height
                            radius: parent.radius
                            color: root.theme.blue
                        }
                    }

                    handle: Rectangle {
                        x: brightnessSlider.leftPadding + brightnessSlider.visualPosition * (brightnessSlider.availableWidth - width)
                        y: brightnessSlider.topPadding + brightnessSlider.availableHeight / 2 - height / 2
                        width: 10
                        height: 10
                        radius: 5
                        color: root.theme.blue
                    }
                }
            }
        }
    }

    Process {
        id: profileProc
        command: ["timeout", "3", "powerprofilesctl", "get"]
        stdout: StdioCollector {
            onStreamFinished: root.profile = this.text.trim()
        }
    }

    Process {
        id: profileSetProc
        running: false
        onRunningChanged: if (!running) profileProc.running = true
    }

    Process {
        id: btProc
        // bluetoothctl waits forever for bluez when the service is down, so bound it.
        command: ["timeout", "3", "bluetoothctl", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text
                root.btAvailable = t.indexOf("Controller") >= 0
                root.btPowered = /Powered:\s*yes/.test(t)
            }
        }
    }

    Process {
        id: btSetProc
        running: false
        onRunningChanged: if (!running) btProc.running = true
    }

    Process {
        id: brightnessProc
        // Only real backlight devices; LED class devices (keyboard, etc.) are ignored.
        // brightnessctl -m columns: device,class,current,percent,max.
        command: ["bash", "-c", "d=$(brightnessctl -l -m 2>/dev/null | awk -F, '$2==\"backlight\"{print $1; exit}'); [ -z \"$d\" ] && exit 0; pct=$(brightnessctl -d \"$d\" -m 2>/dev/null | awk -F, '{print $4}'); printf '%s\\n%s\\n' \"$d\" \"$pct\""]
        onRunningChanged: {
            if (running) {
                root.brightnessPollGen = root.brightnessWriteGen
                return
            }
            Qt.callLater(function () { root._continueBrightnessPoll() })
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.brightnessPollGen !== root.brightnessWriteGen) return
                var lines = this.text.trim().split("\n")
                if (lines.length >= 2 && lines[0].trim() !== "") {
                    root.brightnessAvailable = true
                    root.brightnessDevice = lines[0].trim()
                    var p = parseInt(lines[1], 10)
                    if (!isNaN(p) && !brightnessSlider.pressed && root.pendingBrightness < 0
                        && !brightnessSetProc.running)
                        root.brightness = Math.max(0, Math.min(100, Math.round(p)))
                } else {
                    root.brightnessAvailable = false
                    root.brightnessDevice = ""
                }
            }
        }
    }

    Process {
        id: brightnessSetProc
        running: false
        onRunningChanged: {
            if (running) return
            if (root.pendingBrightness >= 0) { root.applyBrightness(); return }
            if (brightnessProc.running) { root.brightnessRefreshQueued = true; return }
            root.brightnessRefreshQueued = false
            brightnessProc.running = true
        }
    }

    Process {
        id: wifiProbeProc
        // One-shot Wi-Fi device availability probe; periodic refresh only re-reads state.
        command: ["bash", "-c", "if timeout 5 nmcli -t -f DEVICE,TYPE dev 2>/dev/null | grep -q ':wifi$'; then printf '1'; else printf '0'; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() === "1") {
                    root.wifiProbed = true
                    root.wifiAvailable = true
                    if (wifiSetProc.running) return
                    if (wifiProc.running) {
                        root.wifiRefreshQueued = true
                    } else {
                        root.wifiRefreshQueued = false
                        wifiProc.running = true
                    }
                } else {
                    // Leave probed=false so the 15s refresh re-probes later
                    // (handles Wi-Fi coming up after startup / USB hotplug).
                    root.wifiProbed = false
                    root.wifiAvailable = false
                    root.wifiRadioOn = false
                    root.wifiSsid = ""
                    root.wifiRefreshQueued = false
                }
            }
        }
    }

    Process {
        id: wifiProc
        // One shot: radio state and active SSID. --rescan no keeps polling from scanning.
        command: ["bash", "-c", "radio=$(timeout 5 nmcli radio wifi 2>/dev/null); ssid=\"\"; [ \"$radio\" = \"enabled\" ] && ssid=$(timeout 5 nmcli -t -f active,ssid dev wifi --rescan no 2>/dev/null | sed -n 's/^yes://p' | head -n 1); printf '%s\\n%s\\n' \"$radio\" \"$ssid\""]
        onRunningChanged: {
            if (running) {
                root.wifiPollGen = root.wifiWriteGen
                return
            }
            Qt.callLater(function () { root._continueWifiPoll() })
        }
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.wifiPollGen !== root.wifiWriteGen) return
                var lines = this.text.trim().split("\n")
                root.wifiRadioOn = (lines[0] || "").trim().indexOf("enabled") === 0
                root.wifiSsid = root.wifiRadioOn ? (lines[1] || "").trim() : ""
            }
        }
    }

    Process {
        id: wifiSetProc
        running: false
        onRunningChanged: {
            if (running) return
            if (wifiProc.running) { root.wifiRefreshQueued = true; return }
            root.wifiRefreshQueued = false
            if (root.wifiProbed && root.wifiAvailable) wifiProc.running = true
        }
    }
}
