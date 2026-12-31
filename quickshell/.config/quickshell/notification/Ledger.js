.pragma library

// Style 02 "Sổ" (ledger) helpers shared by the popup card and history rows.
// Keep these pure so tests/run.mjs can verify them without Qt.

function accentKey(appName, urgency) {
    if (urgency === 2) return "red"
    var app = (appName || "").trim().toLowerCase()
    if (app === "kde connect") return "teal"
    if (app === "gmail") return "red"
    return "blue"
}

function stampDate(unixEpoch) {
    if (!unixEpoch) return ""
    var d = new Date(unixEpoch * 1000)
    var pad = function(n) { return n < 10 ? "0" + n : n }
    return pad(d.getDate()) + "/" + pad(d.getMonth() + 1)
}

// Ledger gutter only has room for HH:mm today; older rows show dd/MM.
function stampLabel(unixEpoch, nowEpoch) {
    if (!unixEpoch) return ""
    var d = new Date(unixEpoch * 1000)
    var now = nowEpoch ? new Date(nowEpoch * 1000) : new Date()
    var pad = function(n) { return n < 10 ? "0" + n : n }
    if (d.getFullYear() === now.getFullYear()
        && d.getMonth() === now.getMonth()
        && d.getDate() === now.getDate()) {
        return pad(d.getHours()) + ":" + pad(d.getMinutes())
    }
    return pad(d.getDate()) + "/" + pad(d.getMonth() + 1)
}
