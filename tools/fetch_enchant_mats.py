#!/usr/bin/env python3
"""Fetch the materials for every enchant in the guide data from Wowhead (WoW Forever) into tools/enchant_mats.json.

Usage:
    python tools/fetch_enchant_mats.py <path-to-site/data>

The source folder can also be given with the FOREVERGUIDES_DATA environment variable. Run it when the guide's
enchants change; export_data.py reads the JSON and warns about enchants it has no materials for.

Keys are the enchant pick's itemId (the formula, kit, scope or arcanum). Each entry holds:
    via   "spell" (a profession recipe) or "quest" (an arcanum turned in to a quest)
    id    the recipe spell id or quest id
    mats  [{id, name, n}]
    gold  gold the quest also takes (quests only, when any)

Crafted enchants are looked up as the spell named like the enchant; when there is none (Weapon Counterweight is
the item Iron Counterweight), as the spell named like the pick's item. Arcanums come from the quest named in the
pick's source ("Quest: Libram of Rapidity (Dire Maul)"); the quest lists names only, so each is looked up as an item.
"""

from __future__ import annotations

import html
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

UA = {"User-Agent": "Mozilla/5.0"}
OUT = Path(__file__).resolve().parent / "enchant_mats.json"
ITEM_LINK = re.compile(r'<a href="/forever/item=(\d+)[^"]*">([^<]*)</a>(?:&nbsp;\((\d+)\))?')


def get(url):
    for attempt in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=20) as r:
                return json.load(r)
        except Exception:
            if attempt == 2:
                raise
            time.sleep(1 + attempt)


def search(text, kind):
    """Results of the given Wowhead type (3 item, 5 quest, 6 spell) named exactly `text`."""
    url = "https://www.wowhead.com/forever/search/suggestions-template?q=" + urllib.parse.quote(text)
    return [r for r in get(url)["results"] if r["type"] == kind and r["name"] == text]


def tooltip(kind, i):
    return get(f"https://nether.wowhead.com/forever/tooltip/{kind}/{i}")


def spell_mats(spell_id):
    tip = tooltip("spell", spell_id)["tooltip"]
    m = re.search(r"Reagents:<br />\s*<div[^>]*>(.*?)</div>", tip, re.S)
    if not m:
        return None
    return [{"id": int(i), "name": html.unescape(n), "n": int(c or 1)} for i, n, c in ITEM_LINK.findall(m.group(1))]


def quest_mats(quest_id):
    tip = tooltip("quest", quest_id)["tooltip"]
    m = re.search(r"Requirements:</span>(.*?)</td>", tip, re.S)
    if not m:
        return None, None
    mats, gold = [], None
    for line in m.group(1).split("<br />"):
        line = line.strip()
        if not line.startswith("-"):
            continue
        money = re.search(r'moneygold">(\d+)', line)
        if money:
            gold = int(money.group(1))
            continue
        text = html.unescape(re.sub(r"<[^>]+>", "", line)).lstrip("- ").strip()
        count = re.match(r"(.*?) x (\d+)$", text)
        name, n = (count.group(1), int(count.group(2))) if count else (text, 1)
        found = search(name, 3)
        if not found:
            print(f"  warning: quest {quest_id}: no item named {name!r}", file=sys.stderr)
            continue
        mats.append({"id": found[0]["id"], "name": name, "n": n})
    return mats, gold


def enchants(src: Path):
    out = {}
    classes = json.loads((src / "classes.json").read_text(encoding="utf-8"))
    for c in classes:
        data = json.loads((src / f"{c['class']}.json").read_text(encoding="utf-8"))
        for spec in data["specs"]:
            for slot in spec.get("enchants") or []:
                for p in slot["picks"]:
                    if p.get("itemId"):
                        out[p["itemId"]] = p
    return out


def lookup(pick):
    name = pick["name"]
    quest = next((s for s in pick.get("src") or [] if s.startswith("Quest:")), None)
    if quest and "Arcan" in name:
        qname = re.match(r"Quest: (.*?)(?: \(.*\))?$", quest).group(1)
        found = search(qname, 5)
        if len(found) != 1:
            print(f"  warning: {name}: {len(found)} quests named {qname!r}", file=sys.stderr)
        if not found:
            return None
        mats, gold = quest_mats(found[0]["id"])
        entry = {"via": "quest", "id": found[0]["id"], "mats": mats or []}
        if gold:
            entry["gold"] = gold
        return entry
    for spell_name in (name, tooltip("item", pick["itemId"])["name"]):
        found = []
        for r in search(spell_name, 6):
            mats = spell_mats(r["id"])
            if mats:
                found.append({"via": "spell", "id": r["id"], "mats": mats})
        if len(found) > 1:
            print(f"  warning: {name}: {len(found)} recipes, using spell {found[0]['id']}", file=sys.stderr)
        if found:
            return found[0]
    return None


def main() -> int:
    arg = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("FOREVERGUIDES_DATA")
    if not arg:
        print(__doc__)
        return 2
    result, missing = {}, []
    for item_id, pick in sorted(enchants(Path(arg)).items()):
        entry = lookup(pick)
        if entry:
            result[str(item_id)] = entry
            mats = ", ".join(f"{m['n']}x {m['name']}" for m in entry["mats"])
            print(f"  {pick['name']:<45} {mats}{'  + %dg' % entry['gold'] if entry.get('gold') else ''}")
        else:
            missing.append(pick["name"])
        time.sleep(0.2)
    OUT.write_text(json.dumps(result, indent=1, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(f"wrote {len(result)} enchants to {OUT}")
    if missing:
        print(f"  warning: no materials found for {missing}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
