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
- Spec detection from your talent points (trait API), with a manual choice per character.
- Guide data from the WoW Forever guides of 2026-11-30.
