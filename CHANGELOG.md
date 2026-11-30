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
- Window scale (0.5 to 2) applies to the dungeon upgrade window too; the options page scrolls.
- Talents page draws real talent trees (icons at their row and column, rank badges, greyed untaken talents,
  prerequisite lines) for every guide build and leveling build.
- Rotation, enchant and consumable rows show the spell or item icon.
- Consumables page: a "What does not stack" summary for your spec's list (flask vs. elixirs, elixirs sharing a stat,
  Blasted Lands buffs, Well Fed food, shared potion and rune cooldowns, one enhancement per weapon, one quiver) and a
  tag on every item that falls under one of those rules.
- Spec detection from your talent points (trait API), with a manual choice per character.
- Guide data from the WoW Forever guides of 2026-11-30.
