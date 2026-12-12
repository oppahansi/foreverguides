#!/usr/bin/env python3
"""Export the WoW Forever guide data (site/data/*.json) into Lua tables for the addon.

Usage:
    python tools/export_data.py <path-to-site/data> [--out Data]

The source folder can also be given with the FOREVERGUIDES_DATA environment variable.
Only the fields the addon reads are kept, so the generated files stay small and load fast.
Each class is wrapped in a loader function: the addon builds the table for the player's
class at login and the other classes when they are first browsed.

Everything is written once for both sides. What only one side has carries fac = "A" or "H"; a text that
differs per side is written as { A = ..., H = ... }. Core/Data.lua resolves both for the side shown.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import sys
from pathlib import Path

# Guide dungeon name -> instance map id (8th return of GetInstanceInfo()).
INSTANCE_IDS = {
    "Wailing Caverns": 43,
    "Sunken Temple": 109,
    "Blackrock Spire": 229,
    "Blackrock Depths": 230,
    "Scholomance": 289,
    "Stratholme": 329,
    "Maraudon": 349,
    "Dire Maul": 429,
    "Scarlet Monastery": 189,
    "Uldaman": 70,
    "Razorfen Downs": 129,
    "Onyxia's Lair": 249,
    "Blackmaw Hold": 2974,
    "Alcaz Prison": 2994,
    "The Shaper's Terrace": 3001,
}

# Short spec names for compact tooltip lines ("BiS Combat SS, Mutilate  ·  #2 Hemo").
SHORT_NAMES = {
    ("druid", "cat"): "Feral Cat",
    ("druid", "bear"): "Feral Bear",
    ("druid", "bearraid"): "Bear Raid",
    ("druid", "resto"): "Resto",
    ("hunter", "bm"): "BM",
    ("hunter", "mm"): "MM",
    ("hunter", "sv"): "Survival",
    ("hunter", "svmelee"): "Melee Survival",
    ("hunter", "t05"): "T0.5 BM/MM",
    ("paladin", "ret"): "Ret",
    ("paladin", "prot"): "Prot",
    ("paladin", "protraid"): "Prot Raid",
    ("priest", "disc"): "Disc",
    ("rogue", "combat_ss"): "Combat SS",
    ("rogue", "combat_bs"): "Combat Daggers",
    ("rogue", "assassination"): "Mutilate",
    ("rogue", "subtlety"): "Hemo",
    ("shaman", "elemental"): "Ele",
    ("shaman", "enhancement"): "Enh",
    ("shaman", "restoration"): "Resto",
    ("warlock", "aff"): "Affliction",
    ("warlock", "demo"): "Demo",
    ("warlock", "destro"): "Destro",
    ("warlock", "smruin"): "SM/Ruin",
    ("warrior", "fury"): "Fury DW",
    ("warrior", "fury2h"): "Fury 2H",
    ("warrior", "prot"): "Prot",
    ("warrior", "protraid"): "Prot Raid",
}

IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
LUA_KEYWORDS = {
    "and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if",
    "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while",
}


# --------------------------------------------------------------------------- serializer

def lua_str(s: str) -> str:
    s = (s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
          .replace("\r", "").replace("\t", " "))
    return f'"{s}"'


def lua_key(k) -> str:
    if isinstance(k, int):
        return f"[{k}]"
    if IDENT.match(k) and k not in LUA_KEYWORDS:
        return k
    return f"[{lua_str(k)}]"


def lua_num(v) -> str:
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    r = round(float(v), 2)
    return str(int(r)) if r == int(r) else repr(r)


def to_lua(v, indent: int = 0) -> str:
    """Serialize v. Short tables stay on one line; longer ones break per element."""
    if v is None:
        return "nil"
    if isinstance(v, (bool, int, float)):
        return lua_num(v)
    if isinstance(v, str):
        return lua_str(v)
    if isinstance(v, (list, tuple)):
        parts = [to_lua(x, indent + 1) for x in v]
    elif isinstance(v, dict):
        parts = [f"{lua_key(k)} = {to_lua(x, indent + 1)}" for k, x in v.items() if x is not None]
    else:
        raise TypeError(type(v))
    if not parts:
        return "{}"
    flat = "{ " + ", ".join(parts) + " }"
    if len(flat) + indent * 2 <= 110 and "\n" not in flat:
        return flat
    pad = "  " * (indent + 1)
    return "{\n" + "".join(f"{pad}{p},\n" for p in parts) + "  " * indent + "}"


# --------------------------------------------------------------------------- sides

SIDES = ("A", "H")

# Vendors and reputations in source texts that carry no (A)/(H) mark of their own.
SOURCE_SIDES = {
    "Gaelden Hammersmith": "A", "Thanthaldis Snowgleam": "A", "Illiyana Moonblaze": "A", "Samuel Hawke": "A",
    "Grunnda Wolfheart": "H", "Jekyll Flandring": "H", "Kelm Hargunth": "H", "Rutherford Twing": "H",
    "The League of Arathor": "A", "Theramore Expeditionary Force": "A",
    "The Defilers": "H", "Darkspear Raiders": "H",
    "Dalria": "A", "Mythrin'dir": "A", "Kulwia": "H", "Daniel Bartlett": "H", "Banalash": "H", "Nata Dawnstrider": "H",
}
HONOR = "PvP reward (honor)"  # either side; says nothing about who can get the item

# Racial abilities in rotation steps, and the race switches some steps have instead.
RACIALS = {"Blood Fury": "H", "Berserking": "H", "Shadowguard": "H",
           "Elune's Light": "A", "Elunes Light": "A", "Eureka!": "A", "Stoneform": "A", "Starshards": "A"}
RACE_SWITCHES = {"[Troll]": "H", "[Night Elf]": "A", "[Gnome]": "A", "[Gnome Eureka - Should Cast]": "A"}

# Rotation advice that names racials: (Alliance text, Horde text).
SIDE_TEXTS = {
    "Race spells: Troll Shadowguard before the pull, Night Elf Elune's Light and Gnome Eureka when your DoTs are up "
    "for 8 to 10 more seconds.": (
        "Race spells: Night Elf Elune's Light and Gnome Eureka when your DoTs are up for 8 to 10 more seconds.",
        "Race spells: Troll Shadowguard before the pull."),
    "Priority: Shadow Word: Pain (if missing) > Devouring Plague (if missing) > Mind Blast > Shadow Word: Death > "
    "Starshards (Night Elf, when it beats Mind Flay and Mind Blast is more than 4 s away) > Inner Focus into Mind Flay "
    "> Mind Flay for 3 ticks.": (
        None,
        "Priority: Shadow Word: Pain (if missing) > Devouring Plague (if missing) > Mind Blast > Shadow Word: Death > "
        "Inner Focus into Mind Flay > Mind Flay for 3 ticks."),
    "Burst window: Blood Fury or Elune's Light, Blade Flurry, Adrenaline Rush, the potion and on-use trinkets "
    "together. Thistle Tea when energy is under 15.": (
        "Burst window: Elune's Light, Blade Flurry, Adrenaline Rush, the potion and on-use trinkets together. "
        "Thistle Tea when energy is under 15.",
        "Burst window: Blood Fury, Blade Flurry, Adrenaline Rush, the potion and on-use trinkets together. "
        "Thistle Tea when energy is under 15."),
    "Thistle Tea at low energy, Adrenaline Rush or Blood Fury in the burst window.": (
        "Thistle Tea at low energy, Adrenaline Rush in the burst window.", None),
    "Open with Lightning Bolt. Use Lightning Mastery, Blood Fury or Berserking on cooldown for burst.": (
        "Open with Lightning Bolt. Use Lightning Mastery on cooldown for burst.", None),
    "Use Frozen Heart of the Mountain, the Major Spellblasting Potion, Eureka! and Blood Fury once Wrack and the DoTs "
    "are up.": (
        "Use Frozen Heart of the Mountain, the Major Spellblasting Potion and Eureka! once Wrack and the DoTs are up.",
        "Use Frozen Heart of the Mountain, the Major Spellblasting Potion and Blood Fury once Wrack and the DoTs are "
        "up."),
    "Use trinkets, the Major Spellblasting Potion and Blood Fury or Berserking together, with a Shadow Bolt cast first "
    "so the buffs cover it.": (
        "Use trinkets and the Major Spellblasting Potion together, with a Shadow Bolt cast first so the buffs cover "
        "it.", None),
    "Use Frozen Heart of the Mountain, the Major Spellblasting Potion, Eureka!, Blood Fury or Berserking together "
    "while Doom is ticking.": (
        "Use Frozen Heart of the Mountain, the Major Spellblasting Potion and Eureka! together while Doom is ticking.",
        "Use Frozen Heart of the Mountain, the Major Spellblasting Potion, Blood Fury or Berserking together while "
        "Doom is ticking."),
}


def side_text(text):
    """A rotation advice line, as { A, H } where it names one side's racials."""
    if text in SIDE_TEXTS:
        a, h = SIDE_TEXTS[text]
        return {"A": a or text, "H": h or text}
    if any(name in text for name in RACIALS):
        print(f"  warning: racials in a text without side versions: {text}", file=sys.stderr)
    return text


