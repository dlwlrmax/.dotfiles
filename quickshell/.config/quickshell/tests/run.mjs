// Unit tests for the pure JavaScript helpers (no Qt needed):
//   node tests/run.mjs        (or: tests/run.sh)
// Each helper file is a `.pragma library` QML script; it is loaded here by
// stripping the pragma and evaluating it in a fresh scope.
import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import assert from "node:assert/strict"

const root = join(dirname(fileURLToPath(import.meta.url)), "..")
const read = rel => readFileSync(join(root, rel), "utf8")

function load(rel, names) {
    const src = readFileSync(join(root, rel), "utf8").replace(/^\.pragma library/m, "")
    return new Function(`${src}\nreturn { ${names.join(", ")} }`)()
}

let passed = 0, failed = 0
function test(name, fn) {
    try { fn(); passed++; console.log("  ok   " + name) }
    catch (e) { failed++; console.log("  FAIL " + name + "\n       " + String(e.message).split("\n").join("\n       ")) }
}

// ── CalendarLogic ──
const C = load("common/CalendarLogic.js", ["makeKey", "keyOf", "daysBetween", "isoWeek", "weekNumbers",
    "solarToLunar", "dayInfo", "dayOfYear", "daysInYear", "describeRange", "lunarLabel"])

console.log("CalendarLogic")
test("Tet 2020-2028 is lunar 1/1", () => {
    const tet = [[2020, 1, 25], [2021, 2, 12], [2022, 2, 1], [2023, 1, 22], [2024, 2, 10],
                 [2025, 1, 29], [2026, 2, 17], [2027, 2, 6], [2028, 1, 26]]
    for (const [y, m, d] of tet) assert.deepEqual(C.solarToLunar(d, m, y).slice(0, 2), [1, 1], `${y}`)
})
test("leap month 2025 (nhuan 6)", () => {
    const l = C.solarToLunar(25, 7, 2025)   // inside lunar leap month 6
    assert.equal(l[3], 1)
    assert.equal(l[1], 6)
})
test("Gio To Hung Vuong 2026-04-26", () => {
    assert.equal(C.dayInfo(C.makeKey(2026, 4, 26)).holiday.name, "Giỗ Tổ Hùng Vương")
})
test("Giao thua the day before Tet", () => {
    assert.equal(C.dayInfo(C.makeKey(2026, 2, 16)).holiday.name, "Giao thừa")
})
test("fixed holidays", () => {
    assert.equal(C.dayInfo(C.makeKey(2026, 9, 2)).holiday.kind, "holiday")
    assert.equal(C.dayInfo(C.makeKey(2026, 3, 8)).holiday.kind, "obs")
    assert.equal(C.dayInfo(C.makeKey(2026, 10, 21)).holiday, null)
})
test("ISO week edge cases", () => {
    assert.equal(C.isoWeek(20201231), 53)
    assert.equal(C.isoWeek(20210103), 53)
    assert.equal(C.isoWeek(20210104), 1)
    assert.equal(C.isoWeek(20261021), 43)
})
test("weekNumbers gives 6 rows", () => {
    const w = C.weekNumbers(2026, 9)
    assert.equal(w.length, 6)
    assert.equal(w[0], 40)
})
test("day counts", () => {
    assert.equal(C.daysBetween(20261021, 20261102), 12)
    assert.equal(C.dayOfYear(20261021), 294)
    assert.equal(C.daysInYear(2024), 366)
})
test("range text", () => {
    assert.equal(C.describeRange(20261021, 20261102),
        "Wed 21 Oct → Mon 2 Nov 2026 · 12 days apart · 13 inclusive")
})
test("lunar label shows d/m on the first", () => {
    assert.equal(C.lunarLabel(20261010), "1/9")
})

// ── WeatherLogic ──
const W = load("weather/WeatherLogic.js", ["temp", "tempUnit", "wind", "aqi", "uv", "kindKey", "rainKey", "dayName", "clock"])

console.log("WeatherLogic")
test("temperature conversion", () => {
    assert.equal(W.temp(31.4, false), "31")
    assert.equal(W.temp(0, true), "32")
    assert.equal(W.temp(null, false), "--")
    assert.equal(W.tempUnit(true), "°F")
})
test("wind units", () => {
    assert.equal(W.wind(10, false), "10 km/h")
    assert.equal(W.wind(10, true), "6 mph")
})
test("AQI bands", () => {
    assert.equal(W.aqi(40).key, "green")
    assert.equal(W.aqi(103).label, "Unhealthy for sensitive groups")
    assert.equal(W.aqi(null).label, "")
    assert.equal(W.aqi(400).key, "maroon")
})
test("UV bands", () => {
    assert.equal(W.uv(2.9).label, "Low")
    assert.equal(W.uv(7.3).label, "High")
    assert.equal(W.uv(12).label, "Extreme")
})
test("icon colours by kind", () => {
    assert.equal(W.kindKey("clear", true), "yellow")
    assert.equal(W.kindKey("clear", false), "lavender")
    assert.equal(W.kindKey("nope", true), "subtext0")
})
test("rain colours and day names", () => {
    assert.equal(W.rainKey(70), "blue")
    assert.equal(W.rainKey(5), "overlay0")
    assert.equal(W.dayName("2026-10-21", 0), "Today")
    assert.equal(W.dayName("2026-10-22", 1), "Thu")
})
test("clock formatting", () => {
    assert.equal(W.clock(0), "")
    assert.match(W.clock(1792558004), /^\d\d:\d\d$/)
})

// ── LauncherLogic ──
const L = load("launcher/LauncherLogic.js", ["fold", "calc", "formatNumber", "isUrl", "parseXdgExec",
    "browseSplit", "browseParent", "browseParse", "browseFilter",
    "recencyBoost", "frequencyBoost", "scoreEntry", "homeSections", "own"])

console.log("LauncherLogic")
test("fold strips accents and lower-cases", () => {
    assert.equal(L.fold("Đường Cà Phê"), "duong ca phe")
    assert.equal(L.fold("Firefox").length, "Firefox".length)
})
test("calculator", () => {
    assert.equal(L.calc("(12+8)*3"), 60)
    assert.equal(L.calc("2^10"), 1024)
    assert.equal(L.calc("2**3"), 8)
    assert.equal(L.calc("10 % 4"), 2)
    assert.equal(L.calc("-3 + 5"), 2)
    assert.equal(L.calc("sqrt(16) + abs(-2)"), 6)
    assert.ok(Math.abs(L.calc("pi") - Math.PI) < 1e-12)
    assert.equal(L.calc("1,5 * 2"), 3)
    assert.equal(L.calc("-2^2"), -4)
    assert.equal(L.calc("2^3^2"), 512)
    assert.equal(L.calc("2^-1"), 0.5)
    assert.equal(L.calc("2*-3"), -6)
})
test("calculator rejects garbage", () => {
    assert.equal(L.calc("1 +"), null)
    assert.equal(L.calc("foo(2)"), null)
    assert.equal(L.calc("1/0"), null)
    assert.equal(L.calc("2 3"), null)
    assert.equal(L.calc("process.exit()"), null)
    assert.equal(L.calc("hasOwnProperty(1)"), null)
    assert.equal(L.calc("constructor(5)"), null)
})
test("number formatting trims float noise", () => {
    assert.equal(L.formatNumber(0.1 + 0.2), "0.3")
    assert.equal(L.formatNumber(60), "60")
})
test("url detection", () => {
    assert.equal(L.isUrl("https://example.com/a?b=1"), true)
    assert.equal(L.isUrl("example.com"), true)
    assert.equal(L.isUrl("firefox"), false)
    assert.equal(L.isUrl("two words.com"), false)
})
test("Exec= parsing", () => {
    assert.deepEqual(L.parseXdgExec("firefox %u", { name: "Firefox" }), ["firefox"])
    assert.deepEqual(L.parseXdgExec('sh -c "echo hi there"', {}), ["sh", "-c", "echo hi there"])
    assert.deepEqual(L.parseXdgExec("env A=1 app --name=%c", { name: "My App" }), ["env", "A=1", "app", "--name=My App"])
    assert.deepEqual(L.parseXdgExec("app 100%% %f", {}), ["app", "100%"])
    assert.deepEqual(L.parseXdgExec("", {}), [])
})

