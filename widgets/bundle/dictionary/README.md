# Dictionary

A small Omarchy bar widget that looks up English definitions in a popup
card. It is deliberately self-contained: one QML entry point, one pure-JS
model, one string catalog. No shell commands, no files, no extra packages,
no AUR dependencies.

This folder is the canonical source. Ramen Bar bundles it as a widget family
(matched on the `dictionary` dot-suffix), so installing Ramen Bar is enough to
make `{"id": "nugget.dictionary"}` render in a layout. It can also be copied
out and installed on the stock Omarchy bar as a standalone plugin.

- Click the icon in the bar to open the card.
- The field takes keyboard focus as soon as the card opens, ready to type.
- Type a word and press **Enter**; **Esc** closes the card.
- Right-click the bar icon to clear the field and results.
- Click the pencil in the card's top-right corner to show the bar-icon picker.

## Install

### With Ramen Bar (recommended)

Ramen Bar already ships this folder. Add the widget to a bar section in
`~/.config/omarchy/shell.json`:

```json
"right": [
  { "id": "nugget.dictionary" }
]
```

Then restart the shell. No plugin install or `omarchy plugin enable` step is
needed; Ramen Bar resolves the `dictionary` suffix to its bundled copy. The
widget is off by default, so a fresh Ramen Bar install does not change unless
you add that entry (or copy the repository's portable `shell.json`).

### Standalone on the stock Omarchy bar

`omarchy plugin add` installs one plugin per repository and reads only the
repository root manifest, so it cannot install this subfolder directly. Copy
the folder into the plugins directory instead:

```bash
cp -r widgets/bundle/dictionary ~/.config/omarchy/plugins/nugget.dictionary
omarchy plugin validate ~/.config/omarchy/plugins/nugget.dictionary
omarchy plugin enable nugget.dictionary --section right
```

Or place it manually in the bar layout:

```json
{ "id": "nugget.dictionary" }
```

It works in the built-in Omarchy bar and in `ramen.bar`.

## Choosing the icon

Open the card, click the pencil in its top-right corner, then click one of the
eight glyphs under **Bar icon**; the choice is written to the widget's `icon`
option in `shell.json` and applied immediately. The picker stays hidden until
the pencil is clicked, and folds away again when the card closes. The same
option can be set from a terminal:

```bash
omarchy bar set nugget.dictionary icon book-search
omarchy bar get nugget.dictionary icon
```

Accepted names, all Material Design glyphs:

| Name | Glyph | Name | Glyph |
| --- | --- | --- | --- |
| `book` | 󰂺 | `book-search` | 󰺄 |
| `text-search` | 󱎸 | `magnify` | 󰍉 |
| `translate` | 󰗊 | `spellcheck` | 󰓆 |
| `alphabetical` | 󰀬 | `book-open` | 󰗚 |

The default is `book`. Any short literal Nerd Font glyph is also accepted,
so an unusual choice can be put straight into `shell.json`:

```json
{ "id": "nugget.dictionary", "icon": "󰺄" }
```

Invalid values, strings with whitespace or control characters, and very long
strings fall back to the default rather than being drawn in the bar.

## Hotkey / IPC

```bash
omarchy-shell nugget.dictionary lookup serendipity
omarchy-shell nugget.dictionary toggle
omarchy-shell nugget.dictionary clear
omarchy-shell nugget.dictionary setIcon book-search
```

Example Hyprland bind:

```
bind = SUPER, D, exec, omarchy-shell nugget.dictionary toggle
```

## Data source

Definitions come from <https://dictionaryapi.dev> (free, no key, no account),
over a fixed HTTPS endpoint:

```
https://api.dictionaryapi.dev/api/v2/entries/en/<url-encoded word>
```

Only the word you type is sent. There is no telemetry, no background
refresh, no API key, and no cookie/session state. The lookup happens only
when you press Enter or call the `lookup` IPC.

## Security model

The plugin runs inside the long-lived, unsandboxed Omarchy shell, so it
treats everything from the network as hostile:

- **Fixed destination.** The host is a compile-time constant; the query only
  becomes a URL-encoded path segment.
- **Input validation.** Words are trimmed, limited to 64 characters, and
  rejected if they contain control characters or URL delimiters (`/ \ ? #`).
- **Hard timeout.** A `Timer` aborts the request after 8 seconds even if the
  network stack never reports completion. A per-request id makes a superseded
  or aborted callback a no-op.
- **Response caps.** The body is rejected before `JSON.parse` above 256 KiB,
  and entries, meanings, definitions, string lengths, and rendered rows are
  all bounded.
- **No rich text.** Every displayed value — definitions, headings, error
  text — is `Text.PlainText`. Control, zero-width, bidi-override, and BOM
  characters are stripped in the model as defence in depth.
- **No execution sinks.** No `Process`, no shell interpolation, no file reads,
  no `eval`, no dynamic imports, no external URLs opened from server data.
- **No persistence.** Results are kept in memory only and disappear when the
  shell restarts.

The endpoint is run by a third party, so the word you look up is visible to
that service. If that is not acceptable, keep using a local `dictd`/WordNet
setup from a terminal; this plugin intentionally does not bundle a dictionary
dataset.

## Tests

```bash
node tests/model.test.js
```

The tests cover query validation, URL encoding, malformed and oversized
responses, collection caps, and markup/bidi-shaped definitions. They are
development-only; the plugin itself needs Node for nothing.