def source_side(src):
    """The side of a source: its own `f` mark, else read from its text."""
    if isinstance(src, dict):
        if "f" in src:
            return src["f"]
        src = src["t"]
    text = src
    for mark, side in ((" (A)", "A"), (" (H)", "H")):
        if text.endswith(mark):
            return side
    return next((side for name, side in SOURCE_SIDES.items() if name in text), None)


def pick_side(p):
    """The side an item belongs to: its own restriction, else the side all of its sources are on."""
    if p.get("fac"):
        return p["fac"]
    sides = {source_side(s) for s in p.get("src") or [] if s["t"] != HONOR}
    return sides.pop() if len(sides) == 1 else None


def text_of(src):
    return src["t"] if isinstance(src, dict) else src


def side_source(srcs, only=None):
    """The first source a side can use, per side; one text if that is the same for both or for an item of one side."""
    if not srcs:
        return None
    first = {side: text_of(next((s for s in srcs if source_side(s) in (None, side)), srcs[0])) for side in SIDES}
    if only:
        return first[only]
    return first["A"] if first["A"] == first["H"] else first


def twin_key(slot, p):
    return (re.sub(r" [12]$", "", slot), p.get("ilvl"), p.get("q"), json.dumps(p.get("stats")), json.dumps(p.get("weapon")))