test("launch ranking: recency buckets and frequency cap", () => {
    assert.equal(L.recencyBoost(undefined, 1000), 0)
    assert.equal(L.recencyBoost(1000, 1000), 400)
    assert.equal(L.recencyBoost(1000 - 3599, 1000), 400)
    assert.equal(L.recencyBoost(1000 - 3600, 1000), 250)
    assert.equal(L.recencyBoost(1000 - 14400, 1000), 150)
    assert.equal(L.recencyBoost(1000 - 86400, 1000), 60)
    assert.equal(L.recencyBoost(1000 - 604800, 1000), 10)
    assert.equal(L.frequencyBoost(0), 0)
    assert.equal(L.frequencyBoost(undefined), 0)
    assert.equal(L.frequencyBoost(1), 45)
    assert.equal(L.frequencyBoost(2), 71)
    assert.equal(L.frequencyBoost(3), 90)
    assert.equal(L.frequencyBoost(1000), 240)
})
test("launch ranking: scoreEntry match tiers and boost", () => {
    const app = (name, extra = {}) => ({
        name, fname: L.fold(name),
        fkeywords: L.fold(extra.keywords || ""), fgeneric: L.fold(extra.generic || ""),
        fcomment: L.fold(extra.comment || ""), fcategories: L.fold(extra.categories || "")
    })
    const hit = (e, q, boost = 0) => L.scoreEntry(e, q, boost)
    assert.deepEqual(hit(app("Code"), "code"), { score: 1000, reason: "" })
    assert.deepEqual(hit(app("Code OSS"), "code"), { score: 500, reason: "" })
    assert.deepEqual(hit(app("My Code"), "code"), { score: 300, reason: "" })
    assert.deepEqual(hit(app("foo-bar"), "bar"), { score: 300, reason: "" })
    assert.deepEqual(hit(app("VSCode"), "code"), { score: 100, reason: "" })
    assert.deepEqual(hit(app("Foo Bar"), "fb"), { score: 37, reason: "" })
    assert.deepEqual(hit(app("x"), "o"), { score: 0, reason: "" })
    assert.deepEqual(hit(app("Code"), "o"), { score: 100, reason: "" })
    assert.deepEqual(hit(app("Code"), "code", 300), { score: 1300, reason: "" })
    assert.deepEqual(hit(app("x", { keywords: "keyboard" }), "key"), { score: 60, reason: "keyword" })
    assert.deepEqual(hit(app("x", { generic: "browser" }), "bro"), { score: 50, reason: "generic" })
    assert.deepEqual(hit(app("x", { comment: "web browser" }), "web"), { score: 20, reason: "comment" })
    assert.deepEqual(hit(app("x", { categories: "Network" }), "net"), { score: 10, reason: "category" })
    assert.deepEqual(hit(app("x"), "zz", 500), { score: 0, reason: "" })
    // Folded name "đ" matches "d" through fname.
    assert.equal(hit(app("Đường"), "duong").score, 1000)
})
test("launch ranking: homeSections splits most used, recent, rest", () => {
    const entries = ["Zen", "Vesktop", "Ferdium", "DBeaver", "Chrome", "Kitty", "Zed"]
        .map(name => ({ id: name.toLowerCase(), name }))
    const counts = { zen: 7, vesktop: 32, ferdium: 13, dbeaver: 10 }
    const recentMap = { zen: 500, kitty: 400, vesktop: 300, chrome: 100, ferdium: 200 }
    const h = L.homeSections(entries, counts, recentMap, 2)
    assert.deepEqual(h.mostUsed.map(e => e.id), ["vesktop", "ferdium"])
    assert.deepEqual(h.recent.map(e => e.id), ["zen", "kitty"])
    assert.deepEqual(h.rest.map(e => e.id), ["chrome", "dbeaver", "zed"])
    // First launch: no counts, recent still surfaces, rest is the remainder.
    const fresh = L.homeSections(entries, {}, { kitty: 10, zen: 20 }, 8)
    assert.deepEqual(fresh.mostUsed, [])
    assert.deepEqual(fresh.recent.map(e => e.id), ["zen", "kitty"])
    assert.equal(fresh.rest.length, 5)
    // Equal counts break by last-used time, then name.
    const tie = L.homeSections(
        [{ id: "b", name: "Beta" }, { id: "a", name: "Alpha" }, { id: "c", name: "Cee" }],
        { a: 5, b: 5, c: 5 }, { a: 100, b: 200 }, 8)
    assert.deepEqual(tie.mostUsed.map(e => e.id), ["b", "a", "c"])
    // No entries repeated across sections.
    const ids = [...h.mostUsed, ...h.recent, ...h.rest].map(e => e.id)
    assert.equal(new Set(ids).size, entries.length)
    // Default limit caps Most used at 8; limit 0 keeps everything in Apps.
    const many = Array.from({ length: 10 }, (_, i) => ({ id: "app" + i, name: "App " + i }))
    const manyCounts = Object.fromEntries(many.map(e => [e.id, 1]))
    assert.equal(L.homeSections(many, manyCounts, {}).mostUsed.length, 8)
    const none = L.homeSections(entries, counts, recentMap, 0)
    assert.equal(none.mostUsed.length, 0)
    assert.equal(none.recent.length, 0)
    assert.equal(none.rest.length, entries.length)
    // Inputs are not mutated.
    const before = entries.map(e => e.id)
    L.homeSections(entries, counts, recentMap, 2)
    assert.deepEqual(entries.map(e => e.id), before)
    // Object.prototype keys work as app ids and are not dropped.
    const protoEntries = [
        { id: "constructor", name: "Constructor" },
        { id: "toString", name: "ToString" },
        { id: "__proto__", name: "Proto" }
    ]
    const protoCounts = JSON.parse('{"constructor": 2, "__proto__": 3}')
    const protoRecent = JSON.parse('{"toString": 50}')
    const ph = L.homeSections(protoEntries, protoCounts, protoRecent, 8)
    assert.deepEqual(ph.mostUsed.map(e => e.id), ["__proto__", "constructor"])
    assert.deepEqual(ph.recent.map(e => e.id), ["toString"])
    assert.deepEqual(ph.rest, [])
    assert.equal(L.own({ constructor: 1 }, "toString"), undefined)
})

// ── TodoLogic ──
const T = load("todo/TodoLogic.js", ["dueMinutes", "isOverdue", "dueNow", "sortTodos", "markedKeys",
    "addDays", "parseDue", "resolveDue", "parseTime", "normalizeTitle", "normalizeContent", "formatDue", "groupTodos"])
const td = o => ({ id: 1, title: "t", done: 0, due_key: null, due_minutes: null, notified: 0,
                   created_at: 100, done_at: null, ...o })

