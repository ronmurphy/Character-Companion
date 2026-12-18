#!/usr/bin/env python3
"""Builds app/data/srd_monsters.json (the 2014 rules, SRD 5.1) and app/data/srd_monsters_2024.json
(the 2024 rules, SRD 5.2): every SRD creature's stat block, in the app's shape (core/monsters.gd).
Source: 5e-bits/5e-database's 5e-SRD-Monsters.json (the System Reference Document 5.1 and 5.2 by
Wizards of the Coast LLC, CC-BY-4.0; the project MIT). Only the SRD: nothing else.
  curl -sfL -o /tmp/srd/m.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/2014/en/5e-SRD-Monsters.json
  python3 -I app/tools/srd_monsters.py /tmp/srd/m.json app/data/srd_monsters.json
  curl -sfL -o /tmp/srd/m24.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/2024/en/5e-SRD-Monsters.json
  python3 -I app/tools/srd_monsters.py /tmp/srd/m24.json app/data/srd_monsters_2024.json 2024
Each gets "group": creature (beasts), npc (humanoids) or monster (the rest), for the + Token chips.
2024 adds "bonus" (bonus actions) and "gear"; its spellcasting lists its spells in the text, and
damage that counts only sometimes ("plus 2 (1d4) if the attack roll had Advantage", "or 12 (2d8 + 3)
if the target is Grappled") is left out of what the Roll button rolls (it stays in the text)."""
import json, re, sys

Y2024 = len(sys.argv) > 3 and sys.argv[3] == "2024"

AB = ["strength", "dexterity", "constitution", "intelligence", "wisdom", "charisma"]
SHORT = {"STR": "STR", "DEX": "DEX", "CON": "CON", "INT": "INT", "WIS": "WIS", "CHA": "CHA"}

def speed(s):
    out = []
    for k, v in s.items():
        if k == "hover":
            continue
        out.append(v if k == "walk" else "%s %s" % (k, v))
    if s.get("hover"):
        out[-1] += " (hover)"
    return ", ".join(out)

def senses(s):
    out = []
    for k, v in s.items():
        if k == "passive_perception":
            continue
        out.append("%s %s" % (k.replace("_", " "), v))
    if "passive_perception" in s:
        out.append("passive perception %d" % s["passive_perception"])
    return ", ".join(out)

def profs(m, kind):
    out = []
    for p in m.get("proficiencies", []):
        idx = p["proficiency"]["index"]
        name = p["proficiency"]["name"]
        if kind == "save" and idx.startswith("saving-throw-"):
            out.append("%s %+d" % (name.split(": ")[1], p["value"]))
        elif kind == "skill" and idx.startswith("skill-"):
            out.append("%s %+d" % (name.split(": ")[1], p["value"]))
    return ", ".join(out)

def dmg_list(d):
    out = []
    for x in d or []:
        if "damage_dice" in x and "damage_type" in x:
            out.append({"dice": x["damage_dice"].replace(" ", ""), "type": x["damage_type"]["name"].lower()})
        elif "from" in x:  # a choice ("one of these"): the first
            opts = x["from"].get("options", [])
            if opts and "damage_dice" in opts[0]:
                out.append({"dice": opts[0]["damage_dice"].replace(" ", ""), "type": opts[0]["damage_type"]["name"].lower()})
    return out

DMG = re.compile(r"(\d+)(?: \((\d+d\d+(?:\s*[+\u2212-]\s*\d+)?)\))? ([A-Z][a-z]+) damage")

# 2024: the damage the hit (or the failed save) always does, read from the text: an "or N (…)"
# alternative and an extra "plus N (…) … if / while / when …" are left out. None: no such clause.
def text_dmg(desc):
    m = re.search(r"\b(?:Hit|Failure): ", desc)
    if not m:
        return None
    end = re.search(r"\.(?=\s+[A-Z]|\s*$)", desc[m.end():])
    clause = desc[m.end(): m.end() + end.start()] if end else desc[m.end():]
    found = list(DMG.finditer(clause))
    out = []
    for i, f in enumerate(found):
        before = clause[found[i - 1].end() if i else 0: f.start()]
        after = clause[f.end(): found[i + 1].start() if i + 1 < len(found) else len(clause)]
        after = re.split(r"[,;\u2014]", after)[0]
        if i and (re.search(r"\bor\s*$", before) or re.search(r"\b(if|while|when|unless)\b", after)):
            continue
        dice = (f.group(2) or f.group(1)).replace(" ", "").replace("\u2212", "-")
        out.append({"dice": dice, "type": f.group(3).lower()})
    return out

# 2024: the damage that counts only sometimes, as in-app tags (core/in_app.gd; never shown in the
# stat block): [{"do": "extra" (added) or "instead" (in place of the first damage), "dice",
# "type", "if": advantage | bloodied (the monster) | target_bloodied | target_grappled | charge
# (it moved "ft" or more straight at the target), "size": the largest target it works on, "cond": a
# condition it also puts on (a charge's Prone), "said": the rule's words}]. ui/dm_card.gd dmg_now
# applies them.
def cond_of(words):
    w = words.lower()
    if "advantage" in w:
        return "advantage"
    if "feet straight" in w:
        return "charge"
    if "target is bloodied" in w:
        return "target_bloodied"
    if "bloodied" in w:
        return "bloodied"
    if "grappled" in w:
        return "target_grappled"
    return None

