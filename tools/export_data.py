#!/usr/bin/env python3
"""Export the WoW Forever guide data (site/data/*.json) into Lua tables for the addon.

Usage:
    python tools/export_data.py <path-to-site/data> [--out Data]

The source folder can also be given with the FOREVERGUIDES_DATA environment variable.
Only the fields the addon reads are kept, so the generated files stay small and load fast.
Each class is wrapped in a loader function: the addon builds the table for the player's
class only and drops the other loaders, so their tables are never created.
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
    "Blackmaw Hold": 2974,
    "Alcaz Prison": 2994,
    "The Shaper's Terrace": 3001,
}

# Short spec names for compact tooltip lines ("BiS Combat SS, Mutilate  ·  #2 Hemo").
SHORT_NAMES = {
    ("druid", "cat"): "Feral Cat",
    ("druid", "bear"): "Feral Bear",
    ("druid", "resto"): "Resto",
    ("hunter", "bm"): "BM",
    ("hunter", "mm"): "MM",
    ("hunter", "sv"): "Survival",
    ("hunter", "svmelee"): "Melee Survival",
    ("hunter", "t05"): "T0.5 BM/MM",
    ("paladin", "ret"): "Ret",
    ("paladin", "prot"): "Prot",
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
    src = p.get("src") or []
    return {
        "id": p["id"],
        "name": p["name"],
        "q": p.get("q"),
        "icon": p.get("icon"),
        "ep": p.get("ep"),
        "src": src[0]["t"] if src else None,
        "set": p.get("set"),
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


def shape_spec(s, class_key):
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
        "gear": [{"slot": g["slot"], "picks": [shape_pick(p) for p in g["picks"]]} for g in s.get("gear") or []],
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
                        "src": (p.get("src") or [None])[0],
                    }
                    for p in e["picks"]
                ],
            }
            for e in s.get("enchants") or []
        ],
        "talents": [shape_talents(t) for t in talents],
        "rotation": {
            "summary": rot.get("summary") or [],
            "prepull": rot_steps(rot.get("prepull"), switches(rot, class_key)),
            "priority": rot_steps(rot.get("priority"), switches(rot, class_key)),
        },
        "consumables": [
            {
                "group": c["group"],
                "note": c.get("note") or None,
                "items": [{"id": i.get("id"), "name": i["name"], "what": i.get("what"), "note": i.get("note") or None}
                          for i in c.get("items") or []],
            }
            for c in s.get("consumables") or []
        ],
    }


def shape_class(d):
    missing = sorted({z["zone"] for z in d.get("dungeons") or []} - INSTANCE_IDS.keys())
    if missing:
        print(f"  warning: no instance id for {missing}; matched by name only", file=sys.stderr)
    legacy = d.get("legacy") or {}
    return {
        "name": d["name"],
        "color": d.get("color"),
        "updated": d.get("updated"),
        "intro": d.get("intro"),
        "specs": [shape_spec(s, d["class"]) for s in d["specs"]],
        "talentTrees": talent_layout(d),
        "dungeons": [
            {
                "zone": z["zone"],
                "instance": INSTANCE_IDS.get(z["zone"]),
                "bosses": [
                    {
                        "boss": b["boss"],
                        "items": [
                            {"id": i["id"], "name": i["name"], "q": i.get("q"), "slot": i.get("slot"),
                             "for": [{"spec": f["spec"], "rank": f["rank"]} for f in i.get("for") or []]}
                            for i in b.get("items") or []
                        ],
                    }
                    for b in z.get("bosses") or []
                ],
            }
            for z in d.get("dungeons") or []
        ],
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


def spec_ranks(spec):
    """{item id: (rank, is_bis)} for one spec, ranked the same way as BuildSpecIndex in Core/Data.lua."""
    groups, order = {}, []
    for g in spec.get("gear") or []:
        key = SLOT_GROUP.get(g["slot"], g["slot"])
        if key not in groups:
            groups[key] = {"bis": set(), "picks": [], "seen": set()}
            order.append(key)
        if g["picks"]:
            groups[key]["bis"].add(g["picks"][0]["id"])
    for g in spec.get("gear") or []:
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


def item_index(class_data):
    """Cross-class index: spec list plus, per item, "specIndex:rank" entries ("b" marks BiS)."""
    specs, classes, items = [], {}, {}
    for token, data in class_data:
        classes[token] = {"name": data["name"], "color": "ff" + (data.get("color") or "#ffffff").lstrip("#").lower()}
        for spec in data["specs"]:
            specs.append([token, spec["key"], spec["name"], short_name(data["class"], spec)])
            idx = len(specs)
            for item_id, (rank, bis) in spec_ranks(spec).items():
                items.setdefault(item_id, []).append(f"{idx}:{'b' if bis else ''}{rank}")
    return {
        "classes": classes,
        "specs": specs,
        "items": {item_id: ";".join(v) for item_id, v in sorted(items.items())},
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
    files, class_data = [], []
    for c in classes:
        key = c["class"]
        data = json.loads((src / f"{key}.json").read_text(encoding="utf-8"))
        token = key.upper()
        name = f"{data['name'].replace(' ', '')}.lua"
        body = to_lua(shape_class(data))
        text = HEADER.format(updated=data.get("updated", "?"), token=token, body=body)
        (out / name).write_text(text, encoding="utf-8", newline="\n")
        files.append(name)
        class_data.append((token, data))
        print(f"  {name:<12} {len(text.encode('utf-8')) / 1024:7.1f} KB")

    index = to_lua(item_index(class_data))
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
    return 0


if __name__ == "__main__":
    sys.exit(main())