console.log("TodoLogic")
test("date-only todo is due at 09:00", () => {
    assert.equal(T.dueMinutes(td({ due_key: 20261105 })), 540)
    assert.equal(T.dueMinutes(td({ due_key: 20261105, due_minutes: 600 })), 600)
})
test("isOverdue boundary and exclusions", () => {
    const t = td({ due_key: 20261105, due_minutes: 600 })
    assert.equal(T.isOverdue(t, 20261105, 600), false)
    assert.equal(T.isOverdue(t, 20261105, 601), true)
    assert.equal(T.isOverdue(td({ ...t, done: 1 }), 20261106, 0), false)
    assert.equal(T.isOverdue(td(), 20261106, 0), false)
})
test("dueNow: boundary, notified, done, late-added date-only", () => {
    const t = td({ id: 1, due_key: 20261105, due_minutes: 600 })
    assert.deepEqual(T.dueNow([t], 20261105, 599).map(x => x.id), [])
    assert.deepEqual(T.dueNow([t], 20261105, 600).map(x => x.id), [1])
    assert.deepEqual(T.dueNow([td({ ...t, notified: 1 })], 20261105, 700), [])
    assert.deepEqual(T.dueNow([td({ ...t, done: 1 })], 20261105, 700), [])
    const dateOnly = td({ id: 2, due_key: 20261105 })
    assert.deepEqual(T.dueNow([dateOnly], 20261105, 539), [])
    assert.deepEqual(T.dueNow([dateOnly], 20261105, 1020).map(x => x.id), [2])   // added at 17:00
})
test("sortTodos order", () => {
    const list = [
        td({ id: 1 }),                                                  // undated
        td({ id: 2, done: 1, done_at: 50 }),
        td({ id: 3, due_key: 20261105, due_minutes: 900 }),             // later today
        td({ id: 4, due_key: 20261101 }),                               // overdue
        td({ id: 5, done: 1, done_at: 80 }),
    ]
    assert.deepEqual(T.sortTodos(list, 20261105, 600).map(x => x.id), [4, 3, 1, 5, 2])
})
test("markedKeys: open dated only, unique, sorted", () => {
    const list = [td({ due_key: 20261105 }), td({ due_key: 20261105 }), td({ due_key: 20261101, done: 1 }),
                  td({ due_key: 20261103 }), td()]
    assert.deepEqual(T.markedKeys(list), [20261103, 20261105])
})
test("addDays crosses month/year and leap day", () => {
    assert.equal(T.addDays(20261231, 1), 20270101)
    assert.equal(T.addDays(20240228, 1), 20240229)
    assert.equal(T.addDays(20261105, 7), 20261112)
    assert.equal(T.addDays(20261101, -1), 20261031)
})
test("parseDue", () => {
    assert.deepEqual(T.parseDue("05/11", 20261103), { key: 20261105, minutes: null })
    assert.deepEqual(T.parseDue(" 05/11 14:30 ", 20261103), { key: 20261105, minutes: 870 })
    assert.deepEqual(T.parseDue("05/11 9:05", 20261103), { key: 20261105, minutes: 545 })
    assert.equal(T.parseDue("03/11", 20261103).key, 20261103)           // today counts
    assert.equal(T.parseDue("02/11", 20261103).key, 20271102)           // passed -> next year
    assert.equal(T.parseDue("29/02", 20261103).key, 20280229)           // next leap year
    assert.equal(T.parseDue("05/11/2027", 20261103).key, 20271105)
    for (const bad of ["", "abc", "31/02", "32/01", "05/13", "05/11 25:00", "05/11 10:60"])
        assert.equal(T.parseDue(bad, 20261103), null, bad)
})
test("resolveDue: chips, typed override, invalid", () => {
    const t = 20261231
    assert.deepEqual(T.resolveDue("", "", t), { ok: true, key: null, minutes: null })
    assert.deepEqual(T.resolveDue("today", "", t), { ok: true, key: 20261231, minutes: null })
    assert.deepEqual(T.resolveDue("tomorrow", "", t), { ok: true, key: 20270101, minutes: null })
    assert.deepEqual(T.resolveDue("week", "", t), { ok: true, key: 20270107, minutes: null })
    assert.deepEqual(T.resolveDue("today", "05/01 10:00", t), { ok: true, key: 20270105, minutes: 600 })
    assert.equal(T.resolveDue("", "garbage", t).ok, false)
})
test("normalizeContent: CRLF, trailing spaces, trim, null, cap", () => {
    assert.equal(T.normalizeContent("a \r\nb  \n\n"), "a\nb")
    assert.equal(T.normalizeContent("  \n\t "), "")
    assert.equal(T.normalizeContent(null), "")
    assert.equal(T.normalizeContent(undefined), "")
    assert.equal(T.normalizeContent("x".repeat(5000)).length, 4000)
})
test("parseTime: empty, valid, invalid", () => {
    assert.deepEqual(T.parseTime(""), { ok: true, minutes: null })
    assert.deepEqual(T.parseTime("  "), { ok: true, minutes: null })
    assert.deepEqual(T.parseTime("9:05"), { ok: true, minutes: 545 })
    assert.deepEqual(T.parseTime("14:30"), { ok: true, minutes: 870 })
    assert.deepEqual(T.parseTime("00:00"), { ok: true, minutes: 0 })
    assert.deepEqual(T.parseTime("23:59"), { ok: true, minutes: 1439 })
    for (const bad of ["24:00", "10:60", "1430", "10:5", "ab:cd", "10:30pm"])
        assert.equal(T.parseTime(bad).ok, false, bad)
})
test("normalizeTitle", () => {
    assert.equal(T.normalizeTitle("  hello   world \n"), "hello world")
    assert.equal(T.normalizeTitle("line1\nline2"), "line1 line2")
    assert.equal(T.normalizeTitle("   \n "), "")
    assert.equal(T.normalizeTitle("a".repeat(300)).length, 200)
})
test("formatDue", () => {
    assert.equal(T.formatDue(td(), 20261105), "")
    assert.equal(T.formatDue(td({ due_key: 20261105 }), 20261105), "Today")
    assert.equal(T.formatDue(td({ due_key: 20261105, due_minutes: 870 }), 20261105), "Today 14:30")
    assert.equal(T.formatDue(td({ due_key: 20261106 }), 20261105), "Tomorrow")
    assert.equal(T.formatDue(td({ due_key: 20261112 }), 20261105), "12/11")
    assert.equal(T.formatDue(td({ due_key: 20261105 }), 0), "05/11 09:00")
})

// ── Otp (notification verification-code extraction) ──
const O = load("notification/Otp.js", ["extract", "extractFromNotification", "extractNewLines"])

console.log("Otp")
test("Google G- prefix: copies digits only", () => {
    assert.equal(O.extract("Google: G-123456 is your Google verification code."), "123456")
})
test("Facebook code before keyword", () => {
    assert.equal(O.extract("Facebook: 654321 is your Facebook confirmation code. Don't share it."), "654321")
})
test("Vietnamese Zalo code with space", () => {
    assert.equal(O.extract("Mã xác thực Zalo của bạn là 123 456"), "123456")
})
test("OTP keyword, explicit colon, 4 digits", () => {
    assert.equal(O.extract("Mã OTP của bạn: 4821"), "4821")
    assert.equal(O.extract("Your verification code is 4821."), "4821")
})
test("alphanumeric verification code", () => {
    assert.equal(O.extract("Your login code is AB12CD"), "AB12CD")
})
test("closest candidate wins", () => {
    assert.equal(O.extract("Order 2026 arrived. Your verification code is 654321"), "654321")
})
test("HTML entities and breaks are cleaned", () => {
    assert.equal(O.extract("Mã xác thực<br/>&amp; mã đăng nhập: 789012"), "789012")
})
test("no keyword means no match", () => {
    assert.equal(O.extract("Còn 9 ngày để tích lũy đến 270.000 xu, hạn 23/12/2026"), "")
    assert.equal(O.extract("Incoming call from 0912345678"), "")
})
test("promo / order ids are not treated as codes", () => {
    assert.equal(O.extract("Mã ưu đãi: APHSBC25"), "")
    assert.equal(O.extract("Đơn DA-2026-0070 đã sẵn sàng"), "")
    assert.equal(O.extract("Mã xác nhận đơn DA-2026-0070"), "")
})
test("keywords far from digits do not match", () => {
    assert.equal(O.extract("Your verification code was requested on 18/12/2026 at 15:00. Check your phone."), "")
})
test("extractFromNotification joins summary and body", () => {
    assert.equal(O.extractFromNotification({
        appName: "KDE Connect", summary: "Messages",
        body: "Zalo: Mã xác thực của bạn là 123456, không chia sẻ mã này."
    }), "123456")
    assert.equal(O.extractFromNotification({ summary: "Zalo", body: "Mẹ: ăn cơm chưa" }), "")
    assert.equal(O.extractFromNotification(null), "")
})

test("common OTP phrasings", () => {
    assert.equal(O.extract("Use 123456 to verify your phone number."), "123456")
    assert.equal(O.extract("Enter code 123456 to verify."), "123456")
    assert.equal(O.extract("123456 is your code."), "123456")
    assert.equal(O.extract("Mã xác minh của bạn là 123456"), "123456")
    assert.equal(O.extract("Mã truy cập: 123456"), "123456")
})
test("weak keyword does not select alphanumeric promo token", () => {
    assert.equal(O.extract("Mã ưu đãi: APHSBC25, xác thực ngay!"), "")
    assert.equal(O.extract("Mã xác thực: AB12CD"), "AB12CD")
})
test("extractNewLines ignores old cumulative lines", () => {
    const old = "Alice: Mã xác thực của bạn là 123456"
    assert.equal(O.extractNewLines({ summary: "Messages", body: old + "<br/>Bob: chào" }, old), "")
    assert.equal(O.extractNewLines({ summary: "Messages", body: old + "<br/>Bob: Mã OTP của bạn là 654321" }, old), "654321")
    assert.equal(O.extractNewLines({ summary: "Messages", body: old }, undefined), "123456")
})

// ── Group (notification chat ordering) ──
const G = load("notification/Group.js", ["flips", "newestFirst"])
const kde = body => ({ appName: "KDE Connect", desktopEntry: "org.kde.kdeconnect.daemon", summary: "Messenger", body })
// Lines as NotifBody gets them: formatted body split on <br>.
const split = body => body.split(/\n|<br\s*\/?>/i).map(l => l.trim()).filter(Boolean)