def all_gear(spec):
    """A spec's gear lists: the main one, each side's own set and the raid list, where it has them."""
    yield spec.get("gear") or []
    for view in (spec.get("byFaction") or {}).values():
        yield view.get("gear") or []
    if spec.get("raid"):
        yield spec["raid"].get("gear") or []


def raid_spec_key(spec, specs):
    """For a spec without a raid list: the spec that holds its raid list (bear -> bearraid), as the site links it."""
    if spec.get("raid"):
        return None
    return next((s["key"] for s in specs if s.get("raid") and s["key"].startswith(spec["key"])), None)


def find_twins(class_data):
    """{item id: pick} for one-side items whose equal on the other side (same slot, level and stats) is also listed
    somewhere. Lists are cut off, so some name only one of the two."""
    by_key = {}
    for _, data in class_data:
        for spec in data["specs"]:
            for g in (g for gear in all_gear(spec) for g in gear):
                for p in g["picks"]:
                    side = pick_side(p)
                    if side and not p.get("alt"):
                        by_key.setdefault(twin_key(g["slot"], p), {}).setdefault(side, {})[p["id"]] = p
    twins = {}
    for sides in by_key.values():
        if len(sides) == 2 and all(len(v) == 1 for v in sides.values()):
            (a,), (h,) = sides["A"].values(), sides["H"].values()
            twins[a["id"]], twins[h["id"]] = h, a
    return twins


def both_sides(picks, twins):
    """A slot's picks with each one-side item followed by its equal for the other side."""
    ids = {p["id"] for p in picks}
    out = []
    for p in picks:
        side = pick_side(p)
        out.append({**p, "fac": side})
        other = p.get("alt") or twins.get(p["id"])
        if side and other and other["id"] not in ids:
            # A twin's quality is the item's own when its record has none; a missing icon comes from the client.
            out.append({"id": other["id"], "name": other["name"], "q": other.get("q") or p.get("q"),
                        "icon": other.get("icon"),
                        "ep": p.get("ep"), "src": other.get("src"), "set": other.get("set"),
                        "fac": "H" if side == "A" else "A"})
    return out


