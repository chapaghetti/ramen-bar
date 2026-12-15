# Ramen Bar

Plugin tested and confirmed working on Omarchy 4.5.0-2

A clean, pillbox-style status bar for Omarchy, forked from the stock
`omarchy.bar` layout engine.<br>
Every widget floats in its own rounded pill,
and the bar ships with disk, memory, and CPU utilization readouts built in.

<img width="1920" height="36" alt="screenshot-2026-09-13_17-17-20" src="https://github.com/user-attachments/assets/16f54d83-52f9-4204-a6c6-284e85925a37" />
<img width="1920" height="36" alt="image" src="https://github.com/user-attachments/assets/de8a6924-a04c-42d7-aff7-d48528037c0c" />
<img width="1920" height="36" alt="image" src="https://github.com/user-attachments/assets/2cf1253c-b326-4115-b69e-4c7cd45b8efc" />

## Signature features

Ramen started as the stock `omarchy.bar` with a pillbox makeover, but a handful
of behaviors are genuinely unique to this bar.

**Drag-and-drop reordering, rendered-space aware.** Grab any pill and drop it
before or after any neighbor; an accent drop-marker tracks the live slot as
you drag. Drops resolve against what the bar is actually *rendering*, not just
what's persisted in `shell.json` — so you can park a widget directly to the
right of the auto-injected CPU/disk/mem readouts that never existed in your
config. The first drag of an injected pill pins the whole arrangement to the
config file; from then on it moves like any other widget.

**Readable pill text, whatever the theme.** Pills use the theme's popup surface,
and each one picks black or white glyphs from that surface's luminance (WCAG
contrast), so text stays readable on light and dark themes alike. Glyph color
follows the pill the text sits on, not the wallpaper, so a bright wallpaper can
no longer wash the labels out. Widgets with fixed accent colors — indicators,
battery, the menu glyph — keep them.

**Edge docking with a preview.** Press-and-hold on empty bar space and glide
toward an edge: the strongest candidate (a diagonal screen split decides)
lights up as a ghost slab, and releasing docks the bar there. Hiding the bar
parks it just past the edge instead of destroying the surface, so revealing it
again costs ~20 ms, not a full teardown.

**Bundled widgets that follow the widget, not its vendor.** Workspaces
(Chinese numerals 一…九), an inward-opening tray drawer, red-accented
indicators, warm battery colors, and the accent-tinted menu glyph ship inside
this plugin and trigger on the dot-suffix of whatever widget id a layout
mentions — stock ids, clones, or anything else.

**Live system stats, injected first.** `disk`, `mem`, and `cpu` always appear
in the left section on a 5-second cadence and open `disktree`/`btop` when clicked.
When the bar is pinned to a screen edge, they reflow into a stacked,
center-aligned icon-above-percentage column instead of a squeezed single line.

Install with:

```bash
omarchy plugin add https://github.com/chapaghetti/ramen-bar.git --enable
sleep 3
omarchy restart shell
```

Remove with:

```bash
omarchy plugin remove ramen.bar
sleep 3
omarchy refresh shell
```

`kind: "bar"` means enabling it makes it the active bar; the layout comes
from your `~/.config/omarchy/shell.json` as usual.

### Layout adoption

When Ramen Bar loads while you are still on the **stock** Omarchy bar layout,
it adopts its own layout (widgets, position, transparency, gap) and persists
the change to `~/.config/omarchy/shell.json` through the shell's own config
API, stamping `ramenAdopted: true` under `bar:`. This is what makes
`omarchy refresh shell` followed by the install above land right back on the
Ramen setup. Adoption is **one-shot**: once it has run, widget reorders and
moves you make on the bar are left alone and persist. If your layout is
customized in any way — a command widget, or a left section that doesn't
start with `omarchy.menu` — the bar respects it and changes nothing.

The auto-injected cpu/mem/disk readouts can be dragged to a new spot like any
other widget; the first drag records that placement in `shell.json`, after
which it moves exactly like the rest.

### Bundled widgets

Ramen Bar does not rely on extra plugins for its look. Workspaces, tray,
indicators, power, and the optional dictionary are **bundled inside this
plugin** (`widgets/bundle/`) and always render their Ramen variants no matter
which widget id a layout references — `omarchy.workspaces`,
`acme.workspaces`, or anything else with the same suffix:

| Family | Ramen variant |
|--------|---------------|
| `menu` | omarchy glyph tinted with the theme accent color |
| `workspaces` | Chinese numerals 一…九 instead of 1…9 |
| `tray` | drawer that reveals **inward** (away from the bar edge) |
| `indicators` | red-accented indicator theme |
| `power` | warm battery colors with percentage emphasized |
| `dictionary` | opt-in English dictionary card over a fixed HTTPS endpoint |
| `wishbar` | opt-in Steam wishlist total/stats (local config + Steamworks Financial API key) |

Because the override is keyed on the widget's dot-suffix, these work on the
stock first-party widgets, on any clones you have installed, and on a fresh
system with nothing but this plugin. The clock, audio, network, and the
other interactive widgets keep using their normal installed versions.

### Full-fidelity setup (idle + layout, portable)

The bar adoption covers the bar subtree and the bundled widgets cover the
custom look. To also restore your idle lock/screensaver timers, apply the
plugin's own `shell.json` capture, which references stock `omarchy.*` widgets,
the plugin's own `scripts/`, and the opt-in bundled dictionary:

```bash
cp ~/.config/omarchy/plugins/ramen.bar/shell.json ~/.config/omarchy/shell.json
omarchy restart shell
```

That file is portable: it works on a stock Omarchy install and needs nothing
but this plugin installed.

- `manifest.json` declares the plugin (`id: ramen.bar`, `kind: bar`) and points at `Bar.qml` as the entry point.
- `Bar.qml` is the bar engine (a modified fork of the Omarchy bar); it also injects the bundled widgets and the system utilization readouts.
- `scripts/` holds the disk/memory/CPU utilization exec scripts baked into the bar.
- `widgets/bundle/` holds the customized workspaces/tray/indicators/power widget sources and the optional dictionary widget.
- The bar receives its config from the host shell as a `barConfig` property; the host loads it from `~/.config/omarchy/shell.json`.

## System utilization widgets

`disk`, `mem`, and `cpu` are command modules that run the scripts in
`scripts/` every 5 seconds and are guaranteed to appear in the bar's left
section. You don't need to add them to `shell.json` — the bar injects them
at layout time. If you already have entries with the same ids in your
layout, they win (so you can move them or change their settings).

| Widget | Script | Click |
|--------|--------|-------|
| `disk` | `scripts/disk-usage` — `df -P /` used % | opens `disktree` |
| `mem`  | `scripts/mem-usage` — `free` used % | opens `btop` |
| `cpu`  | `scripts/cpu-usage` — `top` load % | opens `btop` |

The scripts emit `\U000F02CA` / `\U0000EFC5` / `\uf2db` icon glyphs via a
font that covers those codepoints.

Because each readout pairs an icon glyph with a double-digit percentage, they
reflow on vertical (left/right-pinned) bars: the glyph stacks above the number,
both center-aligned, instead of squeezing into a cramped single line. Top and
bottom bars keep the flat `<glyph> <NN>%` label.

To drop the widgets, delete the `ensureSystemStats` injection in `Bar.qml`.

## Package install menu (not injected)

The bar no longer injects a package-install button. The bundled module and TUI
script are still shipped, so the popup can be restored by reinstating the
`ensurePkgInstaller` injection in `Bar.qml` from git history. It opens three
install TUIs:

<img width="277" height="152" alt="image" src="https://github.com/user-attachments/assets/ae0d3ac5-eac3-447a-bea9-c019c85e5538" />

- **Package (Arch repo)** → the stock `omarchy-pkg-install`
- **AUR** → the stock `omarchy-pkg-aur-install`
- **Flatpak** → the bundled `scripts/omarchy-pkg-flatpak-install` TUI
  (`FLATPAK_INSTALL_REMOTE` overrides the default `flathub` remote)

The module lives in `contrib/bar-modules/pkg-install.qml`, and rows are gated
on what's actually installed (`command -v`), so the Flatpak option disappears
on machines without flatpak.

Optional extra: `contrib/menu-extensions/omarchy-menu.jsonc` → copy to
`~/.config/omarchy/extensions/omarchy-menu.jsonc` to also add *Flatpak* to the
Install **submenu**.

## Customizing

