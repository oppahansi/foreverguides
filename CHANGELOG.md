# Changelog

## Unreleased

First version.

- Gear check: compares your equipped items with the guide's ranked picks for your spec (`/fg check`, Gear page).
- Tooltip line: the guide rank (BiS / #n), EP and an upgrade marker on item tooltips, plus an estimated EP for items
  the guide does not list.
- Dungeon helper: on entering a guide dungeon, lists the bosses that drop upgrades for you, in chat and in a small window.
- Guide window (`/fg`): gear, talents with Wowhead links, leveling talent orders, rotation, enchants, consumables,
  dungeon drops and Legacy perk builds.
- Tooltip option to show the ranks for other classes' specs, one line per class (off by default).
- Estimated EP reads the item's "Equip:" lines (hit, crit, spell damage, healing, ...) and converts them the way the
  guide does; `/fg ep <item link>` shows how an item's estimate is made.
- Tooltip layout: one ForeverGuides block under a blank line, each spec or class on its own aligned line, specs grouped
  by rank with short names ("BiS Combat SS, Mutilate  ·  #2 Hemo").
- Minimap button (LibDBIcon) with the Equipment Manager icon: left-click opens the guide, right-click the options.
  Can be hidden in the options.
- Enchants page: each enchant lists its materials (or the arcanum quest's turn-in items and gold), with how many you
  have in your bags and bank. Hover a material for its tooltip, shift-click to link it.
- Window scale (0.5 to 2) applies to the dungeon upgrade window too; the options page scrolls.
- Talents page draws real talent trees (icons at their row and column, rank badges, greyed untaken talents,
  prerequisite lines) for every guide build and leveling build.
- Rotation, enchant and consumable rows show the spell or item icon.
- Consumables page: a "What does not stack" summary for your spec's list (flask vs. elixirs, elixirs sharing a stat,
  Blasted Lands buffs, Well Fed food, shared potion and rune cooldowns, one enhancement per weapon, one quiver) and a
  tag on every item that falls under one of those rules.
- Flat dark skin for the guide window, dungeon window and options, matching VG Loot and VG Consumables.
- Browse every class in the guide window: a class menu next to the spec menu. Tooltips, gear check and the dungeon
  helper keep using your own spec.
- Alliance and Horde: the guide follows your side automatically, with a side menu in the window to look at the other one.
  Gear ranks, item sources, dungeon quest rewards, racial rotation steps and tooltip ranks only show what that side can use.
- Weapon oils and stones you can get now are listed for every class, with the Brilliant oils and Elemental Sharpening
  Stone shown under them as later upgrades ("Later: ..., not out yet in WoW Forever").
- Spec detection from your talent points (trait API), with a manual choice per character.
- Guide data from the site updates of 2026-12-02 and 2026-12-03: hit caps less the hit from talents, re-ranked gear picks, and a
  side's own gear set (with a note on the Gear page) for Feral Bear, T0.5 Hunter, Prot Paladin and Fury DW where the
  best set needs an item only the other faction can get. Dungeon drops only one faction can get are hidden for the
  other side.
- Guide data from the site updates of 2026-12-05 and 2026-12-07: separate dungeon and raid lists for Feral Bear,
  Prot Paladin and Prot Warrior (the raid list aims for 440 defense; short names "Bear Raid" and "Prot Raid"),
  the WoW Forever enchanting relics re-ranked by sim results, and a "Quiver and ammo" group for hunters.
- Raid gear lists (site update of 2026-12-12): a Pre-raid / Raid switch on the Gear and Dungeons pages, in the
  options and with `/fg raid` / `/fg preraid`. The raid lists allow Hyjal Summit, The Barrow Deeps and Onyxia's Lair
  loot, Watchers rings and crafts that need Hyjal materials; the gear check, tooltips (marked "raid list"), the
  other-class ranks and the dungeon helper all follow the switch. Specs without a raid list (Feral Bear, Prot
  dungeon lists, T0.5 Hunter) keep their pre-raid list and point to their raid spec.
- With the raid lists chosen, the dungeon helper and the Dungeons page also cover Hyjal Summit, The Barrow Deeps and
  Onyxia's Lair, by boss as the raid lists name them (tier tokens under the boss that drops them).
- Guide data from the same update: re-ranked pre-raid picks and new weights for several specs, Scarlet Monastery and
  Uldaman drops, and refreshed enchant materials from Wowhead.
- Consumables page: "Only one quiver or ammo pouch" now knows the Alterac Valley and crafted quivers, and a new
  rule flags that only one kind of ammo works at a time.
