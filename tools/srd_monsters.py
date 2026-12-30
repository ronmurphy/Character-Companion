#!/usr/bin/env python3
"""Builds app/data/srd_monsters.json (the 2014 rules, SRD 5.1) and app/data/srd_monsters_2024.json
(the 2024 rules, SRD 5.2): every SRD creature's stat block, in the app's shape (core/monsters.gd).
Source: 5e-bits/5e-database's 5e-SRD-Monsters.json (the System Reference Document 5.1 and 5.2 by
Wizards of the Coast LLC, CC-BY-4.0; the project MIT). Only the SRD: nothing else.
  curl -sfL -o /tmp/srd/m.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/2014/en/5e-SRD-Monsters.json
  python3 -I app/tools/srd_monsters.py /tmp/srd/m.json app/data/srd_monsters.json
  curl -sfL -o /tmp/srd/m24.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/2024/en/5e-SRD-Monsters.json
  python3 -I app/tools/srd_monsters.py /tmp/srd/m24.json app/data/srd_monsters_2024.json 2024 SRD_CC_v5.2.1.pdf
The PDF (SRD 5.2.1 itself) gives each 2024 creature its own Initiative bonus ("init"), which 5e-bits
doesn't have: a dragon's is +12, not its Dexterity's +0. Into a file already made, that and the FIXES:
  python3 -I app/tools/srd_monsters.py init app/data/srd_monsters_2024.json SRD_CC_v5.2.1.pdf
Only the FIXES, for either year:  python3 -I app/tools/srd_monsters.py fix app/data/srd_monsters.json 2014
Each gets "group": creature (beasts), npc (humanoids) or monster (the rest), for the + Token chips.
2024 adds "bonus" (bonus actions) and "gear"; its spellcasting lists its spells in the text, and
damage that counts only sometimes ("plus 2 (1d4) if the attack roll had Advantage", "or 12 (2d8 + 3)
if the target is Grappled") is left out of what the Roll button rolls (it stays in the text)."""
import json, re, subprocess, sys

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
    # Only Prone (an elephant's and a gorgon's Gore), and an allosaurus's Bite with it: no dice of its own.
    for x in re.finditer(r"If the target is a (\w+) or smaller creature and the [\w ]+? moved (\d+)\+ feet straight toward it immediately before the hit, the target has the Prone condition(?:, and the [\w ]+? can make one (\w+) attack against it)?", desc):
        r = {"do": "extra", "dice": "", "type": "", "if": "charge", "ft": int(x.group(2)), "size": x.group(1).capitalize(),
            "said": "if it moved %s+ feet straight at a %s or smaller target" % (x.group(2), x.group(1).capitalize()), "cond": "Prone"}
        if x.group(3):
            r["then"] = x.group(3)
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
        # None found in the clause (Swallow: it comes later): 5e-bits' own. A first damage with no dice ("1 Piercing
        # damage plus 2 (1d4) Poison damage", a goat's "1 …, or 2 (1d4) … if the goat moved") isn't in theirs.
        if t and (len(t) < len(d) or not d or t[0]["dice"].isdigit()):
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

def _mule(o):  # 5e-bits gives it the Octopus's traits, attack and reaction (and has no Octopus: ADDED)
    o["traits"] = [{"name": "Beast of Burden", "desc": "The mule counts as one size larger for the purpose of determining its carrying capacity."}]
    o["actions"] = [{"name": "Hooves", "desc": "Melee Attack Roll: +4, reach 5 ft. Hit: 4 (1d4 + 2) Bludgeoning damage.", "hit": 4,
        "dmg": [{"dice": "1d4+2", "type": "bludgeoning"}]}]
    o.pop("reactions", None)

# Creatures of SRD 5.2.1 that 5e-bits' 2024 file doesn't have, in the app's shape.
ADDED = {
    "octopus": {"name": "Octopus", "size": "Small", "type": "beast", "alignment": "unaligned", "ac": 12, "hp": 3, "hp_roll": "1d6", "speed": "5 ft., swim 30 ft.",
        "abilities": [4, 15, 11, 3, 10, 4], "cr": 0, "xp": 10, "prof": 2, "senses": "darkvision 30 ft., passive perception 12", "languages": "None", "skills": "Perception +2, Stealth +6",
        "traits": [{"name": "Compression", "desc": "The octopus can move through a space as narrow as 1 inch without expending extra movement to do so."},
            {"name": "Water Breathing", "desc": "The octopus can breathe only underwater."}],
        "actions": [{"name": "Tentacles", "desc": "Melee Attack Roll: +4, reach 5 ft. Hit: 1 Bludgeoning damage.", "hit": 4, "dmg": [{"dice": "1", "type": "bludgeoning"}]}],
        "reactions": [{"name": "Ink Cloud", "desc": "Trigger: A creature ends its turn within 5 feet of the octopus while underwater. Response: The octopus releases ink that fills a 5-foot Cube centered on itself, and the octopus moves up to its Swim Speed. The Cube is Heavily Obscured for 1 minute or until a strong current or similar effect disperses the ink.", "usage": "1/day"}],
        "group": "creature", "ed": "2024"},
}

