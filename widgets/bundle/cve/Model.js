// Pure helpers for the CVE watch widget. No I/O.
// Keeps rendering decisions small/testable and bounds untrusted text.

var MAX_ITEMS = 80
var MAX_TEXT = 260
var MAX_URL = 500

function clean(value, limit) {
  var text = value === undefined || value === null ? "" : String(value)
  text = text.replace(/[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/g, " ").replace(/\s+/g, " ").trim()
  if (limit > 0 && text.length > limit) text = text.slice(0, limit - 1).trim() + "\u2026"
  return text
}

function safeUrl(value) {
  var url = clean(value, MAX_URL)
  return url.indexOf("https://") === 0 ? url : ""
}

function sourceLabel(source) {
  var s = clean(source, 40)
  if (s === "cisa_kev") return "CISA KEV"
  if (s === "arch") return "Arch"
  if (s === "msrc") return "Microsoft"
  if (s === "ubuntu") return "Ubuntu"
  return s || "Source"
}

function severityLabel(severity) {
  var s = clean(severity, 20).toLowerCase()
  if (!s) return ""
  if (s === "exploited") return "EXPLOITED"
  return s.toUpperCase()
}

function parsePayload(raw) {
  if (raw === undefined || raw === null) return { ok: false, reason: "empty" }
  var text = String(raw)
  if (text.trim() === "") return { ok: false, reason: "empty" }
  var data
  try {
    data = JSON.parse(text)
  } catch (e) {
    return { ok: false, reason: "parse" }
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) return { ok: false, reason: "shape" }
  var items = Array.isArray(data.items) ? data.items : []
  var out = []
  for (var i = 0; i < items.length && out.length < MAX_ITEMS; i++) {
    var it = items[i]
    if (!it || typeof it !== "object" || Array.isArray(it)) continue
    var title = clean(it.title, MAX_TEXT)
    if (!title) continue
    var source = clean(it.source, 40)
    out.push({
      id: clean(it.id, 500),
      source: source,
      sourceName: clean(it.sourceName, 60) || sourceLabel(source),
      title: title,
      url: safeUrl(it.url),
      date: typeof it.date === "number" ? it.date : 0,
      dateText: clean(it.dateText, 20),
      severity: clean(it.severity, 20).toLowerCase(),
      summary: clean(it.summary, 300),
      isNew: it.isNew === true
    })
  }
  var sources = Array.isArray(data.sources) ? data.sources : []
  var sourceStatus = []
  for (var j = 0; j < sources.length && j < 10; j++) {
    var s = sources[j]
    if (!s || typeof s !== "object") continue
    sourceStatus.push({
      id: clean(s.id, 40),
      name: clean(s.name, 60),
      ok: s.ok === true,
      error: clean(s.error, 60)
    })
  }
  return {
    ok: true,
    items: out,
    sources: sourceStatus,
    fetchedAt: typeof data.fetchedAt === "number" ? data.fetchedAt : 0,
    fetchedAtText: clean(data.fetchedAtText, 20),
    newCount: typeof data.newCount === "number" ? data.newCount : 0,
    cached: data.cached === true,
    stale: data.stale === true
  }
}

function countNew(items) {
  var n = 0
  if (!Array.isArray(items)) return 0
  for (var i = 0; i < items.length; i++) if (items[i] && items[i].isNew === true) n++
  return n
}

function formatAge(fetchedAt) {
  if (!fetchedAt || typeof fetchedAt !== "number") return ""
  var sec = Math.floor(Date.now() / 1000) - Math.floor(fetchedAt)
  if (sec < 0) sec = 0
  if (sec < 60) return "just now"
  var min = Math.floor(sec / 60)
  if (min < 60) return String(min) + "m ago"
  var hr = Math.floor(min / 60)
  if (hr < 48) return String(hr) + "h ago"
  var d = Math.floor(hr / 24)
  return String(d) + "d ago"
}

function badgeText(count) {
  if (!count || count <= 0) return ""
  return count > 99 ? "99+" : String(count)
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = { clean: clean, safeUrl: safeUrl, parsePayload: parsePayload, countNew: countNew, formatAge: formatAge, badgeText: badgeText, severityLabel: severityLabel }
}