def riders(desc):
    out = []
    m = re.search(r"\b(?:Hit|Failure): ", desc)
    if not m:
        return out
    end = re.search(r"\.(?=\s+[A-Z]|\s*$)", desc[m.end():])
    clause = desc[m.end(): m.end() + end.start()] if end else desc[m.end():]
    found = list(DMG.finditer(clause))
    for i, f in enumerate(found):
        if not i:
            continue
        before = clause[found[i - 1].end(): f.start()]
        after = re.split(r"[,;\u2014]", clause[f.end(): found[i + 1].start() if i + 1 < len(found) else len(clause)])[0]
        alt = re.search(r"\bor\s*$", before)
        c = re.search(r"\b(?:if|while|when|unless)\b.*", after)
        if not (alt or c):
            continue
        said = c.group(0).strip() if c else ""
        kind = cond_of(said)
        if kind:
            r = {"do": "instead" if alt else "extra", "dice": (f.group(2) or f.group(1)).replace(" ", "").replace("\u2212", "-").replace("\u2013", "-"),
                "type": f.group(3).lower(), "if": kind, "said": said}
            ft = re.search(r"moved (\d+)\+ feet", said)
            if ft:
                r["ft"] = int(ft.group(1))
            out.append(r)
    # "If the target is a Large or smaller creature and the boar moved 20+ feet straight toward it
    # immediately before the hit, the target takes an extra 7 (2d6) Slashing damage …"
    # "… and has the Prone condition": "cond" (the DM's card puts it on the target with the hit).
    for x in re.finditer(r"If (?:the )?target is (?:a )?(\w+) or smaller(?: creature)? and the [\w ]+? moved (\d+)\+ feet straight toward it immediately before the hit, the target takes an extra (\d+) \((\d+d\d+(?:\s*[+\u2212\u2013-]\s*\d+)?)\) ([A-Z][a-z]+) damage( and has the Prone condition)?", desc):
        r = {"do": "extra", "dice": x.group(4).replace(" ", ""), "type": x.group(5).lower(), "if": "charge", "ft": int(x.group(2)), "size": x.group(1).capitalize(),
            "said": "if it moved %s+ feet straight at a %s or smaller target" % (x.group(2), x.group(1).capitalize())}
        if x.group(6):
            r["cond"] = "Prone"
        out.append(r)
    return out

def spells_text(sc):
    by = {}
    for sp in sc.get("spells", []):
        u = sp.get("usage", {})
        k = "At will" if u.get("type") == "at will" else ("%d/day each" % u.get("times", 1) if u.get("type") == "per day" else u.get("type", "").capitalize())
        by.setdefault(k, []).append(sp["name"])
    return " ".join("%s: %s." % (k, ", ".join(v)) for k, v in by.items())

def usage_text(u):
    if u.get("type") == "recharge on roll":  # the SRD's own words: "Recharge 5–6" (it comes back on a 5 or 6 on a d6)
        lo = int(u.get("min_value", 6))
        return "Recharge %s" % ("%d\u20136" % lo if lo < 6 else "6")
    if u.get("type") == "per day":
        return "%d/day" % u.get("times", 1) + (", %d/day in lair" % u["times_in_lair"] if u.get("times_in_lair") else "")
    return u.get("type", "")

def action(a):
    e = {"name": a["name"], "desc": a.get("desc", "")}
    if Y2024 and a.get("spellcasting"):
        e["desc"] = e["desc"].rstrip() + " " + spells_text(a["spellcasting"])
    if "attack_bonus" in a:
        e["hit"] = a["attack_bonus"]
    d = dmg_list(a.get("damage"))
    if Y2024:
        t = text_dmg(a.get("desc", ""))
        if t and (len(t) < len(d) or not d):  # none found in the clause (Swallow: it comes later): 5e-bits' own
            d = t
        r = riders(a.get("desc", ""))
        if r:
            e["in_app"] = r
    if d:
        e["dmg"] = d
    if "dc" in a:
        e["dc"] = {"n": a["dc"]["dc_value"], "ab": a["dc"]["dc_type"]["name"]}
    u = a.get("usage")
    if u:
        e["usage"] = usage_text(u)
        if u.get("type") == "recharge on roll":
            e["recharge"] = int(u.get("min_value", 6))  # for the app: back on this or higher on a d6
    return e

def group(m):
    t = m["type"]
    if "beast" in t:
        return "creature"
    if t == "humanoid":
        return "npc"
    return "monster"

