.pragma library

// Pure helpers for the configurable bar widget order. `items` is Prefs.barItems
// (array of { key, label }); unknown keys are dropped and newly added widgets
// are appended in their default position so old saved orders keep working.

function defaults(items) {
    var out = []
    for (var i = 0; i < items.length; i++) out.push(items[i].key)
    return out
}

function normalize(order, items) {
    var known = {}
    var base = defaults(items)
    for (var i = 0; i < base.length; i++) known[base[i]] = true
    var out = []
    var seen = {}
    if (order) {
        for (var j = 0; j < order.length; j++) {
            var key = order[j]
            if (known[key] && !seen[key]) {
                seen[key] = true
                out.push(key)
            }
        }
    }
    for (var k = 0; k < base.length; k++) {
        if (!seen[base[k]]) out.push(base[k])
    }
    return out
}

function isDefault(order, items) {
    var current = normalize(order, items)
    var base = defaults(items)
    if (current.length !== base.length) return false
    for (var i = 0; i < base.length; i++) if (current[i] !== base[i]) return false
    return true
}

function move(order, key, delta) {
    var out = order.slice()
    var from = out.indexOf(key)
    var to = from + delta
    if (from < 0 || to < 0 || to >= out.length) return out
    out[from] = out[to]
    out[to] = key
    return out
}

function reorder(order, key, targetKey, after) {
    var out = order.slice()
    var from = out.indexOf(key)
    var target = out.indexOf(targetKey)
    if (from < 0 || target < 0 || key === targetKey) return out
    out.splice(from, 1)
    var at = out.indexOf(targetKey)
    if (after) at++
    out.splice(at, 0, key)
    return out
}