# 2014's Deck of Many Things names it "the accompanying stat block" (SRD 5.1 p. 218): not among 5e-bits' monsters.
# Its hit points are half its summoner's: 20 here for the DM to change on the token.
ADDED_14 = {
    "avatar-of-death": {"name": "Avatar of Death", "size": "Medium", "type": "undead", "alignment": "neutral evil", "ac": 20, "hp": 20, "hp_roll": "half its summoner's maximum: set it", "speed": "60 ft., fly 60 ft. (hover)",
        "abilities": [16, 16, 16, 16, 16, 16], "cr": 0, "xp": 0, "prof": 2, "senses": "darkvision 60 ft., truesight 60 ft., passive perception 13", "languages": "all languages known to its summoner",
        "immune": "necrotic, poison", "cond_immune": "Charmed, Frightened, Paralyzed, Petrified, Poisoned, Unconscious",
        "traits": [{"name": "Incorporeal Movement", "desc": "The avatar can move through other creatures and objects as if they were difficult terrain. It takes 5 (1d10) force damage if it ends its turn inside an object."},
            {"name": "Turning Immunity", "desc": "The avatar is immune to features that turn undead."}],
        "actions": [{"name": "Reaping Scythe", "desc": "The avatar sweeps its spectral scythe through a creature within 5 feet of it, dealing 7 (1d8 + 3) slashing damage plus 4 (1d8) necrotic damage.",
            "dmg": [{"dice": "1d8+3", "type": "slashing"}, {"dice": "1d8", "type": "necrotic"}]}],
        "group": "monster"},
}


# What SRD 5.2.1 says beside a monster's spell ("Fireball (level 5 version)"), which 5e-bits leaves out
# (read from the PDF, 2026-12-25). Written into the text of its Spellcasting.
SHAPE = "Beast or Humanoid form only, no Temporary Hit Points gained from the spell, and no Concentration or Temporary Hit Points required to maintain the spell"
NOTES24 = {
    "adult-black-dragon": {"Acid Arrow": "level 3 version"},
    "ancient-black-dragon": {"Acid Arrow": "level 4 version", "Vitriolic Sphere": "level 5 version"},
    "ancient-blue-dragon": {"Shatter": "level 3 version"},
    "adult-brass-dragon": {"Shapechange": SHAPE},
    "ancient-brass-dragon": {"Scorching Ray": "level 3 version", "Shapechange": SHAPE},
    "adult-bronze-dragon": {"Guiding Bolt": "level 2 version", "Shapechange": SHAPE},
    "ancient-bronze-dragon": {"Guiding Bolt": "level 2 version", "Shapechange": SHAPE},
    "adult-copper-dragon": {"Mind Spike": "level 4 version", "Shapechange": SHAPE},
    "ancient-copper-dragon": {"Mind Spike": "level 5 version", "Shapechange": SHAPE},
    "couatl": {"Shapechange": SHAPE},
    "deva": {"Shapechange": SHAPE},
    "djinni": {"Create Food and Water": "can create wine instead of water"},
    "dryad": {"Charm Monster": "lasts 24 hours; ends early if the dryad casts the spell again"},
    "efreeti": {"Wall of Fire": "level 7 version"},
    "adult-gold-dragon": {"Guiding Bolt": "level 2 version", "Shapechange": SHAPE},
    "ancient-gold-dragon": {"Guiding Bolt": "level 4 version", "Shapechange": SHAPE, "Flame Strike": "level 6 version"},
    "adult-green-dragon": {"Mind Spike": "level 3 version"},
    "ancient-green-dragon": {"Mind Spike": "level 5 version"},
    "green-hag": {"Disguise Self": "24-hour duration", "Invisibility": "self only, and the hag leaves no tracks while Invisible", "Ray of Sickness": "level 3 version"},
    "guardian-naga": {"Cure Wounds": "level 6 version", "Flame Strike": "level 6 version"},
    "lamia": {"Disguise Self": "can appear as a Large or Medium biped"},
    "lich": {"Fireball": "level 5 version", "Lightning Bolt": "level 5 version"},
    "mage": {"Mage Armor": "included in AC", "Fireball": "level 4 version"},
    "archmage": {"Mage Armor": "included in AC", "Lightning Bolt": "level 7 version", "Cone of Cold": "level 9 version", "Mind Blank": "cast before combat"},
    "mummy-lord": {"Insect Plague": "level 7 version"},
    "night-hag": {"Magic Missile": "level 4 version", "Plane Shift": "self only"},
    "oni": {"Charm Person": "level 2 version"},
    "adult-red-dragon": {"Command": "level 2 version"},
    "ancient-red-dragon": {"Command": "level 2 version", "Scorching Ray": "level 3 version", "Fireball": "level 6 version"},
    "adult-silver-dragon": {"Shapechange": SHAPE, "Ice Storm": "level 5 version"},
    "ancient-silver-dragon": {"Ice Knife": "level 2 version", "Shapechange": SHAPE, "Ice Storm": "level 7 version"},
    "spirit-naga": {"Hold Person": "level 3 version", "Lightning Bolt": "level 4 version"},
}