def shape(m):
    ac = m["armor_class"][0]["value"] if m.get("armor_class") else 10
    o = {"name": m["name"], "size": m["size"] if not Y2024 else m["size"].replace(" or small", " or Small"), "type": m["type"], "alignment": m.get("alignment", ""),
         "ac": ac, "hp": m["hit_points"], "hp_roll": m.get("hit_points_roll", m.get("hit_dice", "")).replace(" ", ""),
         "speed": speed(m.get("speed", {})), "abilities": [m[a] for a in AB],
         "cr": m["challenge_rating"], "xp": m.get("xp", 0), "prof": m.get("proficiency_bonus", 2),
         "senses": senses(m.get("senses", {})), "languages": m.get("languages", "")}
    # The armour behind the AC ("15 (leather armor, shield)"): a 2014 stat block has no Gear line,
    # so the loot claim takes these (core/loot.gd gear_of).
    arm = [x["name"] for a in m.get("armor_class", []) if a.get("type") == "armor" for x in a.get("armor", [])]
    if arm and not Y2024:
        o["armor"] = arm
    for key, src in [("vulnerable", "damage_vulnerabilities"), ("resist", "damage_resistances"), ("immune", "damage_immunities")]:
        if m.get(src):
            o[key] = ", ".join(m[src])
    if m.get("condition_immunities"):
        o["cond_immune"] = ", ".join(c["name"] for c in m["condition_immunities"])
    s = profs(m, "save")
    if s:
        o["saves"] = s
    s = profs(m, "skill")
    if s:
        o["skills"] = s
    if m.get("special_abilities"):
        o["traits"] = [{"name": t["name"] + (" (%s)" % usage_text(t["usage"]) if Y2024 and t.get("usage") else ""),
            "desc": t["desc"] + (" " + spells_text(t["spellcasting"]) if Y2024 and t.get("spellcasting") else "")} for t in m["special_abilities"]]
    if m.get("actions"):
        o["actions"] = [action(a) for a in m["actions"]]
    if m.get("bonus_actions"):
        o["bonus"] = [action(a) for a in m["bonus_actions"]]
    if Y2024 and m.get("gear"):
        o["gear"] = m["gear"]
    if m.get("reactions"):
        o["reactions"] = [{"name": r["name"], "desc": r["desc"]} if not Y2024 else action(r) for r in m["reactions"]]
    if m.get("legendary_actions"):
        o["legendary"] = [action(a) for a in m["legendary_actions"]]
        if Y2024:  # 5e-bits lacks the count; SRD 5.2's text gives every one "Legendary Action Uses: 3", "(4 in Lair)" exactly for those with a lair
            o["leg_uses"] = [3, 4] if m.get("xp_in_lair") else [3]
    o["group"] = group(m)
    if Y2024:
        o["ed"] = "2024"
    return o

# SRD fixes applied after shaping, so a rebuild keeps them (the monster sweep, 2026-12-17).
def _sickle_necrotic(o):  # SRD 5.2 Cultist: "3 (1d4 + 1) Slashing damage plus 1 Necrotic damage"
    for a in o.get("actions", []):
        if a.get("name") == "Ritual Sickle" and not any(x.get("type") == "necrotic" for x in a.get("dmg", [])):
            a.setdefault("dmg", []).append({"dice": "1", "type": "necrotic"})

FIXES = {
    "2014": {
        "cult-fanatic": {"hp": 33, "hp_roll": "6d8+6"},     # SRD 5.1: "Hit Points 33 (6d8 + 6)" (5e-bits: 22, 6d8-5)
        "lizardfolk": {"ac": 15},                          # "Armor Class 15 (natural armor, shield)": armor_class[0] is 13
        "azer": {"ac": 17},                                # "Armor Class 17 (natural armor, shield)"
        "basilisk": {"ac": 15},                            # "Armor Class 15 (natural armor)"
        "brass-dragon-wyrmling": {"xp": 200},              # "Challenge 1 (200 XP)"
        "deep-gnome-svirfneblin": {"xp": 100},             # "Challenge 1/2 (100 XP)"
        "dretch": {"xp": 50},                              # "Challenge 1/4 (50 XP)"
        "riding-horse": {"xp": 50},                        # "Challenge 1/4 (50 XP)"
    },
    "2024": {
        "archmage": {"xp": 8400},                          # SRD 5.2: "CR 12 (XP 8,400; PB +4)"
        "cultist": _sickle_necrotic,
    },
}

def main(src, out):
    data = json.load(open(src))
    monsters = {m["index"]: shape(m) for m in data}
    for k, fx in FIXES["2024" if Y2024 else "2014"].items():
        if k in monsters:
            fx(monsters[k]) if callable(fx) else monsters[k].update(fx)
    json.dump({"_source": "System Reference Document %s by Wizards of the Coast LLC, CC-BY-4.0 (https://creativecommons.org/licenses/by/4.0/). Data shaped from the 5e-bits/5e-database project (MIT)." % ("5.2" if Y2024 else "5.1"),
               "monsters": monsters}, open(out, "w"), indent="\t", ensure_ascii=False)
    print(len(monsters), "creatures →", out)

main(sys.argv[1], sys.argv[2])
