// Pure helpers for the Steam wishbar widget. No I/O.
// Treats remote/script output as untrusted and bounds rendered text.

var MAX_TEXT = 240;
var MAX_ITEMS = 4000;

function clean(value, limit) {
  var text = value === undefined || value === null ? "" : String(value);
  text = text.replace(/[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/g, " ").replace(/\s+/g, " ").trim();
  if (limit > 0 && text.length > limit) text = text.slice(0, limit - 1).trim() + "\u2026";
  return text;
}

function asInt(v, def) {
  if (typeof v === "number" && isFinite(v)) return Math.trunc(v);
  if (typeof v === "string" && /^-?\d+$/.test(v.trim())) {
    var n = parseInt(v.trim(), 10);
    if (isFinite(n)) return n;
  }
  return def === undefined ? 0 : def;
}

function formatNumber(n) {
  var x = asInt(n, 0);
  var sign = x < 0 ? "-" : "";
  var s = String(Math.abs(x));
  var out = "";
  for (var i = 0; i < s.length; i++) {
    var idx = s.length - i;
    out = s[i] + out;
    if (idx > 1 && idx % 3 === 1) out = "," + out;
  }
  // remove leading comma case not possible; simpler insert
  out = "";
  var count = 0;
  for (var j = s.length - 1; j >= 0; j--) {
    out = s[j] + out;
    count++;
    if (count % 3 === 0 && j > 0) out = "," + out;
  }
  return sign + out;
}

function signed(n) {
  var x = asInt(n, 0);
  if (x > 0) return "+" + formatNumber(x);
  return formatNumber(x);
}

function maxAbs(history) {
  var max = 1;
  if (!Array.isArray(history)) return 1;
  for (var i = 0; i < history.length; i++) {
    var v = history[i];
    var n = v && typeof v === "object" ? Math.abs(asInt(v.net, 0)) : 0;
    if (n > max) max = n;
  }
  return max;
}

function parsePayload(raw) {
  if (raw === undefined || raw === null) return { ok: false, reason: "empty" };
  var text = String(raw);
  if (text.trim() === "") return { ok: false, reason: "empty" };
  if (text.length > 2 * 1024 * 1024) return { ok: false, reason: "toolarge" };
  var data;
  try { data = JSON.parse(text); } catch (e) { return { ok: false, reason: "parse" }; }
  if (!data || typeof data !== "object" || Array.isArray(data)) return { ok: false, reason: "shape" };

  var history = [];
  if (Array.isArray(data.history)) {
    for (var i = 0; i < data.history.length && i < 60; i++) {
      var h = data.history[i];
      if (!h || typeof h !== "object") continue;
      history.push({
        date: clean(h.date, 20),
        net: asInt(h.net, 0),
        adds: asInt(h.adds, 0),
        deletes: asInt(h.deletes, 0),
        purchases: asInt(h.purchases, 0),
        gifts: asInt(h.gifts, 0)
      });
    }
  }

  var nextMilestone = null;
  if (data.nextMilestone && typeof data.nextMilestone === "object" && !Array.isArray(data.nextMilestone)) {
    nextMilestone = { value: asInt(data.nextMilestone.value, 0), isMajor: data.nextMilestone.isMajor === true };
  }
  var crossedMilestone = null;
  if (data.crossedMilestone && typeof data.crossedMilestone === "object" && !Array.isArray(data.crossedMilestone)) {
    crossedMilestone = { value: asInt(data.crossedMilestone.value, 0), isMajor: data.crossedMilestone.isMajor === true };
  }

  var config = {};
  if (data.config && typeof data.config === "object" && !Array.isArray(data.config)) {
    config = {
      appId: asInt(data.config.appId, 0),
      pollMinutes: asInt(data.config.pollMinutes, 15),
      soundEnabled: data.config.soundEnabled !== false,
      payoutMinimum: asInt(data.config.payoutMinimum, 1),
      jackpotAt: asInt(data.config.jackpotAt, 10),
      milestoneMode: clean(data.config.milestoneMode, 20) || "all",
      milestoneStart: asInt(data.config.milestoneStart, 100),
      configPath: clean(data.config.configPath, 300)
    };
  }

  return {
    ok: true,
    data: {
      ok: data.ok === true,
      error: clean(data.error, 60),
      message: clean(data.message, MAX_TEXT),
      appId: asInt(data.appId, 0),
      appName: clean(data.appName, 120),
      total: typeof data.total === "number" ? asInt(data.total, 0) : (data.total === null ? null : undefined),
      todayNet: asInt(data.todayNet, 0),
      net7: asInt(data.net7, 0),
      net30: asInt(data.net30, 0),
      history: history,
      fetchedAt: asInt(data.fetchedAt, 0),
      fetchedAtText: clean(data.fetchedAtText, 40),
      cached: data.cached === true,
      pendingDays: asInt(data.pendingDays, 0),
      delta: asInt(data.delta, 0),
      celebrate: data.celebrate === true,
      quiet: data.quiet === true,
      crossedMilestone: crossedMilestone,
      nextMilestone: nextMilestone,
      payoutMinimum: asInt(data.payoutMinimum, 1),
      jackpotAt: asInt(data.jackpotAt, 10),
      config: config,
      firstSeen: data.firstSeen === true
    }
  };
}

function errorKey(code) {
  var c = clean(code, 60);
  if (c === "missing_config") return "missingConfig";
  if (c === "missing_app_id") return "missingAppId";
  if (c === "missing_api_key") return "missingApiKey";
  if (c === "http") return "http";
  if (c === "fetch_failed") return "fetch";
  return "fetch";
}

// Mirrors Wishbar CelebrationPlan.
function celebrationPlan(count, jackpotAt) {
  var n = Math.max(1, asInt(count, 1));
  var ticks = n <= 8 ? Math.max(n, 1) : Math.min(24, 8 + Math.round(4 * Math.log2(n / 8)));
  var intervals = [];
  var slow = 0.17;
  var fast = ticks > 12 ? 0.065 : 0.09;
  for (var i = 0; i < ticks; i++) {
    var t = ticks > 1 ? i / (ticks - 1) : 0;
    intervals.push(slow + (fast - slow) * (1 - Math.pow(1 - t, 2)));
  }
  var jackpot = (typeof jackpotAt === "number") ? (n >= jackpotAt && jackpotAt > 0) : (n >= 10);
  return { ticks: ticks, intervals: intervals, jackpot: jackpot };
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = { clean: clean, asInt: asInt, formatNumber: formatNumber, signed: signed, maxAbs: maxAbs, parsePayload: parsePayload, errorKey: errorKey, celebrationPlan: celebrationPlan };
}
