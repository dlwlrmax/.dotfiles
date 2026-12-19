.pragma library

// Extract an OTP / verification code from notification text.
// Keyword-anchored and proximity-scored: a bare number (promo, order id, year,
// phone number) is never picked unless a verification keyword is nearby.

var _kwSrc = "(?:otp|one[- ]time(?: password| code)?|verification\\s+(?:code|number)|verify\\s+code|verify|confirmation\\s+code|security\\s+code|login\\s+code|authentication\\s+code|passcode|2fa|(?:your\\s+)?code\\s*(?:is|:|(?=\\d))|your\\s+code\\b|mã\\s*xác\\s*thực|ma\\s*xac\\s*thuc|mã\\s*xác\\s*nhận|ma\\s*xac\\s*nhan|mã\\s*xác\\s*minh|ma\\s*xac\\s*minh|mã\\s*truy\\s*cập|ma\\s*truy\\s*cap|mã\\s*otp|ma\\s*otp|mã\\s*đăng\\s*nhập|ma\\s*dang\\s*nhap|mã\\s*bảo\\s*mật|ma\\s*bao\\s*mat|mã\\s*kích\\s*hoạt|ma\\s*kich\\s*hoat|xác\\s*thực)"

// Optional "G-" style prefix is outside the captured group so only the code
// itself is returned. Grouped/spaced digits (123 456) are allowed.
var _codeSrc = "(?:^|[^A-Za-z0-9])(?:[A-Za-z]-)?(\\d{3}[ -]\\d{3,4}|\\d{4,8}|[A-Za-z0-9]{4,8})(?![A-Za-z0-9])"

function _plain(s) {
    var t = String(s || "")
    t = t.replace(/&#x([0-9a-fA-F]+);/g, function(m, h) { return String.fromCharCode(parseInt(h, 16)) })
        .replace(/&#(\d+);/g, function(m, d) { return String.fromCharCode(parseInt(d, 10)) })
        .replace(/&nbsp;/gi, " ")
        .replace(/&lt;/gi, "<").replace(/&gt;/gi, ">")
        .replace(/&quot;/gi, "\"").replace(/&#39;/gi, "'").replace(/&#x27;/gi, "'")
        .replace(/&apos;/gi, "'").replace(/&amp;/gi, "&")
    t = t.replace(/<br\s*\/?>/gi, " ").replace(/<[^>]*>/g, " ")
    return t.replace(/\s+/g, " ").trim()
}

function extract(text) {
    var plain = _plain(text)
    if (!plain) return ""

    var kwRe = new RegExp(_kwSrc, "gi")
    var kws = []
    var m
    while ((m = kwRe.exec(plain))) {
        var kwText = m[0].trim().toLowerCase()
        kws.push({
            start: m.index,
            end: m.index + m[0].length,
            // Bare "verify"/"xác thực" is weak: allow it for numeric codes but
            // not to promote a promo/voucher token like APHSBC25.
            weak: kwText === "xác thực" || kwText === "verify"
        })
    }
    if (!kws.length) return ""

    var codeRe = new RegExp(_codeSrc, "g")
    var best = ""
    var bestScore = Infinity
    while ((m = codeRe.exec(plain))) {
        var core = m[1]
        var digits = (core.match(/\d/g) || []).length
        if (!digits) continue
        var numericOnly = /^[0-9 -]+$/.test(core)
        if (numericOnly && (digits < 4 || digits > 8)) continue

        var start = m.index + (m[0].length - core.length)
        var end = start + core.length
        // "2026-12-18" / "18/12/2026" / "DA-2026-0070": never treat a
        // date or id segment as a code.
        var prevSep = start >= 2 ? plain.slice(start - 2, start) : ""
        var nextSep = plain.slice(end, end + 2)
        if (/^\d[\-\/.]$/.test(prevSep)) continue
        if (/^[\-\/.]\d$/.test(nextSep)) continue

        var dist = Infinity
        var afterKw = 0
        for (var i = 0; i < kws.length; i++) {
            var kw = kws[i]
            if (!numericOnly && kw.weak) continue
            var d
            if (start >= kw.end) { d = start - kw.end; afterKw = 1 }
            else if (kw.start >= end) { d = kw.start - end; afterKw = 0 }
            else d = 0
            if (d > 80) continue
            var score = d * 2 + (afterKw ? 0 : 1)
            if (score < dist) dist = score
        }
        if (dist === Infinity) continue
        if (dist < bestScore) {
            bestScore = dist
            best = core.replace(/[ -]/g, "").toUpperCase()
        }
    }
    return best
}

// Notification objects from NotifData have summary + body; relayed phone
// notifications carry the app name in summary and the text in body.
function extractFromNotification(notif) {
    if (!notif) return ""
    return extract((notif.summary || "") + " " + (notif.body || ""))
}

function _lines(s) {
    return String(s || "").split(/<br\s*\/?>|\n/i)
        .map(function(l) { return l.trim() })
        .filter(function(l) { return l !== "" })
}

// Cumulative notifications (KDE Connect chat relays) re-post the whole body on
// every change. Only look at lines that were not in the previous body, so an
// old OTP line cannot be re-copied when a later unrelated message arrives.
function extractNewLines(notif, oldBody) {
    if (!notif) return ""
    if (oldBody === undefined || oldBody === null)
        return extractFromNotification(notif)
    var seen = Object.create(null)
    var oldLines = _lines(oldBody)
    for (var i = 0; i < oldLines.length; i++) seen[oldLines[i]] = true
    var bodyLines = _lines(notif.body)
    var fresh = []
    for (var j = 0; j < bodyLines.length; j++)
        if (!seen[bodyLines[j]]) fresh.push(bodyLines[j])
    return extract((notif.summary || "") + " " + fresh.join(" "))
}
