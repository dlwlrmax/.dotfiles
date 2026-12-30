pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Turn all displays off on demand (power menu "Screens off"). Reuses the
// hypridle helper so DDC/CI panels are handled too. While off, an IdleMonitor
// watches ext-idle-notify: the compositor reports activity for pointer clicks,
// pointer motion and key presses, and any of them turns the displays back on.
Singleton {
    id: root

    property bool off: false
    // The compositor only sends resumed after an idle notification has fired;
    // arm on that transition so the click that turned the screens off can't
    // wake them again.
    property bool _armed: false
    property string _pending: ""
    property string _current: ""

    readonly property string dpmsScript:
        (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") || "") + "/.config")
        + "/hypr/scripts/dpms.sh"

    // Survives Quickshell reload/restart while DDC panels are asleep.
    // Fall back to the user's cache dir (not shared /tmp) if the runtime dir
    // is missing, so the marker can't be pre-created or symlinked by others.
    readonly property string markerFile:
        (Quickshell.env("XDG_RUNTIME_DIR")
         || (Quickshell.env("HOME") || "") + "/.cache")
        + "/quickshell-screens-off"

    // Force singleton creation at shell startup so a marker left by a reload
    // while the displays were off is restored before any input arrives.
    function init() {}

    // Explicit requests must never no-op, even if external DPMS changes
    // (hypridle, suspend, dpms.sh) left our `off` flag out of sync.
    function forceOff() {
        root.off = true
        root._armed = false
        root._run("off")
    }

    function forceOn() {
        root.off = false
        root._armed = false
        root._run("on")
    }

    // Spontaneous idle-wake path keeps the guard: external DPMS changes don't
    // flip `off`, but turnOff/turnOn are still idempotent for UI toggles.
    function turnOff() {
        if (root.off) return
        root.forceOff()
    }

    function turnOn() {
        if (!root.off) return
        root.forceOn()
    }

    function toggle() {
        if (root.off) root.turnOn()
        else root.turnOff()
    }

    function _run(action) {
        if (proc.running) {
            root._pending = action
            return
        }
        root._launch(action)
    }

    function _launch(action) {
        root._current = action
        proc.command = [
            "bash", "-c",
            'if [ "$2" = "off" ]; then : > "$3" || exit 1; fi; bash "$1" "$2"; rc=$?; if [ "$rc" -eq 0 ]; then if [ "$2" = "on" ]; then rm -f "$3"; fi; elif [ "$2" = "off" ]; then rm -f "$3"; fi; exit "$rc"',
            "bash", root.dpmsScript, action, root.markerFile
        ]
        proc.running = true
    }

    Component.onCompleted: restoreCheck.running = true

    // Restore off state after a reload/restart while panels are still asleep.
    Process {
        id: restoreCheck
        running: false
        command: ["bash", "-c", 'test -f "$1"', "bash", root.markerFile]
        onExited: exitCode => {
            if (exitCode === 0) {
                root.off = true
                root._armed = false
            }
        }
    }

    // Positive timeout: Hyprland never emits resumed for a 0ms notification.
    // 0.2s is just enough to see the idle transition before any wake input.
    IdleMonitor {
        id: wakeMonitor
        enabled: root.off
        timeout: 0.2
        respectInhibitors: false
        onIsIdleChanged: {
            if (!root.off) return
            if (isIdle) {
                root._armed = true
            } else if (root._armed) {
                root.turnOn()
            }
        }
    }

    Process {
        id: proc
        running: false
        onExited: exitCode => {
            var action = root._current
            root._current = ""
            // A queued request already set off/_armed for its own action; its
            // result will decide state, so ignore this older outcome.
            if (root._pending === "") {
                if (action === "on" && exitCode !== 0) {
                    // Wake failed: keep state off so the next input retries; the
                    // marker stays until an on succeeds.
                    root.off = true
                    root._armed = false
                } else if (action === "off" && exitCode !== 0) {
                    root.off = false
                    root._armed = false
                }
            }
            if (root._pending !== "") {
                var next = root._pending
                root._pending = ""
                root._launch(next)
            }
        }
    }
}