def _notes(monsters):
    for k, by in NOTES24.items():
        for a in monsters.get(k, {}).get("actions", []):
            if a["name"] == "Spellcasting":
                at = re.search(r"At will:|\d/day", a["desc"], re.I).start()
                for spell, note in by.items():
                    a["desc"] = a["desc"][:at] + re.sub(re.escape(spell) + r"(?=[,.])", lambda m: "%s (%s)" % (m[0], note), a["desc"][at:], count=1)

# A part of one creature's text, and what goes with it: every place in it with this name.
def _entry(name, old="", new="", drop=(), **put):
    def go(o):
        for sec in ("traits", "actions", "bonus", "reactions", "legendary"):
            for a in o.get(sec, []):
                if a["name"] == name:
                    if old:
                        a["desc"] = a["desc"].replace(old, new)
                    a.update(put)
                    for d in drop:
                        a.pop(d, None)
    return go

def _all(*fx):
    def go(o):
        for f in fx:
            f(o) if callable(f) else o.update(f)
    return go

# An "attack" of +0 that is no attack: 5e-bits gives some a bonus of 0 (a Vampire's Move, an Octopus's Ink
# Cloud), and the app would offer to roll it.
def _no_false_hits(monsters):
    for o in monsters.values():
        for sec in ("traits", "actions", "bonus", "reactions", "legendary"):
            for a in o.get(sec, []):
                if a.get("hit") == 0 and "to hit" not in a["desc"] and "Attack Roll" not in a["desc"]:
                    a.pop("hit")

_CHANGE = {"name": "Change Shape", "desc": "The dragon magically polymorphs into a humanoid or beast that has a challenge rating no higher than its own, or back into its true form. It reverts to its true form if it dies. Any equipment it is wearing or carrying is absorbed or borne by the new form (the dragon's choice).\nIn a new form, the dragon retains its alignment, hit points, Hit Dice, ability to speak, proficiencies, Legendary Resistance, lair actions, and Intelligence, Wisdom, and Charisma scores, as well as this action. Its statistics and capabilities are otherwise replaced by those of the new form, except any class features or legendary actions of that form."}

def _change_shape(o):  # SRD 5.1 has it for the adult ones too; 5e-bits only for the ancient
    if not any(a["name"] == "Change Shape" for a in o["actions"]):
        o["actions"].append(dict(_CHANGE))

def _mind_jolt(o):  # 5e-bits broke one legendary action in two ("Spike (level 5 version)")
    o["legendary"] = [a for a in o["legendary"] if not a["name"].startswith("Spike")]
    _entry("Mind Jolt", "level 4 version", "level 5 version")(o)

def _captains_charm(o):
    o["bonus"] = [{"name": "Captain\u2019s Charm", "desc": "Wisdom Saving Throw: DC 14, one creature the pirate can see within 30 feet. Failure: The target has the Charmed condition until the start of the pirate\u2019s next turn.", "dc": {"n": 14, "ab": "WIS"}}]

def _mephit(o):
    _entry("Innate Spellcasting", usage="1/day")(o)