def quest_sides(d):
    """{"Quest: X": side} for quests only one side has, read from the gear sources."""
    seen = {}
    for spec in d["specs"]:
        for g in (g for gear in all_gear(spec) for g in gear):
            for p in g["picks"]:
                for s in p.get("src") or []:
                    if s["t"].startswith("Quest: "):
                        side = source_side(s)
                        name = s["t"][:-4] if side else s["t"]
                        seen.setdefault(name, set()).add(side)
    return {name: next(iter(v)) for name, v in seen.items() if len(v) == 1 and None not in v}


# --------------------------------------------------------------------------- shaping

def stats_text(stats) -> str:
    return ", ".join(f"+{v:g} {k}" if isinstance(v, (int, float)) else f"{k} {v}" for k, v in stats)


def link(l):
    if not l:
        return None
    return {"t": l["t"], "id": l["id"]}


# ---- rotation conditions
#
# The rotations are the sim's APLs: one list per class with switches ("Use Summon Hawk") that each
# spec's sim profile turns on or off. Those switches are resolved here, so a spec only shows the
# steps it really uses and no condition that is always true for it.

SIM_ONLY_STEPS = ("Restart sequence", "Wait input delay", "Walk in")


def split_top(expr, word):
    """Splits at ` word ` outside brackets/quotes: "a and (b or c)" -> ["a", "(b or c)"]."""
    parts, depth, quote, start, i, sep = [], 0, False, 0, 0, f" {word} "
    while i < len(expr):
        ch = expr[i]
        if ch == '"':
            quote = not quote
        elif not quote and ch in "([":
            depth += 1
        elif not quote and ch in ")]":
            depth -= 1
        elif not quote and depth == 0 and expr.startswith(sep, i):
            parts.append(expr[start:i])
            i += len(sep)
            start = i
            continue
        i += 1
    parts.append(expr[start:])
    return [p.strip() for p in parts]


def switches(rot, class_key):
    """Name -> True/False for the rotation's on/off switches."""
    known = {}
    for source in (rot.get("options") or {}, rot.get("variables") or {}):
        for name, value in source.items():
            if value in ("true", "false"):
                known[name] = value == "true"
    if class_key == "hunter":  # the hawk sequence's shorthand for two of the switches
        known.setdefault("Use Summon Hawk", False)
        known.setdefault("Use Arcane Shot", False)
        known["~hawk"] = known["Use Summon Hawk"]
        known["~arcane"] = known["Use Arcane Shot"]
    return known


def atom_value(atom, known):
    negate = atom.startswith("not ")
    core = atom[4:] if negate else atom
    m = re.fullmatch(r'option "(.+)" is on', core) or re.fullmatch(r"\[(.+)\]", core)
    name = m.group(1) if m else "~" + core
    if name not in known:
        return None
    return known[name] != negate


def wrapped(atom):
    """True for "(…)" whose first bracket closes at the very end."""
    if not (atom.startswith("(") and atom.endswith(")")):
        return False
    depth = 0
    for i, ch in enumerate(atom):
        depth += ch == "("
        depth -= ch == ")"
        if depth == 0 and i < len(atom) - 1:
            return False
    return True


def resolve(expr, known):
    """Returns True, False or the condition with every resolved switch removed."""
    if not expr:
        return True
    ors = []
    for disjunct in split_top(expr, "or"):
        ands = []
        dead = False
        for atom in split_top(disjunct, "and"):
            if wrapped(atom):
                inner = resolve(atom[1:-1], known)  # a bracketed sub-condition
                if inner is True:
                    continue
                if inner is False:
                    dead = True
                    break
                ands.append(f"({inner})" if " or " in inner else inner)
                continue
            value = atom_value(atom, known)
            if value is False:
                dead = True
                break
            if value is None:
                ands.append(atom)
        if dead:
            continue
        if not ands:
            return True
        ors.append(" and ".join(ands))
    if not ors:
        return False
    return " or ".join(ors) if len(ors) == 1 else " or ".join(f"({o})" if " and " in o else o for o in ors)


def plain(expr):
    """A few readable rewrites of the sim's wording."""
    while wrapped(expr):
        expr = expr[1:-1]
    expr = re.sub(r"\bnot ([A-Z][\w' :-]*?) is (up|ticking|ready|known)\b", r"\1 is not \2", expr)
    expr = expr.replace('sequence("', '"')
    expr = re.sub(r'"[^"]+" \((\d+(?:\.\d+)?)\)', r"\1", expr)  # "Pull range" (25) -> 25
    expr = re.sub(r"^current time ≥ (\d+s)$", r"after the first \1", expr)
    expr = re.sub(r"\b(\d) (\d+[sm])\b", r"\1.\2", expr)  # the source drops decimal points: "1 5s"
    return expr