console.log("Group")
test("flips: Messenger group body (sender blocks)", () => {
    assert.equal(G.flips(kde("Nhà mình: <b>Thắm</b>\nmột<br/>hai<br/><b>Trang</b>\nba")), true)
})
test("flips: 1:1 body with name on first line only", () => {
    assert.equal(G.flips(kde("Giang: một<br/>hai")), true)
})
test("flips: not for single line, unprefixed, or non-KDE", () => {
    assert.equal(G.flips(kde("Thu Trang: A mang xg đi")), false)
    assert.equal(G.flips(kde("plain first\nplain second")), false)
    assert.equal(G.flips({ appName: "Thunderbird", summary: "Mail", body: "From: a\nTo: b" }), false)
})
test("newestFirst: group blocks reversed, headers kept above their lines", () => {
    const body = "Nhà mình: <b>Thắm</b>\nmột<br/>hai<br/><b>Trang</b>\nba<br/><b>Thắm</b>\nbốn<br/>Ok"
    assert.deepEqual(G.newestFirst(split(body)),
        ["Nhà mình: <b>Thắm</b>", "Ok", "bốn", "<b>Trang</b>", "ba", "<b>Thắm</b>", "hai", "một"])
})
test("newestFirst: 1:1 keeps name on top line", () => {
    assert.deepEqual(G.newestFirst(["Giang: một", "hai"]), ["Giang: hai", "một"])
})
test("newestFirst: every line prefixed is a plain reverse", () => {
    assert.deepEqual(G.newestFirst(["A: một", "B: hai"]), ["B: hai", "A: một"])
})
test("newestFirst: single sender block", () => {
    assert.deepEqual(G.newestFirst(["Nhà mình: <b>Trang</b>", "Sent a photo.", "Sent 2 photos."]),
        ["Nhà mình: <b>Trang</b>", "Sent 2 photos.", "Sent a photo."])
})

// ── Mirror (Ferdium + KDE Connect duplicate matching) ──
const M = load("notification/Mirror.js", ["parse", "matches", "latestEntries", "sendersMatch", "isRecall",
    "cachedMatch", "consumeMirror", "pruneMirrorStore", "isMediaOnly"])
const ferdium = (summary, body) => ({ appName: "Ferdium", summary, body })
const kdeN = (summary, body) => ({ appName: "KDE Connect", summary, body })