The bar config lives under the `bar:` key of [`~/.config/omarchy/shell.json`](../../README.md#shelljson-shape). Out of the box the shell uses [`config/omarchy/shell.json`](../../../config/omarchy/shell.json). Once you customize anything via the bar gestures, `omarchy bar ...`, or by editing shell.json directly, your file is canonical — there is no deep-merge.

The bar is configured directly on the bar itself: drag empty bar space (or click-and-hold) to move the bar to another screen edge, and drag widgets to reorder them. Empty-space clicks and double-clicks do nothing. Pills always use the theme's popup surface, with glyphs chosen per pill — black or white, whichever has the higher WCAG contrast against that surface — so labels stay readable on light and dark themes. Widgets with fixed colors (indicators, battery, the accent-tinted menu glyph) are unaffected. Use `omarchy bar position`, `omarchy bar background`, `omarchy bar move`, and `omarchy bar set` from scripts. Enable or disable widgets with `omarchy plugin enable` and `omarchy plugin disable` (widget ids come from `omarchy plugin list`).

Example `shell.json` (bar subtree only shown):

```json
{
  "version": 1,
  "bar": {
    "position": "top",
    "background": "none",
    "layout": {
      "left": [
        { "id": "omarchy.menu" },
        { "id": "omarchy.spacer", "size": 12 },
        { "id": "omarchy.workspaces" }
      ],
      "centerBegin": [],
      "center": [
        { "id": "omarchy.media" },
        { "id": "omarchy.clock", "format": "HH:mm" }
      ],
      "centerEnd": [],
      "right": [
        { "id": "omarchy.audio" },
        { "id": "omarchy.power" }
      ]
    }
  }
}
```

`background` selects the bar surface: `opaque`, `glassy` (translucent themed surface), or `none` (fully transparent, so the wallpaper shows through). It replaced the old boolean `transparent` key; Ramen still honours `transparent: true` as an alias for `none`.

The center is split into three independent sections — `centerBegin` sits left of the true center, `center` stays centred, and `centerEnd` sits to its right. Put a widget in `centerEnd` to keep it near the middle without centring it (for example workspaces next to centred media). Legacy `centerAnchor` configs still load: Ramen splits the old `center` list around the anchored widget into these three sections in memory.

## Module catalogue

### First-party interactive widgets

| Name | What it does | Interactions |
|---|---|---|
| `omarchy.menu` | Omarchy menu launcher | left = menu · right = terminal |
| `omarchy.workspaces` | Hyprland workspace switcher | left = focus workspace |
| `omarchy.clock` | Date/time label + popup with a month grid, ISO week numbers, and month stepping | left = popup · right = cycle label format · middle = timezone selector |
| `omarchy.media` | MPRIS now-playing — scrolling track + artist, cover-art popup | left = play/pause · middle = next · scroll = prev/next · right = popup |
| `omarchy.indicators` | Manual state indicators | left = indicator action |
| `omarchy.system-update` | Available update indicator | left = update |
| `omarchy.tray` | System tray | hover = reveal drawer · right on chevron = manage |
| `omarchy.weather` | Weather icon + popup with forecast | left = popup · right = full notification |
| `omarchy.microphone` | Mic icon + scroll volume | left = mute toggle · middle = audio panel · scroll = source volume |

| `omarchy.audio` | Volume icon + popup with master slider, output-device picker, per-app mixer | left = popup · right = mute · middle = popup · scroll = volume |
| `omarchy.network` | Wi-Fi/Ethernet icon + popup with Wi-Fi scan, signal, connect, DNS provider selection | left = popup |
| `omarchy.tailscale` | Tailscale status, connection switcher, machine browser, and copy actions | left = popup · right = toggle · middle = refresh |
| `omarchy.agents` | AI coding agent limits with pace, today, last week, and all-time model breakdown | left = panel · right = launch agent · middle = next subscription |
| `omarchy.power` | Battery/AC icon + popup with battery stats, power profiles, and system info | left = popup · right = toggle percentage |
| `omarchy.bluetooth` | Bluetooth icon + popup with device list, connect/disconnect, battery | left = popup · right = toggle radio |
| `omarchy.monitor` | Brightness and laptop display controls | left = popup |

The `omarchy.indicators` widget loads individual bar indicators from `indicators/`. Omit `items` (or set it to an empty array) to show all indicators in the default order, or set `items` to a subset such as `["Dnd", "Reminder", "NightLight"]`. Set `alwaysShow` to `true` to keep inactive indicators visible instead of revealing them only on hover. Multiple `omarchy.indicators` instances are allowed, so different sections can show different subsets.

## Orientation

All widgets work in `top`, `bottom`, `left`, and `right` positions. Popups anchor on the side opposite the bar edge, sliding into the workspace. Vertical bars use 28px width; widgets that show text fall back to compact icon-only forms (e.g. `media` hides its scrolling label), while the util readouts switch to a stacked icon-over-percentage column (see [System utilization widgets](#system-utilization-widgets)).

## Custom user modules

The schema accepts arbitrary module ids that you provide. Set `type` to `command` for shell-driven output or `qml` for a custom QML widget. Both still go under `bar.layout.<section>` in `shell.json`.

Command module:

```json
{
  "version": 1,
  "bar": {
    "layout": {
      "right": [
        { "id": "omarchy.tray" },
        { "id": "vpn", "type": "command", "exec": "~/.config/omarchy/bar/scripts/vpn-status", "interval": 5, "tooltip": "VPN", "onClick": "nm-connection-editor" },
        { "id": "omarchy.audio" }
      ]
    }
  }
}
```

The command may print plain text or Waybar-style JSON, for example:

```json
{"text":"󰌆","tooltip":"Work VPN","class":"active"}
```

QML module:

```json
{
  "version": 1,
  "bar": {
    "layout": {
      "right": [
        { "id": "gpu", "type": "qml" },
        { "id": "omarchy.audio" }
      ]
    }
  }
}
```

Then create `~/.config/omarchy/bar/modules/gpu.qml`. If you want to store it elsewhere, add a `source` path.

### Dictionary widget (bundled, opt-in)

`widgets/bundle/dictionary/` is an optional English dictionary widget that
ships **inside this plugin**, alongside the other bundled families. It is
resolved by dot-suffix: any layout id whose suffix is `dictionary`, such as
`nugget.dictionary`, renders the Ramen copy. Nothing extra needs installing,
and it is **not** in the adopted layout, so a fresh install is unchanged.

To turn it on, add the widget to a section of `bar.layout` in
`~/.config/omarchy/shell.json`:

```json
"right": [
  { "id": "nugget.dictionary" }
]
```

Then restart the shell. `omarchy bar set nugget.dictionary icon book-search`
and the other per-widget commands work once the entry exists. Click the icon
to open a small search card: type a word and press Enter. A pencil in the
card's top-right corner reveals the glyph row that picks the bar icon; the
choice is saved as the widget's `icon` option. There is no shell command, no
`curl`/`dict` process, no AUR package, and no API key involved.

The repository's portable `shell.json` capture includes the widget, so copying
that file is another way to opt in.

The same folder can be installed on the stock Omarchy bar as a standalone
plugin. `omarchy plugin add` installs one plugin per repository from the root
manifest, so copy the subfolder instead:

```sh
cp -r ~/.config/omarchy/plugins/ramen.bar/widgets/bundle/dictionary \
  ~/.config/omarchy/plugins/nugget.dictionary
omarchy plugin validate ~/.config/omarchy/plugins/nugget.dictionary
omarchy plugin enable nugget.dictionary --section right
```

A hotkey can summon the card directly:

```sh
omarchy-shell nugget.dictionary lookup serendipity
```

See `widgets/bundle/dictionary/README.md` for its security model, icon names,
IPC verbs, and tests.

### Hue lights module

`widgets/Hue.qml` is an opt-in custom module for Philips Hue. It adds a
clickable lamp icon to the bar with a popup beneath it for toggling lights,
setting brightness and warmth, picking named colors, and switching all lights
on or off. Left-click opens the popup; right-click or middle-click refreshes
bridge state.

The module uses the bundled `widgets/hue-bridge` adapter, which talks directly
to the Hue bridge's local HTTP API using only the Python 3 standard library.
There is **no AUR package, third-party CLI, cloud account, or API key in this
repository**. The module is not enabled in the portable `shell.json`, so
installing ramen-bar changes nothing for users without Hue lights. If the
adapter script is missing, the icon hides itself.

To opt in, copy the module and its adapter next to each other:

```sh
cp widgets/Hue.qml ~/.config/omarchy/bar/modules/hue.qml
cp widgets/hue-bridge ~/.config/omarchy/bar/modules/hue-bridge
chmod +x ~/.config/omarchy/bar/modules/hue-bridge
```

Then add `{ "id": "hue", "type": "qml" }` to a section of `bar.layout` in
`~/.config/omarchy/shell.json` and reload the shell. A separate keybind such as
`~/bin/hue-tui.sh` is unaffected if you keep one.

To open the popup from a keyboard shortcut, use the bar's `toggleModule` IPC.
It routes to the module on the currently focused monitor:

```sh
omarchy-shell omarchy.bar toggleModule hue
```

For example, in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + SHIFT + H", "Hue lights", "omarchy-shell omarchy.bar toggleModule hue")
```

#### Pairing and configuration

On first run the icon dims and the popup asks you to press the physical link
button on your Hue bridge. Pairing starts automatically and waits up to 75
seconds; once the button is pressed, the application key is saved to
`~/.config/ramen-bar/hue.json` with `0600` permissions. That file is local only
and must never be committed.

Bridge discovery tries SSDP, then a scan of the local `/24`. If your bridge is
on another reachable network, use the popup's **Scan network** button after
setting a subnet override:

```json
// ~/.config/ramen-bar/hue.json
{
  "bridge": "192.168.1.50",
  "key": "<obtained by pressing the link button>",
  "subnet": "192.168.2.0/24"
}
```

`bridge` and `subnet` may both be omitted; `subnet` is only needed for a remote
network. All three values can alternatively be supplied as module settings in
`shell.json`:

```json
{
  "id": "hue",
  "type": "qml",
  "adapter": "~/.config/omarchy/bar/modules/hue-bridge",
  "config": "~/.config/ramen-bar/hue.json",
  "subnet": "192.168.2.0/24"
}
```

The adapter uses Hue's local v1 REST API. It is legacy but still supported on
current bridges, and it avoids the certificate setup required by the newer v2
API.

Custom QML modules should be an `Item` with `implicitWidth` and `implicitHeight`. They may optionally define these properties, which the bar fills after loading:

```qml
import QtQuick

Item {
  property var bar
  property string moduleName
  property var settings

  implicitWidth: 28
  implicitHeight: bar ? bar.barSize : 26

  Text {
    anchors.centerIn: parent
    text: "GPU"
    color: bar ? bar.foreground : "white"
    font.family: bar ? bar.fontFamily : "monospace"
    font.pixelSize: 12
  }

  MouseArea {
    anchors.fill: parent
    onClicked: if (bar) bar.run("omarchy-launch-or-focus-tui btop")
  }
}
```

## Bar properties available to widgets

Widgets receive `bar` (the shell root), `moduleName` (string), and `settings` (object) injected at load time. The bar exposes:

- `bar.foreground`, `bar.barForeground` — pill-surface text color (white on dark pills, black on light ones; live-updated)
- `bar.background`, `bar.urgent` — theme colors (live-updated)
- `bar.fontFamily` — current monospace family
- `bar.position` — `"top" | "bottom" | "left" | "right"`
- `bar.vertical` — boolean shortcut
- `bar.barSize` — 26 horizontal / 28 vertical
- `bar.run(command)` — fire-and-forget bash exec
- `bar.shellQuote(value)` — safe shell-quote a string
- `bar.showTooltip(target, text)` / `bar.hideTooltip(target)` — shared tooltip popup
- `bar.requestPopout(owner)` / `bar.releasePopout(owner)` — one-popup-at-a-time coordinator

First-party bar widgets are manifest-backed just like third-party widgets.
Simple widgets carry sibling manifests such as `widgets/Workspaces.manifest.json`;
richer popup plugins live in feature directories such as `../panels/audio/`,
`../panels/network/`, and `../agents/`; and feature plugins such as
`omarchy.menu` and `omarchy.media` declare their bar-widget entry points in their own
`manifest.json`. Bar layout ids are namespaced, e.g. `omarchy.audio`,
`omarchy.network`, and `omarchy.clock`. Older UpperCamelCase ids such as
`AudioPanel` and `Clock` are migrated forward; new configs should use the
namespaced ids.

Third-party widgets ship as separate plugins under
`~/.config/omarchy/plugins/<plugin-id>/` with their own `manifest.json`
declaring `kinds: ["bar-widget"]` and a `barWidget` entry point. See
[../../README.md](../../README.md) for the manifest schema. Rescan, enable,
and place third-party plugins with `omarchy-shell shell rescanPlugins`,
`omarchy plugin enable`, and `omarchy bar move`.
