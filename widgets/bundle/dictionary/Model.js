// Pure helpers for the dictionary popup.
//
// This file never performs I/O. It validates the query, turns a network
// response into bounded plain-text rows, and strips control / bidi characters
// so nothing from the server can reorder or spoof the text drawn on screen.
// The QML side still renders every string as Text.PlainText; this is defence
// in depth, not a substitute for that.

var ENDPOINT = "https://api.dictionaryapi.dev/api/v2/entries/en/"

// Curated bar icons. Each is a Material Design glyph from Nerd Fonts, named so
// the icon can be chosen with a plain word in shell.json instead of a live
// glyph in a config file. Users can still set a literal glyph; `resolveIcon`
// accepts one after checking it is short and free of control characters.
var ICONS = [
  { name: "book", glyph: "\u{F00BA}" },          // md-book
  { name: "book-search", glyph: "\u{F0E84}" },   // md-book_search
  { name: "text-search", glyph: "\u{F13B8}" },   // md-text_search
  { name: "magnify", glyph: "\u{F0349}" },       // md-magnify
  { name: "translate", glyph: "\u{F05CA}" },     // md-translate
  { name: "spellcheck", glyph: "\u{F04C6}" },    // md-spellcheck
  { name: "alphabetical", glyph: "\u{F002C}" },  // md-alphabetical
  { name: "book-open", glyph: "\u{F05DA}" }      // md-book_open_page_variant
]

var MAX_ICON = 8

function iconName(value) {
  var raw = value === undefined || value === null ? "" : String(value)
  for (var i = 0; i < ICONS.length; i++) if (ICONS[i].name === raw) return raw
  return ""
}

// Returns the glyph to draw. A known name wins; an unrecognised literal is
// kept only when it is a plausible single glyph, so a typo or a malicious
// setting cannot inject a long run of text into the bar button.
function resolveIcon(value) {
  var raw = value === undefined || value === null ? "" : String(value)
  var known = iconName(raw)
  if (known !== "") {
    for (var i = 0; i < ICONS.length; i++) if (ICONS[i].name === known) return ICONS[i].glyph
  }
  if (raw !== "" && raw.length <= MAX_ICON && !UNSAFE.test(raw) && !/\s/.test(raw)) return raw
  return ICONS[0].glyph
}

var MAX_QUERY = 64
var MAX_BODY = 256 * 1024 // 256 KiB before JSON.parse
var MAX_ENTRIES = 3
var MAX_MEANINGS = 8
var MAX_DEFINITIONS = 12
var MAX_POS = 40
var MAX_WORD = 80
var MAX_TEXT = 400
var MAX_ROWS = 160