console.log("Mirror")
test("Zalo group cumulative body matches newest Ferdium message only", () => {
    const f = ferdium("Nhóm: DEV LangTech", "Đỗ Thành Đạt: Đến thời điểm này người còn code tay từng dòng được gọi là nghệ nhân code")
    const k = kdeN("Zalo", "Group:\u00a0DEV LangTech: Đỗ Thành Đạt: [Link] https://x.test/p/<br/>Đỗ Thành Đạt: Đến thời điểm này người còn code tay từng dòng được gọi là nghệ nhân code")
    const pk = M.parse(k)
    assert.equal(M.matches(M.parse(f), pk), true)
    // Old line already relayed in the cumulative body must not match a new
    // notification and suppress it.
    const oldLine = ferdium("Nhóm: DEV LangTech", "Đỗ Thành Đạt: [Link] https://x.test/p/")
    assert.equal(M.matches(M.parse(oldLine), pk), false)
    const entries = M.latestEntries(pk)
    assert.equal(entries.some((e) => e.core.indexOf("https://x.test") >= 0), false)
})
test("Zalo group report with newlines stays one message and matches when latest", () => {
    const report = "BÁO CÁO A1 · Ca sáng 29/12\n\n1. TIẾP NHẬN\n- Cuộc chat khách thật: 1\n\nBản đầy đủ: https://agent.test/r?d=1"
    const conv = "[lmc] test a1 gửi báo cáo zalo"
    const f = ferdium("Nhóm: [LMC] Test A1 gửi báo cáo zalo", "Phương Linh: [Link] " + report)
    const k = kdeN("Zalo", "Group:\u00a0[LMC] Test A1 gửi báo cáo zalo: Phương Linh: [Link] " + report)
    const pk = M.parse(k)
    const variant = pk.variants.find((v) => v.conv === conv)
    assert.ok(variant)
    assert.equal(variant.msgs.length, 1)
    assert.equal(M.matches(M.parse(f), pk), true)
    // Adding a newer line makes only that newer line matchable.
    const newer = "Phương Linh: TỔNG HỢP A1 · Ca sáng 29/12"
    const pk2 = M.parse(kdeN("Zalo", "Group:\u00a0[LMC] Test A1 gửi báo cáo zalo: Phương Linh: [Link] " + report + "<br/>" + newer))
    const v2 = pk2.variants.find((v) => v.conv === conv)
    assert.equal(v2.msgs.length, 2)
    assert.equal(M.matches(M.parse(f), pk2), false)
    assert.equal(M.matches(M.parse(ferdium("Nhóm: [LMC] Test A1 gửi báo cáo zalo", newer)), pk2), true)
})
test("translated mention prefix matches; 📣 is not part of the sender", () => {
    const f = ferdium("Nhóm: [LMC] Test A1 gửi báo cáo zalo", "Niềm Lê nhắc đến bạn: @Kien ơi vụ thêm API Key của POS được chưa e")
    const k = kdeN("Zalo", "Group:\u00a0[LMC] Test A1 gửi báo cáo zalo: 📣- Niềm Lê mentioned you: @Kien ơi vụ thêm API Key của POS được chưa e")
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("Vietnamese mention-all suffix is stripped from Ferdium sender", () => {
    const f = ferdium("Nhóm: DEV LangTech", "Nguyễn Văn Nam nhắc cả nhóm: @All ae nhớ lịch tối mai nhé")
    const k = kdeN("Zalo", "Group:\u00a0DEV LangTech: Nguyễn Văn Nam: @Đỗ Thành Đạt Sắp tới anh em sẽ phải dựng 58 con agent đó<br/>📣- Nguyễn Văn Nam mentioned all: @All ae nhớ lịch tối mai nhé")
    assert.equal(M.latestEntries(M.parse(f))[0].sender, "nguyễn văn nam")
    assert.equal(M.latestEntries(M.parse(k))[0].sender, "nguyễn văn nam")
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("phone sender alias with extra display-name token matches", () => {
    const conv = "[LMC] Test A1 gửi báo cáo zalo"
    const core = "[Link] BÁO CÁO A1 · Ca sáng 31/12"
    const f = ferdium("Nhóm: " + conv, "Phương Linh: " + core)
    const k = kdeN("Zalo", "Group:\u00a0" + conv + ": Phương Linh Lmt: " + core)
    assert.equal(M.sendersMatch("phương linh", "phương linh lmt"), true)
    assert.equal(M.sendersMatch("phương linh lmt", "phương linh"), true)
    assert.equal(M.sendersMatch("phương linh", "phương linhh"), false)
    assert.equal(M.sendersMatch("lê an", "lê an lmt"), true)
    assert.equal(M.sendersMatch("hà", "hà anh"), false)
    assert.equal(M.sendersMatch("hà an", "hà anh"), false)
    assert.equal(M.sendersMatch("phương", "phương linh"), false)
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("recall/revert status notifications are detected and dropped", () => {
    assert.equal(M.isRecall(ferdium("Nhóm: X", "A: Tin nhắn đã được thu hồi")), true)
    assert.equal(M.isRecall(kdeN("Zalo", "Group:\u00a0X: A: Tin nhắn đã được thu hồi")), true)
    assert.equal(M.isRecall(ferdium("Quân", "Tin nhắn đã được thu hồi")), true)
    assert.equal(M.isRecall(kdeN("Zalo", "Group:\u00a0X: A: hello<br/>A: Tin nhắn đã bị thu hồi")), true)
    assert.equal(M.isRecall(ferdium("Quân", "Message has been recalled")), true)
    assert.equal(M.isRecall(ferdium("Quân", "Tin nhắn bị thu hồi")), true)
    assert.equal(M.isRecall(ferdium("Quân", "Unsent message")), true)
    assert.equal(M.isRecall(kdeN("Zalo", "Quân: revert message")), true)
    assert.equal(M.isRecall(kdeN("Zalo", "Group:\u00a0X: Tin nhắn đã được thu hồi")), true)
    assert.equal(M.isRecall(ferdium("Nhóm: X", "Tin nhắn đã được thu hồi")), true)
    // A real message (or cumulative body whose newest message is real) stays.
    assert.equal(M.isRecall(ferdium("Quân", "hello")), false)
    assert.equal(M.isRecall(kdeN("Zalo", "Group:\u00a0X: A: Tin nhắn đã được thu hồi<br/>A: hello")), false)
    assert.equal(M.isRecall(ferdium("Quân", "Tin nhắn đã được thu hồi nhưng mà vẫn còn")), false)
})
test("mirror store consumes once but tolerates immediate relay re-posts", () => {
    const store = Object.create(null)
    store["ok"] = [{ t: 100, app: "Ferdium", sender: "a", conv: "x" }]
    const entries = [{ conv: "x", sender: "a", core: "ok" }]
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 110, 900), true)
    assert.equal(store["ok"][0].used, 110)
    // New relay object/replaces_id re-posting the same text within grace.
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 150, 900), true)
    // After the grace period the same text is allowed through again.
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 111 + 121, 900), false)
    // A genuinely repeated message stored after that is matched once.
    store["ok"].push({ t: 400, app: "Ferdium", sender: "a", conv: "x" })
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 410, 900), true)
})
test("cached mirror body expires with the reuse grace, not the whole window", () => {
    const entries = [{ conv: "x", sender: "linh", core: "ok" }]
    const cache = { entries, t: 100 }
    assert.equal(M.cachedMatch(cache, entries, 200, 900), true)
    assert.equal(M.cachedMatch(cache, entries, 100 + 121, 900), false)
    assert.equal(M.cachedMatch(cache, [{ conv: "x", sender: "linh", core: "new" }], 200, 900), false)
})
test("consumeMirror pairs a relay with the newest matching arrival", () => {
    const store = Object.create(null)
    store["ok"] = [
        { t: 0, app: "Ferdium", sender: "a", conv: "x" },
        { t: 800, app: "Ferdium", sender: "a", conv: "x" }
    ]
    const entries = [{ conv: "x", sender: "a", core: "ok" }]
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 810, 900), true)
    assert.equal(store["ok"][1].used, 810)
    assert.equal(store["ok"][0].used, undefined)
    // After grace, the newer stored entry is already used, so a real repeat passes.
    assert.equal(M.consumeMirror(store, entries, "KDE Connect", 1000, 900), false)
})
test("mirror prune drops expired entries and caps the store", () => {
    const store = Object.create(null)
    store["old"] = [{ t: 100, app: "Ferdium", sender: "a", conv: "x" }]
    store["used"] = [{ t: 100, used: 110, app: "Ferdium", sender: "a", conv: "x" }]
    store["fresh"] = [{ t: 500, app: "Ferdium", sender: "a", conv: "x" }]
    M.pruneMirrorStore(store, 1001, 900, 2000, 1500)
    assert.equal(store["old"], undefined)
    assert.equal(store["used"], undefined)
    assert.equal(store["fresh"].length, 1)

    const capped = Object.create(null)
    capped["a"] = [
        { t: 100, used: 800, app: "Ferdium", sender: "s", conv: "x" },
        { t: 400, app: "Ferdium", sender: "s", conv: "x" },
        { t: 500, app: "Ferdium", sender: "s", conv: "x" }
    ]
    M.pruneMirrorStore(capped, 850, 900, 2, 2)
    assert.equal(capped["a"].length, 2)
    assert.equal(capped["a"][0].t, 400)  // evicted by arrival time, not used time
    assert.equal(capped["a"][1].t, 500)
})
test("mirror window covers KDE relay delays of minutes", () => {
    const qml = readFileSync(join(root, "providers/NotifData.qml"), "utf8")
    const m = qml.match(/property int mirrorWindowSec:\s*(\d+)/)
    assert.ok(m, "mirrorWindowSec declaration missing")
    assert.ok(Number(m[1]) >= 600, `mirrorWindowSec=${m[1]} too short for phone relay delays`)
    assert.match(qml, /Mirror\.cachedMatch\(/)
    assert.match(qml, /Mirror\.consumeMirror\(/)
    assert.match(qml, /notif\._mirrorEntries = \{ entries: entries, t: now \}/)
    assert.equal((qml.match(/Mirror\.isRecall\(notif\)/g) || []).length >= 3, true)
    assert.match(qml, /if \(Mirror\.isRecall\(notif\)\) \{\s*notif\.tracked = false\s*watchReplacement\(notif\)/)
    assert.equal((qml.match(/Mirror\.isMediaOnly\(notif\)/g) || []).length >= 2, true)
    assert.match(qml, /Mirror\.isMediaOnly\(notif\)[\s\S]{0,60}related = null/)
})
test("direct message with trailing phone [Photo] marker matches Ferdium body", () => {
    const f = ferdium("Quân", "a ơi cái khúc này nó đang bị lỗi e thay ảnh mới rồi á a ạ")
    const k = kdeN("Zalo", "Quân: a ơi cái khúc này nó đang bị lỗi e thay ảnh mới rồi á a ạ\n[Photo] ")
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("direct message body containing colon still matches summary sender", () => {
    assert.equal(M.matches(M.parse(ferdium("Quân", "Note: buy milk")), M.parse(kdeN("Zalo", "Quân: Note: buy milk"))), true)
    assert.equal(M.matches(M.parse(ferdium("Quân", "a ơi khúc này: lỗi rồi")), M.parse(kdeN("Zalo", "Quân: a ơi khúc này: lỗi rồi"))), true)
})
test("media-only notifications normalize to one comparable token", () => {
    const f = M.parse(ferdium("Quân", "[Photo]"))
    const k = M.parse(kdeN("Zalo", "Quân: [Photo]"))
    assert.equal(M.latestEntries(f).length, 1)
    assert.equal(M.latestEntries(f)[0].core, "[media]")
    assert.equal(M.latestEntries(k)[0].core, "[media]")
    assert.equal(M.matches(f, k), true)
})
test("marker kinds stay distinct and emoji-decorated markers still classify", () => {
    const photo = M.parse(ferdium("Quân", "[Photo]"))
    const link = M.parse(ferdium("Quân", "[Link]"))
    const contact = M.parse(ferdium("Quân", "[Contact]"))
    assert.equal(M.latestEntries(link)[0].core, "[link]")
    assert.equal(M.latestEntries(contact)[0].core, "[contact]")
    assert.equal(M.matches(photo, link), false)
    assert.equal(M.matches(photo, contact), false)
    for (const body of ["📷 [Photo]", "[Photo] 📷", "🖼 [Hình ảnh]", "📷"]) {
        const p = M.parse(ferdium("Quân", body))
        assert.equal(M.latestEntries(p)[0].core, "[media]", body)
    }
})
test("caption markers normalize in either emoji/marker order", () => {
    for (const body of ["[Photo] 📷 hello", "📷 [Photo] hello", "hello\n[Photo] 📷", "hello\n📷 [Photo]"]) {
        const p = M.parse(ferdium("Quân", body))
        assert.equal(M.latestEntries(p)[0].core, "hello", body)
    }
    assert.equal(
        M.matches(M.parse(ferdium("Quân", "[Photo] 📷 hello")), M.parse(kdeN("Zalo", "Quân: hello\n[Photo] 📷"))),
        true
    )
})
test("literal Label: [Photo] in direct chat still matches mirror", () => {
    assert.equal(
        M.matches(M.parse(ferdium("Quân", "Note: [Photo]")), M.parse(kdeN("Zalo", "Quân: Note: [Photo]"))),
        true
    )
})
test("media-only detection survives colon in KDE group name", () => {
    const conv = "[LMC] Test: A1"
    const f = ferdium("Nhóm: " + conv, "A: [Photo]")
    const k = kdeN("Zalo", "Group:\u00a0" + conv + ": A: [Photo]")
    assert.equal(M.isMediaOnly(f), true)
    assert.equal(M.isMediaOnly(k), true)
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("consecutive media-only notifications stay distinct for one-to-one pairing", () => {
    const conv = "LMC|| SALES x BCN LEAD"
    const photo = (id) => ({ id, appName: "Ferdium", summary: "Nhóm: " + conv, body: "Diễm Linh Bùi: [Hình ảnh] " })
    assert.equal(M.isMediaOnly(photo(1)), true)
    assert.equal(M.isMediaOnly(ferdium(conv, "Diễm: hello")), false)
    // Both photos stored; one KDE relay consumes only the newest stored photo.
    const store = Object.create(null)
    for (const n of [photo(1), photo(2)]) {
        for (const e of M.latestEntries(M.parse(n))) {
            (store[e.core] || (store[e.core] = [])).push({ t: 100, app: "Ferdium", sender: e.sender, conv: e.conv })
        }
    }
    const k = M.parse(kdeN("Zalo", "Group:\u00a0" + conv + ": Diễm Linh Bùi: [Photos]"))
    assert.equal(M.consumeMirror(store, M.latestEntries(k), "KDE Connect", 102, 900), true)
    assert.equal(store["[media]"][0].used, undefined)
    assert.equal(store["[media]"][1].used, 102)
})
test("KDE cumulative photo update mirrors the separate Ferdium photo", () => {
    const conv = "LMC|| SALES x BCN LEAD"
    const f = ferdium("Nhóm: " + conv, "Diễm Linh Bùi: [Hình ảnh] ")
    const k = kdeN("Zalo", "Group:\u00a0" + conv + ": 📣- Diễm Linh Bùi mentioned you: [Link] https://erp.hbrholdings.vn/langmaster/data-sharing-plan/detail/57\n\nảnh 1\n\nảnh 2<br/>Diễm Linh Bùi: [Photos] ")
    assert.equal(M.latestEntries(M.parse(f))[0].core, "[media]")
    assert.equal(M.latestEntries(M.parse(k)).some((e) => e.core === "[media]"), true)
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("KDE group continuation chunk inherits previous sender", () => {
    const k = M.parse(kdeN("Zalo", "Group: X: A: một<br/>hai tiếp"))
    assert.equal(M.matches(M.parse(ferdium("Nhóm: X", "A: hai tiếp")), k), true)
})

test("messages separated by raw newlines each match", () => {
    const k = M.parse(kdeN("Zalo", "Group:\u00a0X: A: một\nB: hai"))
    assert.equal(M.matches(M.parse(ferdium("Nhóm: X", "A: một")), k), false)
    assert.equal(M.matches(M.parse(ferdium("Nhóm: X", "B: hai")), k), true)
})
test("same text in another conversation, sender, or app does not match", () => {
    const f = ferdium("Nhóm: X", "A: ok")
    assert.equal(M.matches(M.parse(f), M.parse(kdeN("Zalo", "Group:\u00a0Y: A: ok"))), false)
    assert.equal(M.matches(M.parse(f), M.parse(kdeN("Zalo", "Group:\u00a0X: B: ok"))), false)
    assert.equal(M.matches(M.parse(f), M.parse({ appName: "Ferdium", summary: "Nhóm: X", body: "A: ok" })), false)
})
test("malformed large body with unclosed tags is handled quickly", () => {
    const start = Date.now()
    M.parse(kdeN("Zalo", "Quân: " + "<".repeat(100000)))
    assert.ok(Date.now() - start < 500)
})
test("non-Latin sender names preserved", () => {
    assert.equal(M.matches(M.parse(ferdium("王小明", "你好")), M.parse(kdeN("Zalo", "王小明: 你好"))), true)
})
test("KDE group name containing colon matches Ferdium summary", () => {
    const f = ferdium("Nhóm: [LMC] Test: A1", "A: một")
    const k = kdeN("Zalo", "Group: [LMC] Test: A1: A: một")
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})
test("astral HTML entities decode to full code points", () => {
    assert.equal(M.matches(M.parse(ferdium("Quân", "Lễ 😀")), M.parse(kdeN("Zalo", "Quân: Lễ &#x1F600;"))), true)
})
test("cumulative body over 16KB keeps newest message matchable", () => {
    const old = "A: " + "old ".repeat(5000)
    const pk = M.parse(kdeN("Zalo", "Group:\u00a0X: " + old + "<br/>B: new msg"))
    assert.equal(M.matches(M.parse(ferdium("Nhóm: X", "B: new msg")), pk), true)
    assert.equal(M.latestEntries(pk).some((e) => e.sender === "a"), false)
})
test("direct message over 16KB matches after prefix stripping", () => {
    const msg = "x".repeat(20000)
    assert.equal(M.matches(M.parse(ferdium("Quân", msg)), M.parse(kdeN("Zalo", "Quân: " + msg))), true)
})
test("marker-only chunks produce only the media token, never bogus sender cores", () => {
    const cases = [
        kdeN("Zalo", "Quân: [Photo]"),
        kdeN("Zalo", "Group:\u00a0X: A: [Photo]"),
        kdeN("Zalo", "Group:\u00a0X: A: hello<br/>[Photo]"),
        kdeN("Zalo", "Quân: hello<br/>[Photo]"),
        kdeN("Zalo", "Group:\u00a0X: A: hello<br/>A: [Photo]")
    ]
    for (const k of cases) {
        const pk = M.parse(k)
        const entries = M.latestEntries(pk)
        assert.equal(entries.some((e) => e.core === "a:" || e.core === "quân:" || e.core === "quân"), false)
        assert.equal(entries.some((e) => e.core === "[media]"), true)
        assert.equal(M.matches(M.parse(ferdium("Nhóm: X", "A: hello")), pk), false)
        assert.equal(M.matches(M.parse(ferdium("Quân", "hello")), pk), false)
    }
})
test("literal bracket text in message body is not stripped", () => {
    assert.equal(M.matches(M.parse(ferdium("Quân", "Look [Photo]")), M.parse(kdeN("Zalo", "Quân: Look"))), false)
    assert.equal(M.matches(M.parse(ferdium("Quân", "Look [Photo] more")), M.parse(kdeN("Zalo", "Quân: Look more"))), false)
})
test("direct multiline message with label-like second line stays matchable", () => {
    const f = ferdium("Quân", "hello\nNote: x")
    const k = kdeN("Zalo", "Quân: hello\nNote: x")
    assert.equal(M.matches(M.parse(f), M.parse(k)), true)
})

// ── LauncherLogic: file picker ──
console.log("LauncherLogic file picker")
test("browseSplit: folder and partly typed name", () => {
    assert.deepEqual(L.browseSplit("~/Games/po"), { dir: "~/Games/", part: "po" })
    assert.deepEqual(L.browseSplit("/storage/ssd/"), { dir: "/storage/ssd/", part: "" })
    assert.deepEqual(L.browseSplit("/"), { dir: "/", part: "" })
    assert.deepEqual(L.browseSplit("~/Path of exile/x"), { dir: "~/Path of exile/", part: "x" })
})
test("browseSplit: ~ without a slash looks in home", () => {
    assert.deepEqual(L.browseSplit("~"), { dir: "~/", part: "" })
    assert.deepEqual(L.browseSplit("~Dow"), { dir: "~/", part: "Dow" })
})
test("browseParent", () => {
    assert.equal(L.browseParent("~/Games/poe/"), "~/Games/")
    assert.equal(L.browseParent("~/Games/"), "~/")
    assert.equal(L.browseParent("/storage/"), "/")
    assert.equal(L.browseParent("~/"), "")
    assert.equal(L.browseParent("/"), "")
})
test("browseParse: listing", () => {
    const r = L.browseParse("ok\t~/Games/\nd\tpoe\nf\tsetup.exe\nf\ta\tb.exe\n")
    assert.equal(r.ok, true)
    assert.equal(r.dir, "~/Games/")
    assert.deepEqual(r.items, [{ name: "poe", dir: true }, { name: "setup.exe", dir: false },
                               { name: "a\tb.exe", dir: false }])
})
test("browseParse: failure, tab in the folder name, garbage", () => {
    assert.deepEqual(L.browseParse("fail\t/nope/\n"), { ok: false, dir: "/nope/", items: [] })
    assert.equal(L.browseParse("ok\t/a\tb/\n").dir, "/a\tb/")
    assert.equal(L.browseParse(""), null)
    assert.equal(L.browseParse("something else\n"), null)
})
test("browseFilter: splits, hides dot files, sorts", () => {
    const items = [{ name: "zeta", dir: true }, { name: ".cache", dir: true }, { name: "Alpha", dir: true },
                   { name: "b.exe", dir: false }, { name: "A.AppImage", dir: false }, { name: ".x.exe", dir: false }]
    const r = L.browseFilter(items, "")
    assert.deepEqual(r.dirs.map(d => d.name), ["Alpha", "zeta"])
    assert.deepEqual(r.files.map(f => f.name), ["A.AppImage", "b.exe"])
    assert.deepEqual(L.browseFilter(items, ".").dirs.map(d => d.name), [".cache"])
    assert.deepEqual(L.browseFilter(items, ".x").files.map(f => f.name), [".x.exe"])
})
test("browseFilter: accent-insensitive, prefix matches first", () => {
    const items = [{ name: "My Games", dir: true }, { name: "Games", dir: true }, { name: "Trò chơi", dir: true }]
    assert.deepEqual(L.browseFilter(items, "gam").dirs.map(d => d.name), ["Games", "My Games"])
    assert.deepEqual(L.browseFilter(items, "tro").dirs.map(d => d.name), ["Trò chơi"])
    assert.deepEqual(L.browseFilter(items, "zzz"), { files: [], dirs: [] })
})

test("groupTodos: local todos first, then Lark items, each group headed once", () => {
    const rows = T.groupTodos([td({ id: 1, lark_id: "r1" }), td({ id: 2 }), td({ id: 3, lark_id: "r2", done: 1 }), td({ id: 4 })])
    assert.deepEqual(rows.map(r => [r.id, r.group_head]), [[2, "Todo · 2"], [4, ""], [1, "Lark · 1"], [3, ""]])
})
test("groupTodos: no headers when nothing came from Lark; no empty Todo group", () => {
    assert.deepEqual(T.groupTodos([td({ id: 1 }), td({ id: 2 })]).map(r => r.group_head), ["", ""])
    assert.deepEqual(T.groupTodos([td({ id: 1, lark_id: "r1" })]).map(r => r.group_head), ["Lark · 1"])
    assert.deepEqual(T.groupTodos([]), [])
})
test("groupTodos does not modify its input", () => {
    const a = td({ id: 1, lark_id: "r1" })
    T.groupTodos([a])
    assert.equal("group_head" in a, false)
})

// ── LarkLogic ──
const K = load("todo/LarkLogic.js", ["fold", "filterOrders", "validOrderForm", "dateMs", "taskFields", "orderFields", "parseReview", "msToKey", "planSync"])
const larkOrders = [
    { id: "r1", title: "Thêm banner sinh nhật ở website", bu: "Langmaster", project: "Website", status: "L4. Đang code" },
    { id: "r2", title: "Order Writing Xpert ver 2", bu: "LangGo", project: "", status: "L7. Chờ nghiệm thu" },
    { id: "r3", title: "Check logic mở lớp", bu: "Langmaster", project: "Cổng đào tạo", status: "L4. Đang code" }]

console.log("LarkLogic")
test("fold strips diacritics and đ", () => {
    assert.equal(K.fold("Cổng ĐÀO tạo"), "cong dao tao")
})
test("filterOrders: accent-insensitive, all words, any field", () => {
    assert.deepEqual(K.filterOrders(larkOrders, "sinh nhat").map(o => o.id), ["r1"])
    assert.deepEqual(K.filterOrders(larkOrders, "langmaster dao tao").map(o => o.id), ["r3"])
    assert.deepEqual(K.filterOrders(larkOrders, "  ").map(o => o.id), ["r1", "r2", "r3"])
    assert.deepEqual(K.filterOrders(larkOrders, "zzz"), [])
})
test("validOrderForm needs title, BU and project", () => {
    assert.equal(K.validOrderForm("a", "HBR", "ERP"), true)
    assert.equal(K.validOrderForm(" ", "HBR", "ERP"), false)
    assert.equal(K.validOrderForm("a", "", "ERP"), false)
    assert.equal(K.validOrderForm("a", "HBR", ""), false)
})
test("dateMs is local midnight", () => {
    assert.equal(K.dateMs(20261116), new Date(2026, 10, 16).getTime())
})
test("taskFields: both dates equal, note optional", () => {
    const ms = new Date(2026, 10, 16).getTime()
    assert.deepEqual(K.taskFields("Fix bug", "see log", 20261116, "recA"), {
        "Công việc": "Fix bug", "Order": ["recA"],
        "Ngày thực hiện": ms, "Ngày bắt đầu task": ms,
        "Kết quả cuối ngày": "Chờ code", "Link issue": "see log" })
    assert.equal("Link issue" in K.taskFields("Fix bug", "  ", 20261116, "recA"), false)
})
test("orderFields: fixed status / kind / priority", () => {
    assert.deepEqual(K.orderFields(" New order ", "LangGo", "ERP", 1794502800000), {
        "Tiêu đề order": "New order", "BU order": "LangGo", "Loại dự án": "ERP",
        "Ngày order": 1794502800000,
        "Trạng thái": "L4. Đang code", "Phân loại": "Order mới", "Ưu tiên": "Medium" })
})

test("parseReview: plain, fenced, chatty, invalid", () => {
    assert.deepEqual(K.parseReview('{"title":"Sửa lỗi A","content":"x"}'), { title: "Sửa lỗi A", content: "x" })
    assert.deepEqual(K.parseReview('Đây:\n```json\n{"title":" Sửa  lỗi A ","content":" x\\ny "}\n```\n'),
                     { title: "Sửa lỗi A", content: "x\ny" })
    assert.deepEqual(K.parseReview('{"title":"T"}'), { title: "T", content: "" })
    assert.equal(K.parseReview('{"title":"  ","content":"x"}'), null)
    assert.equal(K.parseReview("sorry, I can't"), null)
    assert.equal(K.parseReview('{"title":"T","content":'), null)
})
test("parseReview caps title at 200 and content at 4000 chars", () => {
    const r = K.parseReview(JSON.stringify({ title: "a".repeat(300), content: "b".repeat(5000) }))
    assert.equal(r.title.length, 200)
    assert.equal(r.content.length, 4000)
})

test("msToKey: local calendar day of a timestamp", () => {
    assert.equal(K.msToKey(new Date(2026, 10, 17).getTime()), 20261117)
    assert.equal(K.msToKey(new Date(2026, 0, 5, 23, 59).getTime()), 20260105)
    assert.equal(K.msToKey(null), null)
})
const day = (d) => new Date(2026, 10, d).getTime()
const li = o => ({ id: "r1", kind: "task", title: "T", content: "", dateMs: null, created: day(16), done: false, ...o })
test("planSync: new open item becomes a todo and is marked seen", () => {
    const p = K.planSync([li({ id: "a", title: " Fix  A ", content: "note", dateMs: day(18) })], [], [], day(16), false)
    assert.deepEqual(p.add, [{ larkId: "a", title: "Fix A", content: "note", dueKey: 20261118 }])
    assert.deepEqual(p.seen, ["a"])
    assert.deepEqual(p.done, [])
})
test("planSync: orders are prefixed, seen items and finished items are not added", () => {
    const p = K.planSync([li({ id: "o", kind: "order", title: "Banner" }), li({ id: "s" }), li({ id: "d", done: true })],
                         ["s"], [], day(16), false)
    assert.deepEqual(p.add.map(a => [a.larkId, a.title]), [["o", "Order: Banner"]])
    assert.deepEqual(p.seen.slice().sort(), ["d", "o", "s"])
})
test("planSync: first run only takes items created since the cutoff, but remembers all", () => {
    const p = K.planSync([li({ id: "old", created: day(10) }), li({ id: "new", created: day(16) + 5 })], [], [], day(16), true)
    assert.deepEqual(p.add.map(a => a.larkId), ["new"])
    assert.deepEqual(p.seen.slice().sort(), ["new", "old"])
    // later runs: an old task that only now got assigned is new to us
    assert.deepEqual(K.planSync([li({ id: "old2", created: day(1) })], ["new", "old"], [], day(16), false).add.length, 1)
})
test("planSync: finished on Lark ticks the linked open todo, nothing else", () => {
    const todos = [{ id: 7, lark_id: "a", done: 0 }, { id: 8, lark_id: "b", done: 1 }, { id: 9, lark_id: null, done: 0 },
                   { id: 10, lark_id: "c", done: 0 }]
    const p = K.planSync([li({ id: "a", done: true }), li({ id: "b", done: true }), li({ id: "c" })],
                         ["a", "b", "c"], todos, day(16), false)
    assert.deepEqual(p.done, [7])
    assert.deepEqual(p.add, [])
})
test("planSync: a task and its order (same order id) become one Task/Order todo", () => {
    const p = K.planSync([li({ id: "o1", kind: "order", title: "Thêm  banner", content: "order note" }),
                          li({ id: "t1", title: "[Langmaster] banner web", orderId: "o1", dateMs: day(18) }),
                          li({ id: "t2", title: "Việc khác", orderId: "oX" })], [], [], day(16), false)
    assert.deepEqual(p.add, [
        { larkId: "t1", title: "Task/Order: Thêm banner", content: "order note", dueKey: 20261118 },
        { larkId: "t2", title: "Việc khác", content: "", dueKey: null }])
    assert.deepEqual(p.seen.slice().sort(), ["o1", "t1", "t2"])
    assert.deepEqual(p.rename, [])
})
test("planSync: same title but different order ids stay separate", () => {
    const p = K.planSync([li({ id: "o1", kind: "order", title: "X" }), li({ id: "t1", title: "X", orderId: "o9" })],
                         [], [], day(16), false)
    assert.deepEqual(p.add.map(a => a.title), ["Order: X", "X"])
})
test("planSync: several tasks of one order collapse into one todo linked to the order", () => {
    const p = K.planSync([li({ id: "t1", title: "Làm API", orderId: "o1", dateMs: day(20), content: "a" }),
                          li({ id: "o1", kind: "order", title: "Dự án A", content: "mô tả" }),
                          li({ id: "t2", title: "Làm UI", orderId: "o1", dateMs: day(18) })], [], [], day(16), false)
    assert.deepEqual(p.add, [{ larkId: "o1", title: "Task/Order: Dự án A",
                               content: "mô tả\n\n- Làm API\n- Làm UI", dueKey: 20261118 }])
    // two tasks of an order that is not assigned to the user: still one todo
    const q = K.planSync([li({ id: "t1", title: "Làm API", orderId: "o7" }), li({ id: "t2", title: "Làm UI", orderId: "o7" })],
                         [], [], day(16), false)
    assert.deepEqual(q.add, [{ larkId: "o7", title: "Task/Order: Làm API", content: "- Làm API\n- Làm UI", dueKey: null }])
})
test("planSync: a member arriving later joins the existing todo instead of adding one", () => {
    const todos = [{ id: 5, lark_id: "o1", done: 0, title: "Order: Thêm banner" }]
    const items = [li({ id: "o1", kind: "order", title: "Thêm banner" }), li({ id: "t1", title: "banner", orderId: "o1" })]
    const p = K.planSync(items, ["o1"], todos, day(16), false)
    assert.deepEqual(p.add, [])
    assert.deepEqual(p.rename, [{ id: 5, title: "Task/Order: Thêm banner" }])
    assert.deepEqual(p.seen.slice().sort(), ["o1", "t1"])
    // a second task later: the todo is already labelled, nothing to do
    todos[0].title = "Task/Order: Thêm banner"
    const r = K.planSync(items.concat([li({ id: "t2", title: "x", orderId: "o1" })]), ["o1", "t1"], todos, day(16), false)
    assert.deepEqual([r.add, r.rename], [[], []])
    // ... also when the existing todo hangs on a sibling task
    const s2 = K.planSync([li({ id: "t1", title: "a", orderId: "o5" }), li({ id: "t2", title: "b", orderId: "o5" })],
                          ["t1"], [{ id: 6, lark_id: "t1", done: 0, title: "a" }], day(16), false)
    assert.deepEqual([s2.add, s2.rename], [[], [{ id: 6, title: "Task/Order: a" }]])
})
test("planSync: finished members do not count; a known order without a todo still groups", () => {
    const a = K.planSync([li({ id: "o1", kind: "order", title: "X", done: true }), li({ id: "t1", title: "T", orderId: "o1" })],
                         [], [], day(16), false)
    assert.deepEqual(a.add.map(x => x.title), ["T"])
    // order was skipped earlier (backlog / deleted locally), its task is newly assigned now
    const b = K.planSync([li({ id: "o1", kind: "order", title: "X" }), li({ id: "t1", title: "T", orderId: "o1" })],
                         ["o1"], [], day(16), false)
    assert.deepEqual(b.add.map(x => [x.larkId, x.title]), [["t1", "Task/Order: X"]])
})

test("planSync: a todo whose Lark record was deleted is removed, others stay", () => {
    const todos = [{ id: 1, lark_id: "gone", done: 0, title: "a" }, { id: 2, lark_id: "gone2", done: 1, title: "b" },
                   { id: 3, lark_id: "kept", done: 0, title: "c" }, { id: 4, lark_id: null, done: 0, title: "d" }]
    const p = K.planSync([li({ id: "kept" })], ["gone", "gone2", "kept"], todos, day(16), false, ["gone", "gone2", "nope"])
    assert.deepEqual(p.remove, [1, 2])
    assert.deepEqual([p.add, p.done], [[], []])
    assert.deepEqual(K.planSync([], [], todos, day(16), false).remove, [])
})

test("planSync: 'đang code' state follows the linked Lark record", () => {
    const todos = [{ id: 1, lark_id: "a", done: 0, title: "a", lark_coding: 0 },
                   { id: 2, lark_id: "b", done: 0, title: "b", lark_coding: 1 },
                   { id: 3, lark_id: "c", done: 0, title: "c", lark_coding: 1 },
                   { id: 4, lark_id: "zz", done: 0, title: "not in this page", lark_coding: 1 }]
    const p = K.planSync([li({ id: "a", coding: true }), li({ id: "b", coding: false }), li({ id: "c", coding: true })],
                         ["a", "b", "c"], todos, day(16), false)
    assert.deepEqual(p.coding, [{ id: 1, coding: true }, { id: 2, coding: false }])
    // new items carry their state
    const q = K.planSync([li({ id: "n", coding: true }), li({ id: "m" })], [], [], day(16), false)
    assert.deepEqual(q.add.map(a => [a.larkId, !!a.coding]), [["n", true], ["m", false]])
})

test("planSync: items without a title are skipped but remembered; seen list keeps old ids", () => {
    const p = K.planSync([li({ id: "e", title: "  " })], ["gone"], [], day(16), false)
    assert.deepEqual(p.add, [])
    assert.deepEqual(p.seen.slice().sort(), ["e", "gone"])
})

// ── Ledger (notification style 02 Sổ helpers) ──
const Ledger = load("notification/Ledger.js", ["accentKey", "stampDate", "stampLabel"])
console.log("Ledger")
test("accentKey: app tones and urgent override", () => {
    assert.equal(Ledger.accentKey("Ferdium", 1), "blue")
    assert.equal(Ledger.accentKey("KDE Connect", 1), "teal")
    assert.equal(Ledger.accentKey(" kde connect ", 1), "teal")
    assert.equal(Ledger.accentKey("Gmail", 1), "red")
    assert.equal(Ledger.accentKey("gmail", 1), "red")
    assert.equal(Ledger.accentKey("Unknown", 1), "blue")
    assert.equal(Ledger.accentKey("KDE Connect", 2), "red")
    assert.equal(Ledger.accentKey("", 1), "blue")
})
test("notification chrome uses theme palette and radii", () => {
    const popup = read("notification/NotificationPopupCard.qml")
    const panel = read("notification/NotificationPanel.qml")
    const card = read("notification/NotificationCard.qml")
    assert.match(popup, /color: theme\.panelColor/)
    assert.match(popup, /radius: theme\.radiusXl/)
    assert.match(popup, /border\.color: theme\.surface0/)
    assert.match(popup, /radius: root\.theme\.radiusSm/)
    assert.match(panel, /PanelBackground \{\s*anchors\.fill: parent\s*theme: root\.theme/)
    assert.match(card, /radius: root\.theme\.radiusSm/)
    assert.doesNotMatch(popup + panel + card, /#[0-9a-fA-F]{6}/)
})
test("stampDate formats day/month and handles missing time", () => {
    assert.equal(Ledger.stampDate(0), "")
    const t = Math.floor(new Date(2026, 11, 31, 9, 5).getTime() / 1000)
    assert.equal(Ledger.stampDate(t), "31/12")
})
test("stampLabel shows HH:mm today and dd/MM on older days", () => {
    const now = Math.floor(new Date(2026, 11, 31, 23, 0).getTime() / 1000)
    const today = Math.floor(new Date(2026, 11, 31, 9, 5).getTime() / 1000)
    const older = Math.floor(new Date(2026, 10, 29, 8, 3).getTime() / 1000)
    assert.equal(Ledger.stampLabel(0, now), "")
    assert.equal(Ledger.stampLabel(today, now), "09:05")
    assert.equal(Ledger.stampLabel(older, now), "29/11")
})

// ── BarOrder ──
const BO = load("common/BarOrder.js", ["defaults", "normalize", "isDefault", "move", "reorder"])
const barItems = [{ key: "mpris" }, { key: "stats" }, { key: "weather" }, { key: "todo" }]

console.log("BarOrder")
test("empty or unknown orders resolve to the default widget list", () => {
    assert.deepEqual(BO.normalize([], barItems), ["mpris", "stats", "weather", "todo"])
    assert.deepEqual(BO.normalize(["weather", "ghost", "weather", "mpris"], barItems),
                     ["weather", "mpris", "stats", "todo"])
    assert.equal(BO.isDefault([], barItems), true)
    assert.equal(BO.isDefault(["mpris", "stats", "weather", "todo"], barItems), true)
    assert.equal(BO.isDefault(["stats", "mpris", "weather", "todo"], barItems), false)
})
test("move swaps one step and clamps at the ends", () => {
    const order = ["mpris", "stats", "weather", "todo"]
    assert.deepEqual(BO.move(order, "stats", -1), ["stats", "mpris", "weather", "todo"])
    assert.deepEqual(BO.move(order, "weather", 1), ["mpris", "stats", "todo", "weather"])
    assert.deepEqual(BO.move(order, "mpris", -1), order)
    assert.deepEqual(BO.move(order, "todo", 1), order)
    assert.deepEqual(BO.move(order, "missing", 1), order)
    assert.deepEqual(order, ["mpris", "stats", "weather", "todo"])
})
test("reorder places a widget before or after the drop target", () => {
    const order = ["mpris", "stats", "weather", "todo"]
    assert.deepEqual(BO.reorder(order, "weather", "mpris", false), ["weather", "mpris", "stats", "todo"])
    assert.deepEqual(BO.reorder(order, "mpris", "weather", true), ["stats", "weather", "mpris", "todo"])
    assert.deepEqual(BO.reorder(order, "stats", "stats", true), order)
    assert.deepEqual(BO.reorder(order, "gone", "stats", true), order)
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