def plain_at(at):
    """Pre-pull timing: "Sniper Shot cast time * -1" -> "pre-cast"."""
    return "pre-cast" if "cast time * -1" in at else at


def rot_step(step, known):
    text = step.get("text", "")
    if text.startswith(SIM_ONLY_STEPS):
        return None
    when = resolve(step.get("when") or "", known)
    if when is False:
        return None
    if text.startswith("Cast "):
        text = text[5:]
    if text.startswith('Sequence "'):
        text = "In this order"
    text = plain(text)
    out = {"text": text, "when": plain(when) if isinstance(when, str) else None, "link": link(step.get("link"))}
    out["fac"] = next((side for name, side in RACIALS.items() if name in text), None) or RACE_SWITCHES.get(out["when"])
    if step.get("at"):
        out = {"at": plain_at(step["at"]), **out}
    if step.get("steps") and text == "Track the target":
        pass  # one tracking spell per creature type: the step says enough
    elif step.get("steps"):
        out["steps"] = rot_steps(step["steps"], known)
        if not out["steps"]:
            return None
    return out


def rot_steps(steps, known):
    return [x for x in (rot_step(s, known) for s in steps or []) if x]


def split_points(split: str | None):
    if not split:
        return None
    try:
        return [int(x) for x in split.split("/")]
    except ValueError:
        return None


def shape_pick(p):
    return {
        "id": p["id"],
        "name": p["name"],
        "q": p.get("q"),
        "icon": p.get("icon"),
        "ep": p.get("ep"),
        "src": side_source(p.get("src"), p.get("fac")),
        "set": p.get("set"),
        "fac": p.get("fac"),
    }


def shape_talents(t):
    # Ranks come from `string` (Wowhead order = the class layout's order), so trees are not repeated per build.
    return {
        "name": t["name"],
        "use": t.get("use"),
        "string": t.get("string"),
        "split": t.get("split"),
    }


def talent_layout(d):
    """The class's three talent trees: every talent's position, max rank, spell and icon.

    All builds of a class share one layout and their `string` lists ranks in this order; both are
    checked here so a data change that breaks that fails the export instead of drawing wrong trees.
    """
    layout = None
    for spec in d["specs"]:
        for t in spec.get("talents") or []:
            trees = t.get("trees") or []
            names = [[x["name"] for x in tree["talents"]] for tree in trees]
            if layout is None:
                layout = trees
            elif names != [[x["name"] for x in tree["talents"]] for tree in layout]:
                raise SystemExit(f"{d['class']}: talent layout differs in {t['name']}")
            digits = "-".join("".join(str(x["rank"]) for x in tree["talents"]).rstrip("0") for tree in trees)
            if digits.rstrip("-") != (t.get("string") or "").rstrip("-"):
                raise SystemExit(f"{d['class']}: talent string of {t['name']} does not match its ranks")
    if not layout:
        return []
    out = []
    for tree in layout:
        talents = []
        for x in tree["talents"]:
            req = x.get("req")
            talents.append({
                "name": x["name"],
                "max": x["max"],
                "row": x["row"],
                "col": x["col"],
                "spell": x.get("spellId"),
                "icon": x.get("icon"),
                "req": [req["rowIdx"], req["colIdx"]] if req else None,
            })
        out.append({"tree": tree["tree"], "talents": talents})
    return out


def short_name(class_key, spec):
    return SHORT_NAMES.get((class_key, spec["key"]), spec["name"])


def later(x):
    """The better item that replaces a consumable once it is out in WoW Forever."""
    if not x:
        return None
    return {"id": x.get("id"), "name": x["name"], "what": x.get("what"), "when": x.get("when")}


def shape_gear(gear, twins):
    return [{"slot": g["slot"], "picks": [shape_pick(p) for p in both_sides(g["picks"], twins)]} for g in gear]


# Materials per enchant, keyed by the pick's itemId; written by tools/fetch_enchant_mats.py.
MATS_FILE = Path(__file__).resolve().parent / "enchant_mats.json"
ENCHANT_MATS = json.loads(MATS_FILE.read_text(encoding="utf-8")) if MATS_FILE.exists() else {}
MISSING_MATS: set[str] = set()


