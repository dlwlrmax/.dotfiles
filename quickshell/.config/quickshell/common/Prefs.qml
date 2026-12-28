pragma Singleton
import QtQuick
import "BarOrder.js" as BarOrder

// User preferences edited in the Settings panel, persisted in the shell's cache
// table. Bar items default to visible; only hidden ones are stored.
QtObject {
    id: prefs

    // Name of a Theme palette colour used for highlights (today marker, play button, ...).
    property string accentName: "mauve"
    // Bar items the user turned off: key -> true.
    // Keys: mpris, stats, weather, todo, volume, phone, battery, controls, idle, tray.
    property var hidden: ({})
    // Left-to-right bar widget order. Empty = default order from barItems.
    property var barOrder: []
    // CPU/RAM/net capsule on every bar instead of only the primary screen.
    property bool statsAllScreens: false
    // "catppuccin" (built-in palette) or "wallpaper" (generated from the wallpaper).
    property string themeMode: "catppuccin"
    // In wallpaper mode, regenerate the palette whenever the wallpaper changes.
    property bool autoFollow: true
    // Hide HDMI/DisplayPort outputs from the volume panel and the sink cycle.
    property bool hideHdmiOutput: true
    // Pixels per wheel notch in panels; 0 = native (per-machine, for hi-res wheels).
    property int wheelStep: 0
    // Sync panel: stow groups included by "Pull & Sync now" / "Collect"
    // (group -> true), a fallback copy of the selection file.
    property var syncApply: ({})
    property var syncCollect: ({})
    // Stamp ("HH:mm dd/MM") of the last sync run, "" = never.
    property string syncLastRun: ""
    // Exit status of that run.
    property bool syncLastExit: false
    // Backup panel: stamp of the last backup/rollback run, "" = never.
    property string backupLastRun: ""
    // Exit status of that run.
    property bool backupLastExit: false

    readonly property var accentChoices: ["auto", "mauve", "blue", "lavender", "sapphire", "sky", "green", "yellow", "peach", "pink", "red"]
    readonly property var barItems: [
        { key: "mpris",    label: "Now playing" },
        { key: "stats",    label: "CPU / RAM / network" },
        { key: "weather",  label: "Weather" },
        { key: "todo",     label: "Todo list" },
        { key: "zalo",     label: "Zalo Triage bugs" },
        { key: "volume",   label: "Volume" },
        { key: "phone",    label: "Phone (KDE Connect)" },
        { key: "battery",  label: "Low battery alerts" },
        { key: "controls", label: "Settings button" },
        { key: "idle",     label: "Stay-awake toggle" },
        { key: "tray",     label: "System tray" },
        { key: "launcher", label: "Launcher button" },
        { key: "clipboard", label: "Clipboard button" },
        { key: "power",    label: "Power menu button" },
        { key: "privacy",  label: "Mic / camera indicator" }
    ]

    // Optional shortcuts stay off the bar until the user turns them on.
    readonly property var optionalBarKeys: ["launcher", "clipboard", "power"]

    property bool _loaded: false

    function isOptionalBarKey(key) { return optionalBarKeys.indexOf(key) >= 0 }

    function show(key) {
        if (hidden[key] !== undefined) return hidden[key] === false
        return !isOptionalBarKey(key)
    }

    function setShown(key, shown) {
        var h = Object.assign({}, hidden)
        var opt = isOptionalBarKey(key)
        if (shown) {
            if (opt) h[key] = false; else delete h[key]
        } else {
            if (opt) delete h[key]; else h[key] = true
        }
        hidden = h
        save()
    }

    function setAllShown(shown) {
        var h = Object.assign({}, hidden)
        for (var i = 0; i < barItems.length; i++) {
            var k = barItems[i].key
            if (shown) {
                if (isOptionalBarKey(k)) h[k] = false; else delete h[k]
            } else {
                if (isOptionalBarKey(k)) delete h[k]; else h[k] = true
            }
        }
        hidden = h
        save()
    }

    function resolvedBarOrder() {
        return BarOrder.normalize(barOrder, barItems)
    }

    function moveBarWidget(key, delta) {
        var current = resolvedBarOrder()
        var next = BarOrder.move(current, key, delta)
        if (next.join("\u0000") === current.join("\u0000")) return
        barOrder = next
        save()
    }

    function setBarOrder(order) {
        barOrder = BarOrder.normalize(order, barItems)
        save()
    }

    function reorderBarWidget(key, targetKey, after) {
        var current = resolvedBarOrder()
        var next = BarOrder.reorder(current, key, targetKey, after)
        if (next.join("\u0000") === current.join("\u0000")) return
        setBarOrder(next)
    }

    function resetBarOrder() {
        barOrder = []
        save()
    }

    function isBarOrderDefault() {
        return BarOrder.isDefault(barOrder, barItems)
    }

    function setAccent(name) { accentName = name; save() }
    function setStatsAllScreens(v) { statsAllScreens = v; save() }
    function setAutoFollow(v) { autoFollow = v; save() }
    function setHideHdmiOutput(v) { hideHdmiOutput = v; save() }
    function setWheelStep(v) { wheelStep = v; save() }
    function setSyncApply(map) { syncApply = map; save() }
    function setSyncCollect(map) { syncCollect = map; save() }
    function setSyncResult(ok, stamp) { syncLastRun = stamp; syncLastExit = ok; save() }
    function setBackupResult(ok, stamp) { backupLastRun = stamp; backupLastExit = ok; save() }

    // Switching to the wallpaper theme also picks the wallpaper's own highlight;
    // switching back restores the default accent if it was "auto".
    function setThemeMode(mode) {
        themeMode = mode
        if (mode === "wallpaper" && accentName === "mauve") accentName = "auto"
        if (mode !== "wallpaper" && accentName === "auto") accentName = "mauve"
        save()
    }

    // Called once from shell.qml (singleton Component.onCompleted does not fire reliably).
    function load() {
        if (_loaded) return
        var row = Db.cacheGet("prefs")
        if (row) {
            try {
                var p = JSON.parse(row.json)
                if (p.accentName && accentChoices.indexOf(p.accentName) >= 0) accentName = p.accentName
                if (p.hidden) hidden = p.hidden
                if (p.barOrder) barOrder = BarOrder.normalize(p.barOrder, barItems)
                statsAllScreens = !!p.statsAllScreens
                if (p.themeMode === "wallpaper") themeMode = "wallpaper"
                autoFollow = p.autoFollow !== false
                hideHdmiOutput = p.hideHdmiOutput !== false
                if (p.wheelStep > 0) wheelStep = p.wheelStep
                if (p.syncApply) syncApply = p.syncApply
                if (p.syncCollect) syncCollect = p.syncCollect
                if (p.syncLastRun) {
                    syncLastRun = p.syncLastRun
                    syncLastExit = !!p.syncLastExit
                }
                if (p.backupLastRun) {
                    backupLastRun = p.backupLastRun
                    backupLastExit = !!p.backupLastExit
                }
            } catch (e) {}
        }
        _loaded = true
    }

    function save() {
        if (!_loaded) return
        Db.cachePut("prefs", JSON.stringify({ accentName: accentName, hidden: hidden, barOrder: barOrder,
                                              statsAllScreens: statsAllScreens,
                                              themeMode: themeMode, autoFollow: autoFollow,
                                              hideHdmiOutput: hideHdmiOutput, wheelStep: wheelStep,
                                              syncApply: syncApply, syncCollect: syncCollect,
                                              syncLastRun: syncLastRun, syncLastExit: syncLastExit,
                                              backupLastRun: backupLastRun, backupLastExit: backupLastExit }))
    }

}
