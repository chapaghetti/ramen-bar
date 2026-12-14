// Pure helpers for the CVE watch widget. No I/O.
// Keeps rendering decisions small/testable and bounds untrusted text.

// Must stay >= the script's MAX_ITEMS_TOTAL so nothing is dropped before the
// OS filter runs (truncating first can starve a source whose items sort low).
var MAX_ITEMS = 200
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

function osLabel(os) {
  var s = clean(os, 20).toLowerCase()
  if (s === "linux") return "Linux"
  if (s === "windows") return "Windows"
  if (s === "multi") return "Multi-OS"
  return s ? s.toUpperCase() : "Other"
}

function osKey(os, source) {
  var s = clean(os, 20).toLowerCase()
  if (s === "linux" || s === "windows" || s === "multi") return s
  var src = clean(source, 40).toLowerCase()
  if (src === "arch" || src === "ubuntu") return "linux"
  if (src === "msrc") return "windows"
  if (src === "cisa_kev") return "multi"
  return "other"
}

function severityLabel(severity) {
  var s = clean(severity, 20).toLowerCase()
  if (!s) return ""
  if (s === "exploited") return "EXPLOITED"
  return s.toUpperCase()
}

function severityRank(severity) {
  var s = clean(severity, 20).toLowerCase()
  if (s === "critical") return 5
  if (s === "exploited") return 4
  if (s === "high") return 3
  if (s === "medium") return 2
  if (s === "low") return 1
  return 0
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
      os: osKey(it.os, source),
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

function filterItems(items, osFilter) {
  var out = []
  if (!Array.isArray(items)) return out
  var f = clean(osFilter, 20).toLowerCase() || "all"
  for (var i = 0; i < items.length; i++) {
    var it = items[i]
    if (!it) continue
    if (f === "all" || osKey(it.os) === f) out.push(it)
  }
  return out
}

function itemDate(item) {
  return (item && typeof item.date === "number") ? item.date : 0
}

function itemSeverity(item) {
  return severityRank(item ? item.severity : "")
}

function itemSource(item) {
  return String((item && item.source) || "")
}

// Deterministic tie-break: severity desc, date desc, source, id.
function compareDefault(a, b) {
  var sa = itemSeverity(a)
  var sb = itemSeverity(b)
  if (sb !== sa) return sb - sa
  var da = itemDate(a)
  var db = itemDate(b)
  if (db !== da) return db - da
  var srcA = itemSource(a)
  var srcB = itemSource(b)
  if (srcA < srcB) return -1
  if (srcA > srcB) return 1
  var idA = String((a && a.id) || "")
  var idB = String((b && b.id) || "")
  if (idA < idB) return -1
  if (idA > idB) return 1
  return 0
}

function isUnread(item) {
  return !!item && item.isNew === true
}

// True when the feed actually carries more than one severity level, i.e.
// severity sorting can visibly reorder the list.
function hasSeverityVariation(items) {
  if (!Array.isArray(items) || items.length < 2) return false
  var first = null
  for (var i = 0; i < items.length; i++) {
    var rank = itemSeverity(items[i])
    if (first === null) first = rank
    else if (rank !== first) return true
  }
  return false
}

function sortBySeverity(items) {
  var arr = Array.isArray(items) ? items.slice() : []
  arr.sort(compareDefault)
  return arr
}

function sortByDate(items) {
  var arr = Array.isArray(items) ? items.slice() : []
  arr.sort(function(a, b) {
    var da = itemDate(a)
    var db = itemDate(b)
    if (db !== da) return db - da
    return compareDefault(a, b)
  })
  return arr
}

// Unread first, then the usual severity/date ordering inside each group.
function sortByUnread(items) {
  var arr = Array.isArray(items) ? items.slice() : []
  arr.sort(function(a, b) {
    var ua = isUnread(a) ? 1 : 0
    var ub = isUnread(b) ? 1 : 0
    if (ub !== ua) return ub - ua
    return compareDefault(a, b)
  })
  return arr
}

function sortItems(items, sortMode) {
  var mode = clean(sortMode, 20).toLowerCase()
  if (mode === "date") return sortByDate(items)
  if (mode === "unread") return sortByUnread(items)
  return sortBySeverity(items)
}

function visibleItems(items, osFilter, sortMode) {
  return sortItems(filterItems(items, osFilter), sortMode)
}

function countNew(items) {
  var n = 0
  if (!Array.isArray(items)) return 0
  for (var i = 0; i < items.length; i++) if (items[i] && items[i].isNew === true) n++
  return n
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = { clean: clean, safeUrl: safeUrl, parsePayload: parsePayload, countNew: countNew, formatAge: formatAge, badgeText: badgeText, severityLabel: severityLabel, severityRank: severityRank, osLabel: osLabel, osKey: osKey, filterItems: filterItems, isUnread: isUnread, hasSeverityVariation: hasSeverityVariation, sortBySeverity: sortBySeverity, sortByDate: sortByDate, sortByUnread: sortByUnread, sortItems: sortItems, visibleItems: visibleItems }
}