// C0/C1 controls, zero-width characters, bidi overrides/isolates, and BOM.
// Removing these keeps a definition from visually rewriting its neighbours.
var UNSAFE = /[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/
var UNSAFE_ALL = /[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]/g

function clean(value, limit) {
  var text = value === undefined || value === null ? "" : String(value)
  text = text.replace(UNSAFE_ALL, " ").replace(/\s+/g, " ").trim()
  if (limit > 0 && text.length > limit) text = text.slice(0, limit - 1).trim() + "\u2026"
  return text
}

function normalizeQuery(raw) {
  if (raw === undefined || raw === null) return { ok: false, reason: "empty" }
  var value = String(raw)
  if (value.trim() === "") return { ok: false, reason: "empty" }
  if (UNSAFE.test(value)) return { ok: false, reason: "invalid" }
  // A word, not a URL: reject path and query delimiters instead of relying on
  // encodeURIComponent alone.
  if (/[\/\\?#]/.test(value)) return { ok: false, reason: "invalid" }
  value = value.replace(/\s+/g, " ").trim()
  if (value.length > MAX_QUERY) return { ok: false, reason: "toolong" }
  return { ok: true, value: value }
}

function endpointFor(word) {
  return ENDPOINT + encodeURIComponent(word)
}

// A redirect must not hand the response (or the word in the path) to another
// host. Qt may omit responseURL on some builds, so an empty value is allowed.
function isTrustedResponseUrl(url) {
  if (url === undefined || url === null || url === "") return true
  return String(url).indexOf(ENDPOINT) === 0
}

function parse(rawText) {
  if (typeof rawText !== "string" || rawText === "") return { ok: false, reason: "malformed" }
  if (rawText.length > MAX_BODY) return { ok: false, reason: "toolarge" }

  var data
  try {
    data = JSON.parse(rawText)
  } catch (e) {
    return { ok: false, reason: "malformed" }
  }

  if (!Array.isArray(data) || data.length === 0) return { ok: false, reason: "notfound" }

  var entries = []
  for (var i = 0; i < data.length && entries.length < MAX_ENTRIES; i++) {
    var rawEntry = data[i]
    if (!rawEntry || typeof rawEntry !== "object" || Array.isArray(rawEntry)) continue

    var word = clean(rawEntry.word, MAX_WORD)
    if (word === "") continue

    var phonetic = clean(rawEntry.phonetic, MAX_WORD)
    if (phonetic === "" && Array.isArray(rawEntry.phonetics)) {
      for (var p = 0; p < rawEntry.phonetics.length && p < 6; p++) {
        var candidate = rawEntry.phonetics[p]
        if (!candidate || typeof candidate !== "object") continue
        var text = clean(candidate.text, MAX_WORD)
        if (text !== "") { phonetic = text; break }
      }
    }

    var meanings = []
    var rawMeanings = Array.isArray(rawEntry.meanings) ? rawEntry.meanings : []
    for (var m = 0; m < rawMeanings.length && meanings.length < MAX_MEANINGS; m++) {
      var rawMeaning = rawMeanings[m]
      if (!rawMeaning || typeof rawMeaning !== "object") continue

      var partOfSpeech = clean(rawMeaning.partOfSpeech, MAX_POS)
      var definitions = []
      var rawDefinitions = Array.isArray(rawMeaning.definitions) ? rawMeaning.definitions : []
      for (var d = 0; d < rawDefinitions.length && definitions.length < MAX_DEFINITIONS; d++) {
        var rawDefinition = rawDefinitions[d]
        if (!rawDefinition || typeof rawDefinition !== "object") continue
        var definition = clean(rawDefinition.definition, MAX_TEXT)
        if (definition !== "") definitions.push(definition)
      }

      if (partOfSpeech !== "" || definitions.length > 0)
        meanings.push({ partOfSpeech: partOfSpeech, definitions: definitions })
    }

    if (meanings.length > 0) entries.push({ word: word, phonetic: phonetic, meanings: meanings })
  }

  if (entries.length === 0) return { ok: false, reason: "notfound" }
  return { ok: true, entries: entries }
}

// Flatten the parsed entries into display rows, capped so a hostile response
// cannot make the list unbounded. Each row is plain text with a style hint.
function rowsFor(entries) {
  var rows = []
  if (!Array.isArray(entries)) return rows

  for (var i = 0; i < entries.length; i++) {
    var entry = entries[i]
    if (!entry || typeof entry !== "object") continue

    rows.push({ kind: "word", text: clean(entry.word, MAX_WORD) })
    var phonetic = clean(entry.phonetic, MAX_WORD)
    if (phonetic !== "") rows.push({ kind: "phonetic", text: phonetic })

    var meanings = Array.isArray(entry.meanings) ? entry.meanings : []
    for (var m = 0; m < meanings.length; m++) {
      var meaning = meanings[m]
      if (!meaning || typeof meaning !== "object") continue

      var pos = clean(meaning.partOfSpeech, MAX_POS)
      if (pos !== "") rows.push({ kind: "pos", text: pos })

      var definitions = Array.isArray(meaning.definitions) ? meaning.definitions : []
      for (var d = 0; d < definitions.length; d++) {
        var text = clean(definitions[d], MAX_TEXT)
        if (text === "") continue
        rows.push({ kind: "def", text: text })
        if (rows.length >= MAX_ROWS) return rows
      }
    }
    if (rows.length >= MAX_ROWS) return rows
  }
  return rows
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    ENDPOINT: ENDPOINT,
    MAX_QUERY: MAX_QUERY,
    MAX_BODY: MAX_BODY,
    ICONS: ICONS,
    iconName: iconName,
    resolveIcon: resolveIcon,
    clean: clean,
    normalizeQuery: normalizeQuery,
    endpointFor: endpointFor,
    isTrustedResponseUrl: isTrustedResponseUrl,
    parse: parse,
    rowsFor: rowsFor
  }
}
