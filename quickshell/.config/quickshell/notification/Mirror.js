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
var MAX_CORE = 16384
var MAX_RAW = 1048576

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
    return decodeEntities(String(s || ""))
        .replace(/<br\s*\/?>/gi, BR)
        // <[^>]*> is quadratic on many unclosed '<' (freezes QJSEngine).
        .replace(/<[^<>]*>/g, "")
        .replace(/\u00a0/g, " ")
}

function norm(s) {
    return String(s || "").replace(/\s+/g, " ").trim().toLowerCase()
}

// Markers only count at message boundaries. Deleting them anywhere would make
// distinct literal text ("Look [Photo] more") equal "Look more".
var MARKER_SRC = "\\[\\s*(?:photo|photos|image|images|hình ảnh|hinh anh|ảnh|link|contact|contact card|danh thiếp|danh thiep)\\s*\\]"
var LEADING_MARKER = new RegExp("^\\s*(?:" + MARKER_SRC + "\\s*)+", "i")
// A relay marker appended on its own trailing line: "...text\n[Photo] ".
var TRAILING_LINE_MARKER = new RegExp("\\s*\\n\\s*(?:" + MARKER_SRC + "\\s*)+$", "i")
var PHOTO_MARKER = /\[\s*(?:photo|photos|image|images|hình ảnh|hinh anh|ảnh)\s*\]/i
var LINK_MARKER = /\[\s*link\s*\]/i
var CONTACT_MARKER = /\[\s*(?:contact(?: card)?|danh thiếp|danh thiep)\s*\]/i
var EMOJI_SRC = "[📷🔗🎥🎙📄📹🖼🎞🎧📸\\uFE0F]"
var BOUNDARY_SRC = "(?:" + MARKER_SRC + "|" + EMOJI_SRC + ")"
var LEADING_BOUNDARY = new RegExp("^\\s*" + BOUNDARY_SRC + "(?:\\s*" + BOUNDARY_SRC + ")*\\s*", "iu")
var TRAILING_LINE_BOUNDARY = new RegExp("\\s*\\n\\s*" + BOUNDARY_SRC + "(?:\\s*" + BOUNDARY_SRC + ")*\\s*$", "iu")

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

function hasMeaningfulText(core) {
    if (!core) return false
    for (var i = 0; i < core.length;) {
        var cp = core.charCodeAt(i)
        var step = 1
        if (cp >= 0xD800 && cp <= 0xDBFF && i + 1 < core.length) {
            var lo = core.charCodeAt(i + 1)
            if (lo >= 0xDC00 && lo <= 0xDFFF) {
                cp = ((cp - 0xD800) << 10) + (lo - 0xDC00) + 0x10000
                step = 2
            }
        }
        if (!isDecoration(cp)) return true
        i += step
    }
    return false
}

var MEDIA_CORE = "[media]"
var LINK_CORE = "[link]"
var CONTACT_CORE = "[contact]"

function isMarkerCore(core) {
    return core === MEDIA_CORE || core === LINK_CORE || core === CONTACT_CORE
        || /^\[(?:media|link|contact)(?:\+(?:media|link|contact))*\]$/.test(core || "")
}

// Marker-only bodies ("[Hình ảnh]", "[Photos]", "📷 [Photo]") get one token
// per marker kind so the Ferdium/KDE copies match one-to-one without making
// unrelated photo/link/contact notices look identical.
function stripBoundaries(text) {
    var s = String(text || "")
    for (var n = 0; n < 16; n++) {
        var prev = s
        s = s.replace(LEADING_BOUNDARY, " ")
        s = s.replace(TRAILING_LINE_BOUNDARY, " ")
        s = s.replace(/^\s+|\s+$/g, "")
        if (s === prev) break
    }
    return s
}

function markerToken(text) {
    var orig = String(text || "")
    if (!orig) return ""
    if (stripBoundaries(orig) !== "") return ""
    var kinds = []
    if (PHOTO_MARKER.test(orig) || /[📷🖼🎞📸🎥📹]/u.test(orig)) kinds.push("media")
    if (LINK_MARKER.test(orig) || /🔗/u.test(orig)) kinds.push("link")
    if (CONTACT_MARKER.test(orig)) kinds.push("contact")
    return kinds.length ? "[" + kinds.join("+") + "]" : ""
}

function normCore(text) {
    var raw = String(text || "")
    var token = markerToken(raw)
    if (token) return token
    var out = norm(stripBoundaries(raw))
    if (out.length > MAX_CORE) out = out.slice(0, MAX_CORE)
    return out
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
    return norm(t.replace(/\s+(?:mentioned (?:you|all|everyone)|nhắc(?: đến)? (?:bạn|tất cả(?: mọi người)?|cả nhóm|mọi người))\s*$/i, ""))
}

