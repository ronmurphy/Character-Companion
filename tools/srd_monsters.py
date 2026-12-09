#!/usr/bin/env python3
"""Builds app/data/srd_monsters.json: every SRD 5.1 creature's stat block, in the app's shape
(core/monsters.gd). Source: 5e-bits/5e-database's 5e-SRD-Monsters.json (the System Reference
Document 5.1 by Wizards of the Coast LLC, CC-BY-4.0; the project MIT). Only the SRD: nothing else.
  curl -sfL -o /tmp/srd/m.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/2014/en/5e-SRD-Monsters.json
  python3 -I app/tools/srd_monsters.py /tmp/srd/m.json app/data/srd_monsters.json
Each gets "group": creature (beasts), npc (humanoids) or monster (the rest), for the + Token chips."""
import json, sys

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

def action(a):
    e = {"name": a["name"], "desc": a.get("desc", "")}
    if "attack_bonus" in a:
        e["hit"] = a["attack_bonus"]
    d = dmg_list(a.get("damage"))
    if d:
        e["dmg"] = d
    if "dc" in a:
        e["dc"] = {"n": a["dc"]["dc_value"], "ab": a["dc"]["dc_type"]["name"]}
    u = a.get("usage")
    if u:
        if u.get("type") == "recharge on roll":
            e["usage"] = "recharge on roll %s" % u.get("dice", "1d6")
        elif u.get("type") == "per day":
            e["usage"] = "%d/day" % u.get("times", 1)
        else:
            e["usage"] = u.get("type", "")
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
    o = {"name": m["name"], "size": m["size"], "type": m["type"], "alignment": m.get("alignment", ""),
         "ac": ac, "hp": m["hit_points"], "hp_roll": m.get("hit_points_roll", m.get("hit_dice", "")).replace(" ", ""),
         "speed": speed(m.get("speed", {})), "abilities": [m[a] for a in AB],
         "cr": m["challenge_rating"], "xp": m.get("xp", 0), "prof": m.get("proficiency_bonus", 2),
         "senses": senses(m.get("senses", {})), "languages": m.get("languages", "")}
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
        o["traits"] = [{"name": t["name"], "desc": t["desc"]} for t in m["special_abilities"]]
    if m.get("actions"):
        o["actions"] = [action(a) for a in m["actions"]]
    if m.get("reactions"):
        o["reactions"] = [{"name": r["name"], "desc": r["desc"]} for r in m["reactions"]]
    if m.get("legendary_actions"):
        o["legendary"] = [action(a) for a in m["legendary_actions"]]
    o["group"] = group(m)
    return o

def main(src, out):
    data = json.load(open(src))
    monsters = {m["index"]: shape(m) for m in data}
    json.dump({"_source": "System Reference Document 5.1 by Wizards of the Coast LLC, CC-BY-4.0 (https://creativecommons.org/licenses/by/4.0/). Data shaped from the 5e-bits/5e-database project (MIT).",
               "monsters": monsters}, open(out, "w"), indent="\t", ensure_ascii=False)
    print(len(monsters), "creatures →", out)

main(sys.argv[1], sys.argv[2])