# The PDFs beside the data, every number (~/.config/plasmallm/tools/cc-srd-monsters.py, 2026-12-25).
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
        "adult-brass-dragon": {"speed": "40 ft., burrow 30 ft., fly 80 ft."},
        "adult-bronze-dragon": _change_shape,
        "adult-gold-dragon": _change_shape,
        "adult-silver-dragon": _all(_change_shape, _entry("Wing Attack (Costs 2 Actions)", "DC 22", "DC 21", dc={"n": 21, "ab": "DEX"})),
        # its tentacle's acid is the disease's ("6 (1d12) acid damage every 10 minutes"), not the hit's
        "aboleth": _entry("Tentacle", dmg=[{"dice": "2d6+5", "type": "bludgeoning"}]),
        # the poison has a save of its own (DC 15, half on a success), so it isn't in what a hit sends
        "assassin": _all(_entry("Sneak Attack (1/Turn)", "extra 13 (4d6)", "extra 14 (4d6)"), _entry("Shortsword", dmg=[{"dice": "1d6+3", "type": "piercing"}]),
            _entry("Light Crossbow", dmg=[{"dice": "1d8+3", "type": "piercing"}])),
        "black-bear": {"skills": "Perception +3"},
        "black-pudding": {"cond_immune": "Blinded, Charmed, Deafened, Exhaustion, Frightened, Prone"},
        "blink-dog": {"senses": "passive perception 13"},
        "crocodile": {"speed": "20 ft., swim 30 ft."},
        "doppelganger": {"alignment": "neutral"},
        "dust-mephit": _mephit,
        "efreeti": _entry("Elemental Demise", "djinni", "efreeti"),
        "ettercap": _entry("Web", "is vulnerable to fire damage and immune to bludgeoning damage", "has vulnerability to fire damage and immunity to bludgeoning, poison, and psychic damage"),
        "flying-sword": {"cond_immune": "Blinded, Charmed, Deafened, Frightened, Paralyzed, Petrified, Poisoned"},
        "giant-wasp": {"speed": "10 ft., fly 50 ft."},
        "gynosphinx": _entry("Claw", "+9 to hit", "+8 to hit", hit=8),
        "half-red-dragon-veteran": {"skills": "Athletics +5, Perception +2"},
        "hunter-shark": {"senses": "blindsight 30 ft., passive perception 12"},
        "ice-devil": _all({"immune": "cold, fire, poison"}, _entry("Wall of Ice", usage="Recharge 6", recharge=6)),
        "ice-mephit": _mephit,
        "iron-golem": _entry("Poison Breath", usage="Recharge 6", recharge=6),
        "kraken": _all(_entry("Bite", "Attack: +7", "Attack: +17", hit=17), _entry("Tentacle", "Attack: +7", "Attack: +17", hit=17)),
        "magma-mephit": _mephit,
        "manticore": {"languages": "Common"},
        "ochre-jelly": {"cond_immune": "Blinded, Charmed, Deafened, Exhaustion, Frightened, Prone"},
        "rug-of-smothering": {"cond_immune": "Blinded, Charmed, Deafened, Frightened, Paralyzed, Petrified, Poisoned"},
        "shambling-mound": {"cond_immune": "Blinded, Deafened, Exhaustion"},
        "shrieker": {"cond_immune": "Blinded, Deafened, Frightened"},
        "solar": _entry("Slaying Longbow", "190 hit points", "100 hit points"),
        "spider": {"senses": "darkvision 30 ft., passive perception 10"},
        "spy": {"skills": "Deception +5, Insight +4, Investigation +5, Perception +6, Persuasion +5, Sleight of Hand +4, Stealth +4"},
        "steam-mephit": _mephit,
        "swarm-of-ravens": {"skills": "Perception +5"},
        "violet-fungus": {"cond_immune": "Blinded, Deafened, Frightened"},
        "pit-fiend": _entry("Mace", dmg=[{"dice": "2d6+8", "type": "bludgeoning"}, {"dice": "6d6", "type": "fire"}]),  # "plus 21 (6d6) fire damage"
        # the shapes' own sizes, which 5e-bits has all Medium: "a Large bear", "a Large tiger", "a Tiny bat"; the giant
        # rat's is that stat block's own, Small
        "vampire-bat": {"size": "Tiny"},
        "werebear-bear": {"size": "Large"},
        "werebear-hybrid": {"size": "Large"},
        "wererat-rat": {"size": "Small"},
        "weretiger-tiger": {"size": "Large"},
        "werewolf-human": {"skills": "Perception +4, Stealth +3"},
        "werewolf-hybrid": {"skills": "Perception +4, Stealth +3"},
        "werewolf-wolf": {"skills": "Perception +4, Stealth +3"},
    },
    "2024": {
        "archmage": {"xp": 8400},                          # the XP table's for CR 12 (the PDF's own block says 8,000, a slip)
        "ancient-copper-dragon": _mind_jolt,
        "pirate-captain": _captains_charm,
        "swarm-of-insects": {"speed": "20 ft., climb or fly 20 ft. (GM\u2019s choice)"},
        "cultist": _sickle_necrotic,
        "mule": _mule,
        "young-white-dragon": {"saves": "DEX +3, WIS +3"},  # its INT save is its modifier, \u22122 (5e-bits: +2)
        "half-dragon": _entry("Claw", dmg=[{"dice": "1d4+4", "type": "slashing"}, {"dice": "2d6", "type": ""}]),  # "7 (2d6) damage of the type chosen"
    },
}