// Phone relays sometimes use a longer account alias than desktop
// ("Phương Linh Lmt" vs "Phương Linh"). Accept a word-boundary prefix only
// from a complete multi-token name (at least 5 chars), so short given names
// ("Hà", "An") never collapse different people with a shared first name.
function aliasPrefix(short, long) {
    return short.length >= 5 && short.split(" ").length >= 2
        && long.indexOf(short + " ") === 0
}

function sendersMatch(a, b) {
    var x = norm(a), y = norm(b)
    if (!x || !y) return false
    if (x === y) return true
    return aliasPrefix(x, y) || aliasPrefix(y, x)
}

// "Name: message" -> { sender, core, raw }. A recognized prefix with an empty
// core ("A: [Photo]") returns core="" instead of null so callers do not fall
// back to parsing the whole string into a bogus "a:" core.
function splitPrefix(text) {
    var s = String(text || "").replace(new RegExp(BR, "g"), "\n").replace(/^\s+|\s+$/g, "")
    if (!s) return null
    var m = s.match(/^([^<>\n:]{1,80}?)\s*:\s*([\s\S]+)$/)
    if (!m) return null
    var rawSender = m[1].trim()
    var rest = m[2].trim()
    // Reject "https: //..." and similar URL false splits.
    if (/^\s*\/\//.test(rest) || /https?$/i.test(rawSender)) return null
    var sender = cleanSender(rawSender)
    if (!sender) return null
    return { sender: sender, core: normCore(rest), raw: s }
}

function msgKey(msg) {
    return msg.sender + "\u0000" + msg.core
}

function addMessage(list, seen, msg) {
    if (!msg) return
    var key = msgKey(msg)
    if (seen[key]) return
    seen[key] = true
    list.push(msg)
}

function parseCandidates(text, fallbackSender, directContext) {
    var out = []
    var seen = Object.create(null)
    var s = String(text || "").replace(new RegExp(BR, "g"), "\n").replace(/^\s+|\s+$/g, "")
    if (!s) return out
    var pref = splitPrefix(s)
    if (pref) {
        if (!pref.core || !hasMeaningfulText(pref.core)) return out
        addMessage(out, seen, { sender: pref.sender, core: pref.core })
        var fb = cleanSender(fallbackSender || "")
        if (directContext && pref.sender !== fb) {
            // Direct-chat bodies can legitimately start with "Note: [Photo]";
            // the summary carries the real sender there, so also keep the
            // unprefixed interpretation unless the prefix just echoes it.
            var coreFb = normCore(s)
            if (fb && hasMeaningfulText(coreFb))
                addMessage(out, seen, { sender: fb, core: coreFb })
        }
        return out
    }
    var fb2 = cleanSender(fallbackSender || "")
    if (!fb2) return out
    var core = normCore(s)
    if (hasMeaningfulText(core))
        addMessage(out, seen, { sender: fb2, core: core })
    return out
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
        var finalLineCandidates = []
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim()
            if (!line) continue
            var parsed = parseCandidates(line, senderForLine, directContext)
            for (var p = 0; p < parsed.length; p++) addMessage(list, seen, parsed[p])
            if (parsed.length) senderForLine = parsed[0].sender
            // The last line decides the newest message, including a marker-only
            // line that yields no matchable core (terminal []).
            finalLineCandidates = parsed
        }
        if (directContext && finalLineCandidates.length) {
            // Keep the whole-chunk interpretation too: a direct multiline
            // message whose second line looks like "Note: x" must stay
            // matchable as one message.
            var out = []
            var outSeen = Object.create(null)
            for (var a = 0; a < latest.length; a++) addMessage(out, outSeen, latest[a])
            for (var b = 0; b < finalLineCandidates.length; b++) addMessage(out, outSeen, finalLineCandidates[b])
            return out
        }
        return finalLineCandidates.length ? finalLineCandidates : []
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
        lastSegmentCandidates = segCandidates
    }
    return lastSegmentCandidates.length ? lastSegmentCandidates : []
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
        } else if (pieces[i].trim()) {
            // Marker-only trailing chunk (e.g. "[Photo]"): latest is not the
            // previous text message anymore.
            latest = []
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
    var rawSummary = String(n.summary || "")
    var summaryPlain = prepare(rawSummary.slice(0, 4096)).replace(new RegExp(BR, "g"), " ")
    var rawBody = String(n.body || "")
    if (rawBody.length > MAX_RAW) {
        // Preserve the relay/group head plus the newest tail of a cumulative
        // body; the leading cap used to discard the newest messages.
        if (/<br\s*\/?>/i.test(rawBody)) {
            var headKeep = 4096
            rawBody = rawBody.slice(0, headKeep) + "<br/>" + rawBody.slice(rawBody.length - (MAX_RAW - headKeep))
        } else {
            rawBody = rawBody.slice(0, MAX_RAW)
        }
    }
    var bodyPrepared = prepare(rawBody)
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

// True when the newest content is a marker-only photo notification; those must
// not be collapsed by the generic same-app "identical body = dup" rule,
// otherwise two consecutive photos from Ferdium become one and the paired KDE
// update consumes the only stored entry, losing the second photo entirely.
function isMediaOnly(notif) {
    var entries = latestEntries(parse(notif))
    for (var i = 0; i < entries.length; i++)
        if (entries[i].core === MEDIA_CORE) return true
    return false
}

// Zalo (and some other chat apps) replace a recalled/unsent message with a
// status line; relays can surface that status as its own notification. Treat a
// notification whose newest text is only that notice as noise.
var RECALL_RE = /^(?:tin nhắn (?:này )?(?:đã )?(?:bị |được )?thu hồi|(?:this )?message (?:has been |was |is )?(?:recalled|revoked|reverted|unsent)|(?:recalled|revoked|reverted|unsent) message|revert message)[\s.!…]*$/i

function rawRecallNotice(notif) {
    var body = prepare(String(notif && notif.body !== undefined ? notif.body : ""))
    var parts = body.split(new RegExp(BR + "|\\n"))
    for (var i = parts.length - 1; i >= 0; i--) {
        var line = parts[i].trim()
        if (!line) continue
        if (RECALL_RE.test(norm(line))) return true
        var cut = line.lastIndexOf(":")
        if (cut >= 0 && RECALL_RE.test(norm(line.slice(cut + 1)))) return true
        break
    }
    return false
}

function isRecall(notif) {
    var entries = latestEntries(parse(notif))
    for (var i = 0; i < entries.length; i++)
        if (RECALL_RE.test(norm(entries[i].core))) return true
    return rawRecallNotice(notif)
}

function entriesMatch(ea, eb) {
    for (var i = 0; i < ea.length; i++) {
        for (var j = 0; j < eb.length; j++) {
            if (ea[i].conv === eb[j].conv
                && sendersMatch(ea[i].sender, eb[j].sender)
                && ea[i].core === eb[j].core)
                return true
        }
    }
    return false
}

function matches(a, b) {
    if (!a || !b || a.app === b.app) return false
    return entriesMatch(latestEntries(a), latestEntries(b))
}

// A suppressed notification object can update in place while keeping the same
// newest message (KDE cumulative body trims old lines). Reuse the cache only
// for the same reuse grace as consumeMirror, so a genuinely repeated message
// is not suppressed forever on one long-lived notification object.
function cachedMatch(cache, entries, now, windowSec) {
    return !!(cache && cache.entries && now - cache.t <= Math.min(windowSec, MIRROR_REUSE_GRACE_SEC)
        && entriesMatch(entries, cache.entries))
}

// One stored arrival normally suppresses one relay, so a genuinely repeated
// message ("ok", "👍") is not dropped. Mark the matched entry used instead of
// deleting it, and keep rejecting re-posts of the same message (new relay
// notification object / replaces_id) within a short grace period.
var MIRROR_REUSE_GRACE_SEC = 120

function consumeMirror(store, entries, app, now, windowSec) {
    for (var mi = 0; mi < entries.length; mi++) {
        var m = entries[mi]
        var list = store[m.core]
        if (!list) continue
        // Pair with the newest matching arrival; leaving a newer unused entry
        // behind would suppress a genuinely repeated later message.
        for (var i = list.length - 1; i >= 0; i--) {
            var e = list[i]
            if (!e) continue
            if (e.used) {
                if (now - e.used > MIRROR_REUSE_GRACE_SEC) continue
            } else if (now - e.t > windowSec) {
                continue
            }
            if ((e.app || "") === app) continue
            if (e.conv !== m.conv || !sendersMatch(e.sender, m.sender)) continue
            if (!e.used) e.used = now
            return true
        }
    }
    return false
}

function pruneMirrorStore(store, now, windowSec, maxEntries, keepEntries) {
    var keys = Object.keys(store)
    var total = 0
    var i, j, l
    for (i = 0; i < keys.length; i++) {
        l = store[keys[i]]
        for (j = l.length - 1; j >= 0; j--) {
            var e = l[j]
            var expired = e.used ? now - e.used > MIRROR_REUSE_GRACE_SEC
                : now - e.t > windowSec
            if (expired) l.splice(j, 1)
        }
        if (!l.length) delete store[keys[i]]
        else total += l.length
    }
    if (total > maxEntries) {
        var all = []
        keys = Object.keys(store)
        for (i = 0; i < keys.length; i++) {
            l = store[keys[i]]
            for (j = 0; j < l.length; j++) all.push({ k: keys[i], e: l[j] })
        }
        all.sort(function(a, b) { return a.e.t - b.e.t })
        for (i = 0; i < all.length - keepEntries; i++) {
            l = store[all[i].k]
            if (!l) continue
            var idx = l.indexOf(all[i].e)
            if (idx >= 0) l.splice(idx, 1)
            if (!l.length) delete store[all[i].k]
        }
    }
}
