.pragma library

// Cross-app notification mirror matching. Ferdium relays desktop chat apps
// (Zalo, Messenger, ...) and KDE Connect relays the same phone notifications,
// but their text shapes differ:
//   Ferdium: summary "Nhóm: DEV LangTech", body "Sender: message"
//   KDE:     summary "Zalo", body "Group: DEV LangTech: Sender: message<br/>..."
// KDE also sends a cumulative body (oldest messages first, <br/> or raw
// newline separators), adds [Photo]/[Contact] markers and a mention prefix.
// Parse both sides into variants of { conv, msgs, latest } so a message can
// match regardless of which app arrived first. Only the newest message of a
// cumulative body is used for mirror decisions (older lines were already
// handled when they arrived).

var BR = "\u0001"
var MAX_INPUT = 16384

function fromCodePoint(cp) {
    if (!isFinite(cp) || cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return ""
    if (cp <= 0xFFFF) return String.fromCharCode(cp)
    cp -= 0x10000
    return String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 0x3FF))
}

function decodeEntities(s) {
    return String(s || "")
        .replace(/&#x([0-9a-fA-F]+);/g, function(m, h) { return fromCodePoint(parseInt(h, 16)) })
        .replace(/&#(\d+);/g, function(m, d) { return fromCodePoint(parseInt(d, 10)) })
        .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'")
        .replace(/&apos;/g, "'").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&")
}

// Plain text for comparisons (display keeps the raw markup). <br> becomes a
// sentinel so cumulative-body chunks stay distinguishable; raw newlines are
// kept because a single message can span several lines.
function prepare(s) {
    return decodeEntities(String(s || "").slice(0, MAX_INPUT))
        .replace(/<br\s*\/?>/gi, BR)
        // <[^>]*> is quadratic on many unclosed '<' (freezes QJSEngine).
        .replace(/<[^<>]*>/g, "")
        .replace(/\u00a0/g, " ")
}

function norm(s) {
    return String(s || "").replace(/\s+/g, " ").trim().toLowerCase()
}

var MEDIA_BRACKET = /\[\s*(?:photo|photos|image|images|hình ảnh|hinh anh|ảnh)\s*\]/gi
var LINK_BRACKET = /\[\s*link\s*\]/gi
var CONTACT_BRACKET = /\[\s*(?:contact|contact card|danh thiếp|danh thiep)\s*\]/gi
var MEDIA_EMOJI = /^[📷🔗🎥🎙📄📹🖼🎞🎧📸\uFE0F]+\s*/u

function normCore(text) {
    var s = String(text || "")
    s = s.replace(MEDIA_BRACKET, " ")
    s = s.replace(LINK_BRACKET, " ")
    s = s.replace(CONTACT_BRACKET, " ")
    s = s.replace(MEDIA_EMOJI, "")
    return norm(s)
}

// Leading punctuation/emoji/symbol decorations are stripped, but letters and
// numbers from any script (CJK, Cyrillic, ...) are preserved.
function isDecoration(cp) {
    if (cp <= 0x2F) return true
    if (cp >= 0x3A && cp <= 0x40) return true
    if (cp >= 0x5B && cp <= 0x60) return true
    if (cp >= 0x7B && cp <= 0xBF) return true
    if (cp >= 0x2000 && cp <= 0x2BFF) return true
    if (cp >= 0x3000 && cp <= 0x303F) return true
    if (cp >= 0xFE00 && cp <= 0xFE0F) return true
    if (cp >= 0x1F000 && cp <= 0x1FAFF) return true
    return false
}

function stripLeadingDecorations(s) {
    var i = 0
    while (i < s.length) {
        var cp = s.charCodeAt(i)
        if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < s.length) {
            var lo = s.charCodeAt(i + 1)
            if (lo >= 0xDC00 && lo <= 0xDFFF) cp = ((cp - 0xD800) << 10) + (lo - 0xDC00) + 0x10000
        }
        if (!isDecoration(cp)) break
        i += cp > 0xFFFF ? 2 : 1
    }
    return s.slice(i)
}

function cleanSender(s) {
    var t = stripLeadingDecorations(String(s || ""))
    // Mention relays prepend "📣- " and may add "mentioned you/all".
    return norm(t.replace(/\s+(?:mentioned you|mentioned all|nhắc đến bạn|nhắc đến tất cả)\s*$/i, ""))
}

// "Name: message" -> { sender, core }, or null when there is no plausible
// sender prefix (URL, label-without-message, etc.).
function parsePrefixed(text, fallbackSender) {
    var s = String(text || "").replace(new RegExp(BR, "g"), "\n").replace(/^\s+|\s+$/g, "")
    if (!s) return null
    var m = s.match(/^([^<>\n:]{1,80}?)\s*:\s*([\s\S]+)$/)
    if (m) {
        var rawSender = m[1].trim()
        var rest = m[2].trim()
        // Reject "https: //..." and similar URL false splits.
        if (!/^\s*\/\//.test(rest) && !/https?$/i.test(rawSender)) {
            var sender = cleanSender(rawSender)
            var core = normCore(rest)
            if (sender && core) return { sender: sender, core: core }
        }
    }
    var fb = cleanSender(fallbackSender || "")
    var coreFb = normCore(s)
    if (!fb || !coreFb) return null
    return { sender: fb, core: coreFb }
}

// Direct-chat bodies can legitimately start with "Note: ..."; the summary
// carries the real sender there, so also keep the unprefixed interpretation.
function msgKey(msg) {
    return msg.sender + "\u0000" + msg.core
}

function parseCandidates(text, fallbackSender, directContext) {
    var out = []
    var seen = Object.create(null)
    var primary = parsePrefixed(text, fallbackSender)
    if (primary) { out.push(primary); seen[msgKey(primary)] = true }
    if (directContext) {
        var fb = cleanSender(fallbackSender || "")
        var core = normCore(String(text || "").replace(new RegExp(BR, "g"), "\n").trim())
        if (fb && core) {
            var msg = { sender: fb, core: core }
            if (!seen[msgKey(msg)]) { out.push(msg); seen[msgKey(msg)] = true }
        }
    }
    return out
}

function addMessage(list, seen, msg) {
    if (!msg) return
    var key = msgKey(msg)
    if (seen[key]) return
    seen[key] = true
    list.push(msg)
}

function linePrefixSender(line) {
    var m = line.match(/^([^<>\n:]{1,80}?)\s*:\s*\S/)
    return m && !/https?$/i.test(m[1].trim()) ? cleanSender(m[1]) : ""
}

// Extract candidate messages from one body chunk: the whole chunk (a
// multiline message keeps its lines together) plus split candidates when
// raw newlines separate messages:
//   - every line is "Sender: text" -> each line is a message;
//   - otherwise a line starting with the first sender's prefix starts the
//     next message (a burst of multiline reports from the same sender).
// Requiring a sender prefix avoids exploding report lines like "Bản đầy đủ:"
// into dozens of fake label/message pairs.
// Returns the candidate interpretations of the chunk's newest message.
function parseChunk(chunk, fallbackSender, list, seen, directContext) {
    var wholeCandidates = parseCandidates(chunk, fallbackSender, directContext)
    for (var w = 0; w < wholeCandidates.length; w++) addMessage(list, seen, wholeCandidates[w])
    var latest = wholeCandidates.slice()
    if (chunk.indexOf("\n") < 0) return latest

    var lines = chunk.split(/\n/)
    var allPrefixed = true
    var nonblank = 0
    for (var n = 0; n < lines.length; n++) {
        var l = lines[n].trim()
        if (!l) continue
        nonblank++
        if (!linePrefixSender(l)) { allPrefixed = false; break }
    }
    if (allPrefixed && nonblank >= 2) {
        var senderForLine = wholeCandidates.length ? wholeCandidates[0].sender : cleanSender(fallbackSender || "")
        var lastLineCandidates = []
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim()
            if (!line) continue
            var parsed = parseCandidates(line, senderForLine, directContext)
            for (var p = 0; p < parsed.length; p++) addMessage(list, seen, parsed[p])
            if (parsed.length) {
                lastLineCandidates = parsed
                senderForLine = parsed[0].sender
            }
        }
        if (lastLineCandidates.length) return lastLineCandidates
        return latest
    }

    // Same-sender multiline burst: split where the first sender speaks again.
    var firstSender = ""
    var firstSenderCount = 0
    for (var k = 0; k < lines.length; k++) {
        var s = linePrefixSender(lines[k].trim())
        if (!s) continue
        if (!firstSender) firstSender = s
        if (s === firstSender) firstSenderCount++
    }
    // A single prefixed line is just this message's first line, not a burst;
    // keep the whole chunk as the latest message (important for reports whose
    // last line looks like "Label: value").
    if (!firstSender || firstSenderCount < 2) return latest
    var segments = []
    var current = null
    for (var j = 0; j < lines.length; j++) {
        var ln = lines[j]
        if (linePrefixSender(ln.trim()) === firstSender) {
            if (current) segments.push(current.join("\n"))
            current = [ln]
        } else if (current) {
            current.push(ln)
        }
    }
    if (current) segments.push(current.join("\n"))
    var lastSegmentCandidates = []
    for (var q = 0; q < segments.length; q++) {
        var segCandidates = parseCandidates(segments[q], firstSender, directContext)
        for (var c = 0; c < segCandidates.length; c++) addMessage(list, seen, segCandidates[c])
        if (segCandidates.length) lastSegmentCandidates = segCandidates
    }
    return lastSegmentCandidates.length ? lastSegmentCandidates : latest
}

