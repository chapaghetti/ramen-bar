# CVE Watch

A small Omarchy bar widget for preparedness: it shows recent security advisories
from official sources and highlights items not seen before.

## Sources (fixed HTTPS, no AUR deps)

- **CISA KEV** (Known Exploited Vulnerabilities) JSON — cross-vendor, actively exploited signal
- **Arch Linux Security Advisories** Atom feed
- **Microsoft MSRC Security Update Guide** RSS (Windows/Microsoft)
- **Ubuntu Security Notices** RSS

The widget runs `scripts/cve-watch` (Python 3 stdlib only). The script fetches
with a timeout, caps response size, normalizes/bounds fields, and writes a local
cache:

- cache: `~/.cache/ramen-bar/cve-watch.json`
- seen-state: `~/.local/state/ramen-bar/cve-watch-state.json`

## UI

- Bar icon shows a badge when there are new (unseen) items.
- Left click: open popup (and refresh if stale).
- Right click: force refresh.
- "Mark all seen" clears the new-item state for all currently loaded items.
- Right-click an item to toggle seen/unseen (left-click opens the advisory).
- "Hide info" hides the tip/sources footer.
- Sort buttons order the list by **Severity** (default), **Date**, or **Unread** (unread first, then severity/date).
- Severity comes from Arch advisories and, for Windows, is resolved per CVE via
  Microsoft's official SUG API (the MSRC RSS carries no severity). Ubuntu
  notices and CISA KEV entries carry no per-item severity/are all "exploited",
  so severity sort falls back to newest-first there and the popup says so.
- Clicking an item opens its HTTPS URL via `Qt.openUrlExternally`.

All remote text is rendered as plain text.

## Add to layout

Ramen Bar bundles this widget (suffix match: `cve`). Add an entry like:

```json
{ "id": "nugget.cve" }
```

Then reload/restart the shell as needed.
