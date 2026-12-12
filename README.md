# ForeverGuides

A World of Warcraft addon for **WoW Forever** that brings the
[WoW Forever class guides](https://oppahansi.github.io/wowforeverguides) into the game.

- **Gear check:** your equipped items against the guide's ranked picks for your spec (BiS, rank, off-list, empty).
- **Tooltips:** "BiS Head", "#3 Rings", the item's EP and an *Upgrade* marker on every item tooltip, plus an estimated EP
  (`~`) for items the guide does not list. Optionally the ranks for your other specs and for other classes.
- **Dungeon helper:** when you enter a guide dungeon, the bosses that drop upgrades for you, in chat and in a small window.
- **Pre-raid and raid lists:** switch every gear list to the raid list (Hyjal Summit, The Barrow Deeps, Onyxia's Lair
  loot) on the Gear page, in the options or with `/fg raid`; the dungeon helper then covers those raids too.
- **Guide window:** gear, talents (with Wowhead talent calculator links), leveling talent orders, rotation priority,
  enchants, consumables, dungeon drops and Legacy perk builds.

A minimap button (left-click: guide, right-click: options) can be hidden in the options.

Your spec is detected from your talent points. Pick another one in the window or with `/fg spec <key>`.
Your side (Alliance or Horde) and class are detected too. The side and class menus in the window open any other guide;
tooltips, gear check and the dungeon helper keep using your own.

## Commands

| Command | What it does |
|---|---|
| `/fg`, `/foreverguides` | Open or close the guide window |
| `/fg options` | Settings (also under Game Menu > Options > AddOns) |
| `/fg gear`, `talents`, `rotation`, `enchants`, `consumables`, `dungeons`, `legacy` | Open that page |
| `/fg spec <key>` / `/fg spec auto` | Choose a spec, or go back to detecting it from talents |
| `/fg raid` / `/fg preraid` | Use the raid or the pre-raid gear lists |
| `/fg check` | Print a gear summary and the BiS item for every slot that is not BiS |
| `/fg dungeon` | List the upgrades in the dungeon you are in |
| `/fg ep <item link>` | Show how the EP estimate for an item is made, next to the guide's value |

## Install

Copy the `ForeverGuides` folder to `<WoW>\_forever_\Interface\AddOns\`, or use a packaged release zip.

For development, link the checkout into the game instead (PowerShell):

```powershell
./tools/link-addon.ps1 -WowPath "D:\games\World of Warcraft\_forever_"
```

## Client

WoW Forever runs on client 1.60.x (`## Interface: 16001`). The addon uses the modern API
(`C_Item`, `TooltipDataProcessor`, `Settings`) with fallbacks to the older functions where they differ.

## Project layout

| Path | What it holds |
|---|---|
| `ForeverGuides.toc` | Load order and metadata |
| `Core/` | Namespace, events, saved variables, data indexes, spec detection, gear evaluation, slash commands |
| `Modules/` | Tooltip lines and the dungeon helper |
| `UI/` | Widgets, main window, pages, options, dungeon popup |
| `Libs/` | Embedded LibStub, CallbackHandler, LibDataBroker and LibDBIcon (minimap button) |
| `Locales/` | Strings (English; keys are the English text) |
| `Data/` | **Generated** guide data, one file per class. Do not edit by hand. |
| `tools/export_data.py` | Turns the guide site's `site/data/*.json` into `Data/*.lua` |
| `tools/fetch_enchant_mats.py` | Fetches each enchant's materials from Wowhead into `tools/enchant_mats.json` |

## Updating the guide data

When the guides are rebuilt, regenerate the Lua data from the site's JSON (Python 3.10+, no packages needed):

```sh
python tools/export_data.py <path-to-wowforeverguides>/data
```

When the guide's enchants change, fetch their materials first (needs internet; the exporter warns about enchants it
has none for):

```sh
python tools/fetch_enchant_mats.py <path-to-wowforeverguides>/data
```

Only the player's class is built at login. The other classes are built when they are first browsed.
New guide dungeons need their instance id (8th return of `GetInstanceInfo()`) in `INSTANCE_IDS` in the exporter; until
then they are matched by name.

## Development

- Lint: `luacheck .`
- Format: `stylua .` (generated `Data/` is skipped)
- CI runs both on every push. Pushing a `v*` tag packages the addon with the BigWigs packager and attaches the zip to a
  GitHub release.
