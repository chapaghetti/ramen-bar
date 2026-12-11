// Run with: node tests/model.test.js
// No dependencies; uses Node's built-in assert.

var assert = require("node:assert/strict")
var Model = require("../Model.js")

var failures = 0
function test(name, fn) {
  try {
    fn()
    console.log("ok   " + name)
  } catch (error) {
    failures++
    console.error("FAIL " + name)
    console.error("     " + (error && error.message ? error.message : error))
  }
}

test("normalizeQuery rejects empty and whitespace", function() {
  assert.equal(Model.normalizeQuery("").ok, false)
  assert.equal(Model.normalizeQuery("   ").ok, false)
  assert.equal(Model.normalizeQuery("").reason, "empty")
})

test("normalizeQuery trims and keeps accents", function() {
  var result = Model.normalizeQuery("  naïve  ")
  assert.equal(result.ok, true)
  assert.equal(result.value, "naïve")
})

test("normalizeQuery keeps apostrophes and hyphens", function() {
  assert.equal(Model.normalizeQuery("can't").value, "can't")
  assert.equal(Model.normalizeQuery("e-mail").value, "e-mail")
})

test("normalizeQuery rejects overlong input", function() {
  assert.equal(Model.normalizeQuery("a".repeat(Model.MAX_QUERY + 1)).reason, "toolong")
})

test("normalizeQuery rejects URL-shaped and control input", function() {
  assert.equal(Model.normalizeQuery("https://example.com").reason, "invalid")
  assert.equal(Model.normalizeQuery("a/b").reason, "invalid")
  assert.equal(Model.normalizeQuery("a?b").reason, "invalid")
  assert.equal(Model.normalizeQuery("a\u0007b").reason, "invalid")
})

test("endpointFor URL-encodes the query", function() {
  var url = Model.endpointFor("rock & roll")
  assert.equal(url, Model.ENDPOINT + "rock%20%26%20roll")
  assert.ok(url.startsWith("https://"))
})

test("isTrustedResponseUrl accepts the fixed host and rejects redirects", function() {
  assert.equal(Model.isTrustedResponseUrl(""), true)
  assert.equal(Model.isTrustedResponseUrl(Model.ENDPOINT + "test"), true)
  assert.equal(Model.isTrustedResponseUrl("https://example.com/api/v2/entries/en/test"), false)
})

test("resolveIcon defaults to the book glyph", function() {
  assert.equal(Model.resolveIcon(""), "\u{F00BA}")
  assert.equal(Model.resolveIcon(undefined), "\u{F00BA}")
  assert.equal(Model.resolveIcon("book"), "\u{F00BA}")
})

test("resolveIcon maps curated names", function() {
  assert.equal(Model.resolveIcon("book-search"), "\u{F0E84}")
  assert.equal(Model.resolveIcon("text-search"), "\u{F13B8}")
  assert.equal(Model.resolveIcon("magnify"), "\u{F0349}")
  assert.equal(Model.resolveIcon("translate"), "\u{F05CA}")
  assert.equal(Model.resolveIcon("spellcheck"), "\u{F04C6}")
  assert.equal(Model.resolveIcon("alphabetical"), "\u{F002C}")
  assert.equal(Model.resolveIcon("book-open"), "\u{F05DA}")
})

test("resolveIcon allows a short literal glyph", function() {
  assert.equal(Model.resolveIcon("\u{F00BA}"), "\u{F00BA}")
  assert.equal(Model.resolveIcon("A"), "A")
})

test("resolveIcon refuses whitespace, controls, and long values", function() {
  assert.equal(Model.resolveIcon("a b"), "\u{F00BA}")
  assert.equal(Model.resolveIcon("a\u0007b"), "\u{F00BA}")
  assert.equal(Model.resolveIcon("book-search-extra"), "\u{F00BA}")
})

test("iconName reports only documented names", function() {
  assert.equal(Model.iconName("book"), "book")
  assert.equal(Model.iconName("book-search"), "book-search")
  assert.equal(Model.iconName("\u{F00BA}"), "")
  assert.equal(Model.iconName(""), "")
})

var sample = JSON.stringify([
  {
    word: "test",
    phonetic: "/test/",
    meanings: [
      {
        partOfSpeech: "noun",
        definitions: [{ definition: "A challenge, trial." }, { definition: "<img src=x onerror=alert(1)>" }]
      }
    ]
  }
])

test("parse returns bounded plain-text entries", function() {
  var parsed = Model.parse(sample)
  assert.equal(parsed.ok, true)
  assert.equal(parsed.entries.length, 1)
  assert.equal(parsed.entries[0].word, "test")
  assert.equal(parsed.entries[0].meanings[0].definitions[1], "<img src=x onerror=alert(1)>")
})

test("rowsFor keeps markup as literal text and orders the list", function() {
  var rows = Model.rowsFor(Model.parse(sample).entries)
  assert.deepEqual(rows.map(function(r) { return r.kind }), ["word", "phonetic", "pos", "def", "def"])
  assert.equal(rows[4].text, "<img src=x onerror=alert(1)>")
})

test("parse strips bidi overrides and zero-width characters", function() {
  var hostile = JSON.stringify([
    { word: "safe", meanings: [{ partOfSpeech: "noun", definitions: [{ definition: "abc\u202Edef\u200Bg" }] }] }
  ])
  var text = Model.parse(hostile).entries[0].meanings[0].definitions[0]
  assert.equal(text, "abc def g")
  assert.ok(!/[\u202A-\u202E\u200B]/.test(text))
})

test("parse rejects malformed JSON", function() {
  assert.equal(Model.parse("<html>not json</html>").reason, "malformed")
})

test("parse rejects oversized bodies before parsing", function() {
  assert.equal(Model.parse("x".repeat(Model.MAX_BODY + 1)).reason, "toolarge")
})

test("parse rejects an empty array", function() {
  assert.equal(Model.parse("[]").reason, "notfound")
})

test("parse caps rows from a hostile document", function() {
  var definitions = []
  for (var i = 0; i < 1000; i++) definitions.push({ definition: "definition " + i })
  var hostile = JSON.stringify([{ word: "spam", meanings: [{ partOfSpeech: "noun", definitions: definitions }] }])
  var rows = Model.rowsFor(Model.parse(hostile).entries)
  assert.ok(rows.length <= 160, "rows were " + rows.length)
})

test("parse drops entries without meanings", function() {
  var parsed = Model.parse(JSON.stringify([{ word: "empty", meanings: [] }]))
  assert.equal(parsed.ok, false)
  assert.equal(parsed.reason, "notfound")
})

if (failures > 0) {
  console.error("\n" + failures + " test(s) failed")
  process.exit(1)
}
console.log("\nall tests passed")
