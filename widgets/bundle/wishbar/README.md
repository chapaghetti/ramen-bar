# Steam Wishbar

A small Omarchy bar widget that shows your Steam game's wishlist total at a
glance. It is an opt-in ramen-bar widget inspired by
[netpro2k/wishbar](https://github.com/netpro2k/wishbar) (macOS menu bar app),
adapted for Linux/Arch + Omarchy.

## What it does

- Shows the current **outstanding wishlist total** in the bar (`♥ 2,478`).
- Click to open a popup with today / 7-day / 30-day net change, a 14-day chart,
  and the next milestone.
- Right-click the bar icon to force a refresh.
- On an increase, plays a short payout sound (tick/jackpot/milestone) using
  `pw-play` / `paplay` / `aplay` (whatever is installed). Sounds are bundled.

The widget is **not added to the layout by default**. You opt in by adding it to
your bar layout.

## Setup (Steamworks Financial API key)

This uses Steam's official partner reporting endpoint
`IPartnerFinancialsService/GetAppWishlistReporting` (same as Wishbar). It needs
a **Financial API Group** Web API key (not a regular publisher Web API key).

1. In Steamworks: **Users & Permissions → Manage Groups** → create a **Financial
   API Group** with access to the app.
2. Copy that group's **Web API key**.
3. Create the config file:

```bash
mkdir -p ~/.config/ramen-bar
cat > ~/.config/ramen-bar/wishbar.json <<'JSON'
{
  "appId": 1234560,
  "apiKey": "PUT_YOUR_FINANCIAL_API_GROUP_KEY_HERE",
  "pollMinutes": 15,
  "soundEnabled": true,
  "payoutMinimum": 1,
  "jackpotAt": 10,
  "milestoneMode": "all",
  "milestoneStart": 100
}
JSON
chmod 600 ~/.config/ramen-bar/wishbar.json
```

The key is sensitive (it grants access to financial reporting for the group).
Keep the file mode `0600`. The widget never echoes the key.

## Add to the bar

Add an entry to `~/.config/omarchy/shell.json` (any section):

```json
{ "id": "nugget.wishbar" }
```

Then restart/reload the shell. Ramen Bar bundles this widget (matched by the
`wishbar` suffix), so no separate plugin install is needed.

## How it works / privacy

- The local script `scripts/wishbar-watch` (Python 3 stdlib only, no deps) calls:
  - `https://partner.steam-api.com/IPartnerFinancialsService/GetAppWishlistReporting/v001/` (with your key)
  - `https://store.steampowered.com/api/appdetails` (public app name, no key)
- Only your configured appId and the key you provide are sent. No telemetry.
- Per-day totals are cached under `~/.cache/ramen-bar/` to avoid refetching full
  history; today and the last few days are refreshed periodically.
- Celebration/state is stored under `~/.local/state/ramen-bar/`.
- Remote/JSON fields are treated as untrusted and rendered as plain text.

## Notes

- "Outstanding wishlists" = sum of (adds - deletes - purchases - gifts) over all
  days since the app's first reported day (same calculation as Wishbar).
- Steam reports per UTC day; recent days can be revised by Steam.
- This is not affiliated with Valve. Steam/Steamworks are trademarks of Valve.