# Each stat block's Initiative in SRD 5.2.1 ("AC 19   Initiative +12 (22)"), by name. The PDF has two
# columns: each page's left half is read, then its right. 332 blocks (2026-12-22).
def initiatives(pdf):
    half = [subprocess.run(["pdftotext", "-r", "72", "-x", str(x), "-y", "0", "-W", "306", "-H", "792", "-layout", pdf, "-"],
        capture_output=True, check=True).stdout.decode("utf8").split("\f") for x in (0, 306)]
    text = re.sub(r"\n\s*\n+", "\n", "\n".join(a + "\n" + b for a, b in zip(*half)))
    out = {}
    for b in re.finditer(r"([^\n]+)\n\s*(?:Tiny|Small|Medium|Large|Huge|Gargantuan)\b[^\n]*(?:\n[^\n]+){0,2}?\n\s*AC \d+\s+Initiative\s+([+−-]?)(\d+)\s*\(\d+\)", text):
        out[plain(b[1])] = int(b[3]) * (-1 if b[2] in ("−", "-") else 1)
    return out

def plain(name):
    return re.sub(r"[^a-z]", "", name.lower())

# "init" into every creature; a vampire's or a werewolf's forms ("Werewolf, Wolf Form") share one block.
def put_init(monsters, pdf):
    by = initiatives(pdf)
    for k, o in monsters.items():
        v = by.get(plain(o["name"]), by.get(plain(o["name"].split(",")[0])))
        if v is None:
            print("no Initiative in the SRD:", k)
        else:
            o["init"] = v

def save(d, out):
    with open(out, "w", encoding="utf8") as f:
        json.dump(d, f, indent="\t", ensure_ascii=False)

# 2014's swarms: "or 5 (2d4) piercing damage if the swarm has half of its hit points or fewer", as 2024's
# "if the swarm is Bloodied" has it (riders).
def _half_swarms(monsters):
    for o in monsters.values():
        for a in o.get("actions", []):
            m = re.search(r"or \d+ \((\d+d\d+)\) (\w+) damage (if the swarm has half of its hit points or fewer)", a["desc"])
            if m:
                a["in_app"] = [{"do": "instead", "dice": m[1], "type": m[2], "if": "bloodied", "said": m[3]}]

def fix(monsters, year):
    for k, fx in FIXES[year].items():
        if k in monsters:
            fx(monsters[k]) if callable(fx) else monsters[k].update(fx)
    _no_false_hits(monsters)
    if year == "2014":
        _half_swarms(monsters)
        for k, o in ADDED_14.items():
            monsters.setdefault(k, o)
    if year == "2024":
        for o in monsters.values():  # (a file made before riders knew a charge that only knocks Prone)
            for a in o.get("actions", []):
                r = riders(a["desc"])
                if r and "in_app" not in a:
                    a["in_app"] = r
        _notes(monsters)
        for k, o in ADDED.items():
            monsters.setdefault(k, o)

def main(src, out):
    data = json.load(open(src))
    monsters = {m["index"]: shape(m) for m in data}
    fix(monsters, "2024" if Y2024 else "2014")
    if Y2024 and len(sys.argv) > 4:
        put_init(monsters, sys.argv[4])
    save({"_source": "System Reference Document %s by Wizards of the Coast LLC, CC-BY-4.0 (https://creativecommons.org/licenses/by/4.0/). Data shaped from the 5e-bits/5e-database project (MIT)." % ("5.2" if Y2024 else "5.1"),
        "monsters": monsters}, out)
    print(len(monsters), "creatures →", out)

if sys.argv[1] == "fix":  # fix FILE 2014|2024: the FIXES into a file already made
    made = json.load(open(sys.argv[2], encoding="utf8"))
    fix(made["monsters"], sys.argv[3])
    save(made, sys.argv[2])
elif sys.argv[1] == "init":
    made = json.load(open(sys.argv[2], encoding="utf8"))
    fix(made["monsters"], "2024")
    put_init(made["monsters"], sys.argv[3])
    save(made, sys.argv[2])
else:
    main(sys.argv[1], sys.argv[2])