def enchant_mats(p):
    """{"mats": [{id, n, name}], "gold": n, "quest": true} for an enchant pick, or {} when unknown."""
    entry = ENCHANT_MATS.get(str(p.get("itemId")))
    if not entry:
        MISSING_MATS.add(p["name"])
        return {}
    out = {"mats": [{"id": m["id"], "n": m["n"], "name": m["name"]} for m in entry["mats"]]}
    if entry.get("gold"):
        out["gold"] = entry["gold"]
    if entry.get("via") == "quest":
        out["quest"] = True
    return out


def shape_spec(s, class_key, twins, specs):
    talents = s.get("talents") or []
    detect = next((t for t in talents if t.get("use") == "raid"), talents[0] if talents else None)
    rot = s.get("rotation") or {}
    return {
        "key": s["key"],
        "name": s["name"],
        "short": short_name(class_key, s),
        "role": s.get("role"),
        "summary": s.get("summary"),
        "split": split_points(detect.get("split")) if detect else None,
        "weights": s.get("weights") or {},
        "pseudo": s.get("weights_pseudo") or None,
        "caps": s.get("caps") or None,
        "gear": shape_gear(s.get("gear") or [], twins),
        # A side's own set, where the best set needs an item only the other side can get.
        "byFaction": {side: {"note": v.get("note"), "ep": v.get("ep"), "gear": shape_gear(v.get("gear") or [], twins)}
                      for side, v in (s.get("byFaction") or {}).items()} or None,
        # The raid list (Hyjal Summit, The Barrow Deeps, Onyxia's Lair loot), shown instead when the Raid list is chosen.
        "raid": {"ep": s["raid"].get("ep"), "note": " ".join(s["raid"].get("gear_notes") or []) or None,
                 "gear": shape_gear(s["raid"].get("gear") or [], twins)} if s.get("raid") else None,
        "raidSpec": raid_spec_key(s, specs),
        "enchants": [
            {
                "slot": e["slot"],
                "picks": [
                    {
                        "spell": p.get("spellId"),
                        "item": p.get("itemId"),
                        "name": p["name"],
                        "icon": p.get("icon"),
                        "stats": stats_text(p.get("stats") or []),
                        "ep": p.get("ep"),
                        "src": side_source(p.get("src")),
                        **enchant_mats(p),
                    }
                    for p in e["picks"]
                ],
            }
            for e in s.get("enchants") or []
        ],
        "talents": [shape_talents(t) for t in talents],
        "rotation": {
            "summary": [side_text(line) for line in rot.get("summary") or []],
            "prepull": rot_steps(rot.get("prepull"), switches(rot, class_key)),
            "priority": rot_steps(rot.get("priority"), switches(rot, class_key)),
        },
        "consumables": [
            {
                "group": c["group"],
                "note": c.get("note") or None,
                "items": [{"id": i.get("id"), "name": i["name"], "what": i.get("what"), "note": i.get("note") or None,
                           "later": later(i.get("later"))}
                          for i in c.get("items") or []],
            }
            for c in s.get("consumables") or []
        ],
    }


# Raid sources -> (zone, boss). "Hyjal Summit or The Barrow Deeps (boss not listed yet)" names no one place and is left out.
RAID_SOURCES = (
    (re.compile(r"^Raid: (?P<zone>[^:(]+?): (?P<boss>.+)$"), None),
    (re.compile(r"^Raid: (?P<zone>Onyxia's Lair)$"), "Onyxia"),
    (re.compile(r"^Raid: (?P<zone>[^:(]+?) \(boss not listed yet\)$"), "Boss not listed yet"),
    (re.compile(r"^Tier token \((?P<part>[^)]+)\) from (?P<boss>[^,]+), (?P<zone>[^;]+);"), None),
)
MISSING_RAID_IDS: set[str] = set()


def raid_source(text):
    for pattern, boss in RAID_SOURCES:
        m = pattern.match(text)
        if m and " or " not in m.group("zone"):
            boss = boss or m.group("boss")
            return m.group("zone"), boss[:1].upper() + boss[1:]  # "trash" -> "Trash"
    return None