function parseBody(bodyText, baseFallback, directContext) {
    var msgs = []
    var seen = Object.create(null)
    var latest = []
    var lastSender = ""
    var pieces = bodyText.split(BR)
    for (var i = 0; i < pieces.length; i++) {
        // Continuation chunks inherit the previous parsed sender. Otherwise
        // direct chats fall back to the summary (the sender name).
        var fallback = lastSender || baseFallback
        var chunkLatest = parseChunk(pieces[i], fallback, msgs, seen, directContext)
        if (chunkLatest.length) {
            latest = chunkLatest
            // First candidate is the explicit "Sender: msg" parse when present.
            lastSender = chunkLatest[0].sender
        }
    }
    return { msgs: msgs, latest: latest }
}

// KDE group names can contain ':', so "Group: Conv: Sender: msg" is ambiguous.
// Emit one variant per plausible colon cut; matching picks the variant whose
// conversation equals the other app's summary. Bounded to avoid parsing noise.
function groupCuts(groupRest) {
    var cuts = []
    var limit = Math.min(groupRest.length, 240)
    for (var i = 0; i < limit && cuts.length < 8; i++) {
        if (groupRest.charAt(i) !== ":") continue
        var left = groupRest.slice(0, i).trim()
        var right = groupRest.slice(i + 1).trim()
        if (!left || !right || left.length > 160) continue
        cuts.push({ conv: norm(left), body: right })
    }
    return cuts
}

