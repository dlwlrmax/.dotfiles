.pragma library

// Pure helpers for the launcher (text folding, calculator, URL test, Exec= parsing,
// the file picker's path and listing handling),
// kept free of QML types so tests/run.mjs can exercise them under node.

function fold(s) {
    var out = ""
    for (var i = 0; i < s.length; i++) {
        var c = s.charAt(i)
        var d = c.normalize("NFD").charAt(0)
        out += (d === "\u0111" || d === "\u0110") ? "d" : d.toLowerCase()
    }
    return out
}

function calc(src) {
    var s = src.replace(/\*\*/g, "^").replace(/,/g, ".")
    var pos = 0
    function ws() { while (pos < s.length && s.charAt(pos) === " ") pos++ }
    function peek() { ws(); return s.charAt(pos) }
    function fail() { throw new Error("parse") }
    var fns = { sqrt: Math.sqrt, sin: Math.sin, cos: Math.cos, tan: Math.tan, asin: Math.asin,
                acos: Math.acos, atan: Math.atan, ln: Math.log, log: Math.log10, abs: Math.abs,
                round: Math.round, floor: Math.floor, ceil: Math.ceil, exp: Math.exp }
    function primary() {
        var c = peek()
        if (c === "(") { pos++; var v = expr(); if (peek() !== ")") fail(); pos++; return v }
        var m = /^(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(s.slice(pos))
        if (m && c !== "") { pos += m[0].length; return parseFloat(m[0]) }
        var id = /^[a-z]+/i.exec(s.slice(pos))
        if (!id) fail()
        var name = id[0].toLowerCase()
        pos += name.length
        if (name === "pi") return Math.PI
        if (name === "e") return Math.E
        if (!Object.prototype.hasOwnProperty.call(fns, name)) fail()
        if (peek() !== "(") fail()
        pos++
        var arg = expr()
        if (peek() !== ")") fail()
        pos++
        return fns[name](arg)
    }
    function unary() {
        var c = peek()
        if (c === "-") { pos++; return -unary() }
        if (c === "+") { pos++; return unary() }
        return power()
    }
    // ^ binds tighter than a leading minus (-2^2 = -4) and is right-associative.
    function power() {
        var b = primary()
        if (peek() === "^") { pos++; return Math.pow(b, unary()) }
        return b
    }
    function term() {
        var v = unary()
        for (;;) {
            var c = peek()
            if (c === "*") { pos++; v *= unary() }
            else if (c === "/") { pos++; v /= unary() }
            else if (c === "%") { pos++; v %= unary() }
            else return v
        }
    }
    function expr() {
        var v = term()
        for (;;) {
            var c = peek()
            if (c === "+") { pos++; v += term() }
            else if (c === "-") { pos++; v -= term() }
            else return v
        }
    }
    try {
        var r = expr()
        ws()
        if (pos !== s.length || !isFinite(r)) return null
        return r
    } catch (e) {
        return null
    }
}

function formatNumber(n) {
    return typeof n === "number" ? String(Number(n.toPrecision(12))) : ""
}

function isUrl(q) {
    return /^(https?:\/\/)\S+$/i.test(q) || /^[\w-]+(\.[\w-]+)+(\/\S*)?$/.test(q)
}

// ── app ranking ──

// Recency boost by age (last-used epoch seconds, now in seconds).
function recencyBoost(lastUsed, now) {
    if (lastUsed === undefined) return 0
    var diff = Math.floor(now) - lastUsed
    if (diff < 3600) return 400
    if (diff < 14400) return 250
    if (diff < 86400) return 150
    if (diff < 604800) return 60
    return 10
}

// Launch count, log-scaled so a favourite doesn't bury an exact match.
function frequencyBoost(count) {
    if (!(count > 0)) return 0
    return Math.min(240, Math.round(Math.log(count + 1) / Math.LN2 * 45))
}

function fuzzyPos(text, q) {
    var ni = 0
    for (var i = 0; i < q.length; i++) {
        var idx = text.indexOf(q.charAt(i), ni)
        if (idx === -1) return -1
        ni = idx + 1
    }
    return ni - q.length
}

function wordPrefix(text, q) {
    return text.indexOf(" " + q) !== -1 || text.indexOf("-" + q) !== -1
}

// Own-property lookup so app ids like "constructor" or "__proto__" do not hit
// Object.prototype values.
function own(obj, key) {
    return obj && Object.prototype.hasOwnProperty.call(obj, key) ? obj[key] : undefined
}

// {score, reason}: reason is "" for name matches, else what matched.
// `boost` is the precomputed recency + frequency bonus for the entry.
function scoreEntry(e, fq, boost) {
    var name = e.fname, s = 0, reason = ""
    if (name === fq) s = 1000
    else if (name.indexOf(fq) === 0) s = 500
    else if (wordPrefix(name, fq)) s = 300
    else if (name.indexOf(fq) !== -1) s = 100
    else {
        var pos = fq.length >= 2 ? fuzzyPos(name, fq) : -1
        if (pos !== -1) s = 30 + Math.max(0, 10 - pos)
        else if (e.fkeywords.indexOf(fq) !== -1) { s = 60; reason = "keyword" }
        else if (e.fgeneric.indexOf(fq) !== -1) { s = 50; reason = "generic" }
        else if (e.fcomment.indexOf(fq) !== -1) { s = 20; reason = "comment" }
        else if (e.fcategories.indexOf(fq) !== -1) { s = 10; reason = "category" }
    }
    if (s === 0) return { score: 0, reason: "" }
    return { score: s + (boost || 0), reason: reason }
}

// Empty-query list: most-used first (count desc, then last used, then name),
// other recent entries next, and the rest alphabetically. `limit` caps the
// Most used and Recent sections; nothing is repeated across sections.
function homeSections(entries, counts, recentMap, limit) {
    if (limit === undefined) limit = 8
    counts = counts || {}
    recentMap = recentMap || {}
    var used = []
    for (var i = 0; i < entries.length; i++)
        if ((own(counts, entries[i].id) || 0) > 0) used.push(entries[i])

    used.sort(function (a, b) {
        var ca = own(counts, a.id) || 0, cb = own(counts, b.id) || 0
        if (ca !== cb) return cb - ca
        var ta = own(recentMap, a.id), tb = own(recentMap, b.id)
        if (ta === undefined) ta = -1
        if (tb === undefined) tb = -1
        if (ta !== tb) return tb - ta
        return a.name.localeCompare(b.name)
    })
    var mostUsed = used.slice(0, limit)
    var shown = Object.create(null)
    for (var u = 0; u < mostUsed.length; u++) shown[mostUsed[u].id] = true

    var recentPool = []
    for (var j = 0; j < entries.length; j++) {
        var e = entries[j]
        if (!shown[e.id] && own(recentMap, e.id) !== undefined) recentPool.push(e)
    }
    recentPool.sort(function (a, b) {
        var ta = own(recentMap, a.id) || 0, tb = own(recentMap, b.id) || 0
        return tb !== ta ? tb - ta : a.name.localeCompare(b.name)
    })
    var recent = recentPool.slice(0, limit)
    for (var r = 0; r < recent.length; r++) shown[recent[r].id] = true

    var rest = []
    for (var k = 0; k < entries.length; k++)
        if (!shown[entries[k].id]) rest.push(entries[k])
    rest.sort(function (a, b) { return a.name.localeCompare(b.name) })
    return { mostUsed: mostUsed, recent: recent, rest: rest }
}

// a shell. Respects single/double quotes and backslash escapes, expands %%
// to %, drops URL/file/other field codes, and substitutes %c (app name) /
// %k (desktop file path) when available, otherwise drops them.
function parseXdgExec(exec, entry) {
    var argv = []
    if (!exec) return argv
    var i = 0
    var n = exec.length
    var arg = ""
    var hasArg = false
    var inSingle = false
    var inDouble = false

    function flush() {
        if (hasArg) {
            argv.push(arg)
            arg = ""
            hasArg = false
        }
    }

    while (i < n) {
        var c = exec.charAt(i)

        if (inSingle) {
            if (c === "'") {
                inSingle = false
            } else {
                arg += c
            }
            hasArg = true
            i++
            continue
        }

        if (inDouble) {
            if (c === "\\" && i + 1 < n) {
                arg += exec.charAt(i + 1)
                hasArg = true
                i += 2
                continue
            }
            if (c === '"') {
                inDouble = false
            } else {
                arg += c
            }
            hasArg = true
            i++
            continue
        }

        if (c === "\\" && i + 1 < n) {
            arg += exec.charAt(i + 1)
            hasArg = true
            i += 2
            continue
        }

        if (c === "'") {
            inSingle = true
            hasArg = true
            i++
            continue
        }

        if (c === '"') {
            inDouble = true
            hasArg = true
            i++
            continue
        }

        if (c === " " || c === "\t" || c === "\n") {
            flush()
            i++
            continue
        }

        if (c === "%") {
            var code = exec.charAt(i + 1)
            if (code === "%") {
                arg += "%"
                hasArg = true
            } else if (code === "c") {
                if (entry && entry.name) {
                    arg += entry.name
                    hasArg = true
                }
            } else if (code === "f" || code === "F" || code === "u" || code === "U"
                    || code === "d" || code === "D" || code === "n" || code === "N"
                    || code === "i" || code === "v" || code === "m" || code === "k") {
                // Field codes with no local substitution: drop.
            } else {
                arg += c
                hasArg = true
                i++
                continue
            }
            i += 2
            continue
        }

        arg += c
        hasArg = true
        i++
    }
    flush()
    return argv
}

// ── file picker (`+ ~/folder/name`) ──

// What was typed after "+", split into the folder to list (ends in "/") and the
// partly typed name. "~" and "~name" (no slash yet) look in the home folder.
function browseSplit(ap) {
    if (ap.indexOf("/") === -1) ap = "~/" + ap.slice(1)
    var cut = ap.lastIndexOf("/")
    return { dir: ap.slice(0, cut + 1), part: ap.slice(cut + 1) }
}

// Parent of a folder path ending in "/"; "" at the top ("/" and "~/").
function browseParent(dir) {
    if (dir === "/" || dir === "~/") return ""
    return dir.replace(/[^\/]+\/$/, "")
}

// Output of scripts/list-programs.sh: { ok, dir, items: [{ name, dir }] }, or null
// when the first line isn't the "ok|fail<TAB>folder" header.
function browseParse(text) {
    var lines = text.split("\n")
    var head = lines[0].split("\t")
    if (head.length < 2 || (head[0] !== "ok" && head[0] !== "fail")) return null
    var items = []
    for (var i = 1; i < lines.length; i++) {
        var tab = lines[i].indexOf("\t")
        if (tab > 0) items.push({ name: lines[i].slice(tab + 1), dir: lines[i].charAt(0) === "d" })
    }
    return { ok: head[0] === "ok", dir: head.slice(1).join("\t"), items: items }
}

// Items matching the partly typed name, as { files, dirs }: accent-insensitive
// substring match, names that start with it first, then by name. Dot files only
// once `part` starts with a dot.
function browseFilter(items, part) {
    var fp = fold(part), hidden = part.charAt(0) === "."
    var files = [], dirs = []
    for (var i = 0; i < items.length; i++) {
        var it = items[i]
        if (!hidden && it.name.charAt(0) === ".") continue
        if (fp && fold(it.name).indexOf(fp) === -1) continue
        if (it.dir) dirs.push(it); else files.push(it)
    }
    function order(a, b) {
        var pa = fp && fold(a.name).indexOf(fp) === 0 ? 0 : 1, pb = fp && fold(b.name).indexOf(fp) === 0 ? 0 : 1
        return pa !== pb ? pa - pb : a.name.localeCompare(b.name)
    }
    files.sort(order)
    dirs.sort(order)
    return { files: files, dirs: dirs }
}