def raid_zones(d):
    """Raids in the same shape as the dungeons: every boss and the items its raid lists name, so the dungeon helper
    and the Dungeons page also work in raids. The raid lists are the only source; ranks come from the addon."""
    zones = {}
    for spec in d["specs"]:
        for g in (spec.get("raid") or {}).get("gear") or []:
            slot = re.sub(r" [12]$", "", g["slot"])
            for p in g["picks"]:
                for src in p.get("src") or []:
                    where = raid_source(src["t"])
                    if not where:
                        continue
                    items = zones.setdefault(where[0], {}).setdefault(where[1], {})
                    items.setdefault(p["id"], {"id": p["id"], "name": p["name"], "q": p.get("q"), "slot": slot,
                                               "fac": pick_side(p), "for": []})
    return [
        {
            "zone": zone,
            "instance": INSTANCE_IDS.get(zone),
            "raid": True,
            # Bosses in the order the lists first name them; the unknown ones last.
            "bosses": [{"boss": boss, "fac": None, "items": list(items.values())}
                       for boss, items in sorted(bosses.items(), key=lambda b: b[0] == "Boss not listed yet")],
        }
        for zone, bosses in zones.items()
    ]


def shape_class(d, twins):
    missing = sorted({z["zone"] for z in d.get("dungeons") or []} - INSTANCE_IDS.keys())
    if missing:
        print(f"  warning: no instance id for {missing}; matched by name only", file=sys.stderr)
    MISSING_RAID_IDS.update({z["zone"] for z in raid_zones(d)} - INSTANCE_IDS.keys())
    legacy = d.get("legacy") or {}
    quests = quest_sides(d)
    return {
        "name": d["name"],
        "color": d.get("color"),
        "updated": d.get("updated"),
        "intro": d.get("intro"),
        "specs": [shape_spec(s, d["class"], twins, d["specs"]) for s in d["specs"]],
        "talentTrees": talent_layout(d),
        "dungeons": [
            {
                "zone": z["zone"],
                "instance": INSTANCE_IDS.get(z["zone"]),
                "bosses": [
                    {
                        "boss": b["boss"],
                        "fac": quests.get(b["boss"]),
                        "items": [
                            {"id": i["id"], "name": i["name"], "q": i.get("q"), "slot": i.get("slot"),
                             "fac": i.get("fac"),
                             "for": [{"spec": f["spec"], "rank": f["rank"]} for f in i.get("for") or []]}
                            for i in b.get("items") or []
                        ],
                    }
                    for b in z.get("bosses") or []
                ],
            }
            for z in d.get("dungeons") or []
        ] + raid_zones(d),
        "legacy": {
            "intro": legacy.get("intro"),
            "perks": {name: {"tree": v[0], "tier": v[1], "max": v[2], "desc": v[3]}
                      for name, v in (legacy.get("perks") or {}).items()},
            "builds": [{"name": b["name"], "use": b.get("use"), "note": b.get("note"),
                        "perks": [[p[0], p[1]] for p in b.get("perks") or []]}
                       for b in legacy.get("builds") or []],
        },
        "leveling": [{"name": l["name"], "string": l.get("string"), "order": l.get("order") or []}
                     for l in d.get("leveling") or []],
    }


# Guide slot -> slot group, as in Core/Data.lua: ring and trinket slots are ranked together.
SLOT_GROUP = {"Ring 1": "Rings", "Ring 2": "Rings", "Trinket 1": "Trinkets", "Trinket 2": "Trinkets"}


def spec_ranks(spec, side, twins, raid=False):
    """{item id: (rank, is_bis)} for one spec, side and list, ranked the same way as BuildSpecIndex in Core/Data.lua.
    A spec without a raid list keeps its pre-raid list there, as in the addon."""
    gear = []
    own = spec.get("raid") if raid and spec.get("raid") else (spec.get("byFaction") or {}).get(side)
    for g in (own or spec).get("gear") or []:
        picks = [p for p in both_sides(g["picks"], twins) if p["fac"] in (None, side)]
        gear.append({"slot": g["slot"], "picks": picks})
    groups, order = {}, []
    for g in gear:
        key = SLOT_GROUP.get(g["slot"], g["slot"])
        if key not in groups:
            groups[key] = {"bis": set(), "picks": [], "seen": set()}
            order.append(key)
        # Paired slots: the first pick the other slot does not already have.
        best = next((p["id"] for p in g["picks"] if p["id"] not in groups[key]["bis"]), None)
        if best:
            groups[key]["bis"].add(best)
    for g in gear:
        grp = groups[SLOT_GROUP.get(g["slot"], g["slot"])]
        for p in g["picks"]:
            if p["id"] not in grp["seen"]:
                grp["seen"].add(p["id"])
                grp["picks"].append(p)
    ranks = {}
    for key in order:
        grp = groups[key]
        picks = sorted(grp["picks"], key=lambda p: (p["id"] not in grp["bis"], -(p.get("ep") or 0)))
        for rank, p in enumerate(picks, 1):
            ranks[p["id"]] = (rank, p["id"] in grp["bis"])
    return ranks