function parse(notif) {
    var n = notif || {}
    var summaryPlain = prepare(n.summary || "").replace(new RegExp(BR, "g"), " ")
    var bodyPrepared = prepare(n.body || "")
    var groupMatch = bodyPrepared.match(/^\s*Group\s*:\s*([\s\S]*)$/i)
    var summaryGroup = summaryPlain.match(/^\s*(?:Nhóm|Group)\s*:\s*([^\n]+)$/i)

    var specs = []
    if (groupMatch) {
        var cuts = groupCuts(groupMatch[1])
        for (var c = 0; c < cuts.length; c++)
            specs.push({ conv: cuts[c].conv, body: cuts[c].body, group: true })
    } else if (summaryGroup) {
        specs.push({ conv: norm(summaryGroup[1]), body: bodyPrepared, group: true })
    } else {
        specs.push({ conv: "", body: bodyPrepared, group: false })
    }

    var variants = []
    var seenConv = Object.create(null)
    for (var v = 0; v < specs.length; v++) {
        var spec = specs[v]
        if (seenConv[spec.conv]) continue
        seenConv[spec.conv] = true
        var baseFallback = spec.group ? "" : cleanSender(summaryPlain)
        var parsedBody = parseBody(spec.body, baseFallback, !spec.group)
        if (!parsedBody.msgs.length) continue
        variants.push({
            conv: spec.conv,
            msgs: parsedBody.msgs,
            latest: parsedBody.latest
        })
    }
    return { app: n.appName || "", variants: variants }
}

// Flatten every variant's newest-message candidates into matchable entries.
function latestEntries(parsed) {
    var out = []
    if (!parsed || !parsed.variants) return out
    for (var i = 0; i < parsed.variants.length; i++) {
        var v = parsed.variants[i]
        var latest = v.latest || []
        for (var j = 0; j < latest.length; j++) {
            out.push({ conv: v.conv, sender: latest[j].sender, core: latest[j].core })
        }
    }
    return out
}

function matches(a, b) {
    if (!a || !b || a.app === b.app) return false
    var ea = latestEntries(a)
    var eb = latestEntries(b)
    for (var i = 0; i < ea.length; i++) {
        for (var j = 0; j < eb.length; j++) {
            if (ea[i].conv === eb[j].conv
                && ea[i].sender === eb[j].sender
                && ea[i].core === eb[j].core)
                return true
        }
    }
    return false
}