def item_index(class_data, twins):
    """Cross-class index: spec list plus, per list and side ("A", "H", "raidA", "raidH") and item, "specIndex:rank"
    entries ("b" marks BiS)."""
    lists = [(prefix + side, side, prefix == "raid") for prefix in ("", "raid") for side in SIDES]
    specs, classes, items = [], {}, {key: {} for key, _, _ in lists}
    for token, data in class_data:
        classes[token] = {"name": data["name"], "color": "ff" + (data.get("color") or "#ffffff").lstrip("#").lower()}
        for spec in data["specs"]:
            specs.append([token, spec["key"], spec["name"], short_name(data["class"], spec)])
            idx = len(specs)
            for key, side, raid in lists:
                for item_id, (rank, bis) in spec_ranks(spec, side, twins, raid).items():
                    items[key].setdefault(item_id, []).append(f"{idx}:{'b' if bis else ''}{rank}")
    return {
        "classes": classes,
        "specs": specs,
        "items": {key: {item_id: ";".join(v) for item_id, v in sorted(items[key].items())} for key in items},
    }


INDEX_HEADER = """-- Generated by tools/export_data.py from the WoW Forever guides ({updated}). Do not edit by hand.
-- Cross-class item ranks for the "other classes" tooltip option; built only when that option is on.
local _, ns = ...

ns.Data:RegisterItemIndex(function()
return {body}
end)
"""


HEADER = """\
-- Generated by tools/export_data.py from the WoW Forever guides ({updated}). Do not edit by hand.
local _, ns = ...

ns.Data:RegisterClass("{token}", function()
return {body}
end)
"""


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("src", nargs="?", default=os.environ.get("FOREVERGUIDES_DATA"), help="path to site/data")
    ap.add_argument("--out", default=str(Path(__file__).resolve().parent.parent / "Data"))
    args = ap.parse_args()
    if not args.src:
        ap.error("give the path to site/data or set FOREVERGUIDES_DATA")
    src, out = Path(args.src), Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    classes = json.loads((src / "classes.json").read_text(encoding="utf-8"))
    class_data = [
        (c["class"].upper(), json.loads((src / f"{c['class']}.json").read_text(encoding="utf-8"))) for c in classes
    ]
    twins = find_twins(class_data)
    files = []
    for token, data in class_data:
        name = f"{data['name'].replace(' ', '')}.lua"
        body = to_lua(shape_class(data, twins))
        text = HEADER.format(updated=data.get("updated", "?"), token=token, body=body)
        (out / name).write_text(text, encoding="utf-8", newline="\n")
        files.append(name)
        print(f"  {name:<12} {len(text.encode('utf-8')) / 1024:7.1f} KB")

    index = to_lua(item_index(class_data, twins))
    updated = max((d.get("updated") or "") for _, d in class_data)
    text = INDEX_HEADER.format(updated=updated, body=index)
    (out / "ItemIndex.lua").write_text(text, encoding="utf-8", newline="\n")
    files.append("ItemIndex.lua")
    print(f"  {'ItemIndex.lua':<12} {len(text.encode('utf-8')) / 1024:7.1f} KB")

    (out / "Data.xml").write_text(
        '<Ui xmlns="http://www.blizzard.com/wow/ui/">\n'
        + "".join(f'  <Script file="{f}"/>\n' for f in files)
        + "</Ui>\n",
        encoding="utf-8", newline="\n",
    )
    print(f"wrote {len(files)} class files and Data.xml to {out}")
    if MISSING_RAID_IDS:
        print(f"  note: no instance id for raids {sorted(MISSING_RAID_IDS)}; matched by name only", file=sys.stderr)
    if MISSING_MATS:
        print(f"  warning: no materials for {sorted(MISSING_MATS)}; run tools/fetch_enchant_mats.py", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
