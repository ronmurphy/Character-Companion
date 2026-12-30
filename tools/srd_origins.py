#!/usr/bin/env python3
"""Makes data/srd_origins.json: what our own character creator (core/maker.gd) needs beside
srd_classes.json. Both years' species and backgrounds, and each class's start: saves, skills,
training, starting gear, where its ability scores go, and the spells to begin with.

The traits' texts are cut from the SRD's own text, and every number written by hand here is looked up
in it: the tool stops when one isn't there. The one-line descriptions ("line") and 2014's "pasts" are
our own words (2014's free rules have one background, the Acolyte, and "Customizing a Background":
any two skills, and two languages or tools).

  python3 tools/srd_origins.py [SRD FOLDER]           writes the file
  python3 tools/srd_origins.py --check [SRD FOLDER]   says whether the file is what this would write

SRD FOLDER (~/.local/share/dndabove-work/srd): srd-5.1/srd-5.1-flow.txt, srd-5.2.1/srd-5.2.1-flow.txt.
This work includes material from the System Reference Document 5.1 and 5.2.1 by Wizards of the Coast
LLC, licensed under CC-BY-4.0 (CREDITS.md).
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "data", "srd_origins.json")
args = [a for a in sys.argv[1:] if a != "--check"]
SRD = args[0] if args else os.path.expanduser("~/.local/share/dndabove-work/srd")
bad = []


def load(rel):
    """The SRD's text on one line: the 5.1 file has tabs, odd spaces and split hyphens between its words."""
    t = open(os.path.join(SRD, rel), encoding="utf-8", errors="ignore").read()
    t = t.replace("­‐‑", "-").replace("­", "").replace("​", "")
    t = re.sub(r"\s+", " ", t)
    t = re.sub(r"-+(?=\w)", "-", t)
    t = re.sub(r" ?\d* ?System Reference Document 5\.\d(\.\d)?( \d+(?= [A-Z]))? ", " ", t)
    return t


T = {"2014": load("srd-5.1/srd-5.1-flow.txt"), "2024": load("srd-5.2.1/srd-5.2.1-flow.txt")}


def need(year, words, what):
    """These words are in the year's SRD, or the tool stops."""
    if words.replace("'", "’") not in T[year] and words not in T[year]:
        bad.append("%s %s: not in the SRD: %r" % (year, what, words))


def between(year, start, end, frm=0):
    i = T[year].find(start, frm)
    j = T[year].find(end, i + len(start))
    if i < 0 or j < 0:
        bad.append("%s: no text from %r to %r" % (year, start, end))
        return ""
    return T[year][i + len(start):j]


def cut(year, body, names, what):
    """The traits' own texts: each from "Name. " to the next one's name."""
    out, at = {}, []
    for n in names:
        i = body.find(n.replace("'", "’") + ". ")
        if i < 0:
            bad.append("%s %s: no trait %r" % (year, what, n))
            continue
        at.append((i, n))
    at.sort()
    for k, (i, n) in enumerate(at):
        j = at[k + 1][0] if k + 1 < len(at) else len(body)
        out[n] = body[i + len(n) + 2:j].strip()
    return out


def mod(ty, sub, value=None, **kw):
    m = {"type": ty, "subType": sub}
    if value is not None:
        m["value"] = value
    m.update(kw)
    return m


def prof(*subs):
    return [mod("proficiency", s) for s in subs]


# ---------------------------------------------------------------- 2014: the nine races (SRD 5.1)

DARK = [mod("set-base", "darkvision", 60)]
SAVE = "saving-throws"
DRAGONS_14 = {  # kind: (damage, shape, save)
    "Black": ("acid", "5 by 30 ft. line", "dex"), "Blue": ("lightning", "5 by 30 ft. line", "dex"),
    "Brass": ("fire", "5 by 30 ft. line", "dex"), "Bronze": ("lightning", "5 by 30 ft. line", "dex"),
    "Copper": ("acid", "5 by 30 ft. line", "dex"), "Gold": ("fire", "15 ft. cone", "dex"),
    "Green": ("poison", "15 ft. cone", "con"), "Red": ("fire", "15 ft. cone", "dex"),
    "Silver": ("cold", "15 ft. cone", "con"), "White": ("cold", "15 ft. cone", "con")}

S14 = [
    {"name": "Dragonborn", "line": "Breathes fire, cold or lightning. Strong and proud.", "up": {"str": 2, "cha": 1}, "size": "Medium", "speed": 30,
     "languages": ["common", "draconic"], "traits": ["Draconic Ancestry", "Breath Weapon", "Damage Resistance"], "pick": {"dragon": DRAGONS_14},
     "uses": [{"name": "Breath Weapon", "max": 1, "reset": "short", "activation": "1 action"}], "hide": ["Draconic Ancestry"]},
    {"name": "Dwarf", "full": "Hill Dwarf", "sub": "Hill Dwarf", "line": "Tough, hard to poison, sees in the dark. A little slow.", "up": {"con": 2, "wis": 1},
     "size": "Medium", "speed": 25, "languages": ["common", "dwarvish"],
     "traits": ["Darkvision", "Dwarven Resilience", "Dwarven Combat Training", "Tool Proficiency", "Stonecunning"], "sub_traits": ["Dwarven Toughness"],
     "mods": DARK + [mod("resistance", "poison"), mod("advantage", SAVE, restriction="against poison"), mod("bonus", "hit-points-per-level", 1, trait="Dwarven Toughness")]
     + prof("battleaxe", "handaxe", "light-hammer", "warhammer"), "pick": {"tool": ["smiths-tools", "brewers-supplies", "masons-tools"]}, "hide": ["Tool Proficiency"]},
    {"name": "Elf", "full": "High Elf", "sub": "High Elf", "line": "Quick, with sharp eyes and a little magic.", "up": {"dex": 2, "int": 1}, "size": "Medium", "speed": 30,
     "languages": ["common", "elvish"], "traits": ["Darkvision", "Keen Senses", "Fey Ancestry", "Trance"], "sub_traits": ["Elf Weapon Training", "Cantrip"],
     "mods": DARK + prof("perception", "longsword", "shortsword", "shortbow", "longbow") + [mod("advantage", SAVE, restriction="against being charmed")],
     "pick": {"language": 1, "cantrip": "Wizard"}, "spell_ability": "int"},
    {"name": "Gnome", "full": "Rock Gnome", "sub": "Rock Gnome", "line": "Small and clever. Magic has a hard time with them.", "up": {"int": 2, "con": 1}, "size": "Small", "speed": 25,
     "languages": ["common", "gnomish"], "traits": ["Darkvision", "Gnome Cunning"], "sub_traits": ["Artificer's Lore", "Tinker"],
     "mods": DARK + prof("tinkers-tools") + [mod("advantage", "%s-saving-throws" % a, restriction="against magic") for a in ("intelligence", "wisdom", "charisma")]},
    {"name": "Half-Elf", "line": "Charming, and good at a bit of everything.", "up": {"cha": 2}, "size": "Medium", "speed": 30, "languages": ["common", "elvish"],
     "traits": ["Darkvision", "Fey Ancestry", "Skill Versatility"], "mods": DARK + [mod("advantage", SAVE, restriction="against being charmed")],
     "pick": {"up": 2, "skill": 2, "language": 1}},
    {"name": "Half-Orc", "line": "Strong and tough. Gets back up once a day.", "up": {"str": 2, "con": 1}, "size": "Medium", "speed": 30, "languages": ["common", "orc"],
     "traits": ["Darkvision", "Menacing", "Relentless Endurance", "Savage Attacks"], "mods": DARK + prof("intimidation"),
     "uses": [{"name": "Relentless Endurance", "max": 1, "reset": "long", "activation": "special"}]},
    {"name": "Halfling", "full": "Lightfoot Halfling", "sub": "Lightfoot", "line": "Small, brave and lucky. Easily hidden.", "up": {"dex": 2, "cha": 1}, "size": "Small", "speed": 25,
     "languages": ["common", "halfling"], "traits": ["Lucky", "Brave", "Halfling Nimbleness"], "sub_traits": ["Naturally Stealthy"],
     "mods": [mod("advantage", SAVE, restriction="against being frightened")]},
    {"name": "Human", "line": "Good at everything: every score goes up.", "up": {a: 1 for a in ("str", "dex", "con", "int", "wis", "cha")}, "size": "Medium", "speed": 30,
     "languages": ["common"], "traits": [], "pick": {"language": 1}},
    {"name": "Tiefling", "line": "Horns, a tail, and fire doesn't bother them much.", "up": {"cha": 2, "int": 1}, "size": "Medium", "speed": 30, "languages": ["common", "infernal"],
     "traits": ["Darkvision", "Hellish Resistance", "Infernal Legacy"], "mods": DARK + [mod("resistance", "fire")], "spell_ability": "cha",
     "spells": [{"name": "Thaumaturgy", "level": 1}, {"name": "Hellish Rebuke", "level": 3, "once": True, "cast_at": 2}, {"name": "Darkness", "level": 5, "once": True}]},
]
ORDER_14 = ["Dwarf", "Elf", "Halfling", "Human", "Dragonborn", "Gnome", "Half-Elf", "Half-Orc", "Tiefling"]
FULL = {"str": "Strength", "dex": "Dexterity", "con": "Constitution", "int": "Intelligence", "wis": "Wisdom", "cha": "Charisma"}
SKIP_14 = ["Ability Score Increase", "Age", "Alignment", "Size", "Speed", "Languages", "Extra Language"]


def species_2014():
    out = []
    for s in S14:
        n = s["name"]
        k = ORDER_14.index(n)
        end = "%s %s Traits" % (ORDER_14[k + 1], ORDER_14[k + 1]) if k + 1 < len(ORDER_14) else "Barbarian "
        body = between("2014", "%s %s Traits" % (n, n), end)
        main, sub = body, ""
        if s.get("sub"):
            main, sub = body.split(" %s As a " % s["sub"], 1) if " %s As a " % s["sub"] in body else (body, "")
            if sub == "":
                bad.append("2014 %s: no %s" % (n, s["sub"]))
        texts = cut("2014", main, SKIP_14[:6] + s["traits"], n) if s["traits"] else {}
        if sub:
            have = [x for x in ["Ability Score Increase"] + s.get("sub_traits", []) + ["Extra Language"] if x.replace("'", "’") + ". " in sub]
            texts.update(cut("2014", sub, have, n))
        # The numbers.
        ups = main + " " + sub
        for a, v in s["up"].items():
            if n == "Human":
                need("2014", "Your ability scores each increase by 1.", n)
            elif not re.search(r"%s score increases by %d" % (FULL[a], v), ups):
                bad.append("2014 %s: %s +%d isn't in its text" % (n, a, v))
        if "our size is %s." % s["size"] not in main:
            bad.append("2014 %s: size %s" % (n, s["size"]))
        if "walking speed is %d feet" % s["speed"] not in main:
            bad.append("2014 %s: speed %d" % (n, s["speed"]))
        for l in s["languages"]:
            if l.capitalize() not in main[main.find("Languages."):]:
                bad.append("2014 %s: language %s" % (n, l))
        for m in s.get("mods", []):
            if m["subType"] == "darkvision" and "dim light within %d feet" % m["value"] not in main:
                bad.append("2014 %s: darkvision" % n)
        if n == "Dragonborn":  # its table's words come out in columns: each column in the table's order
            need("2014", "Dragon Black Blue Brass Bronze Copper Gold Green Red Silver White Damage Type "
                 + " ".join(d[0].capitalize() for d in DRAGONS_14.values()), "dragons")
            need("2014", "Breath Weapon " + " ".join("%s (%s. save)" % (d[1], d[2].capitalize()) for d in DRAGONS_14.values()), "breath")
            texts["Draconic Ancestry"] = texts["Draconic Ancestry"].strip()
        o = {k2: v for k2, v in s.items() if k2 not in ("traits", "sub_traits", "sub")}
        o["traits"] = [{"name": x, "text": texts.get(x, "")} for x in s["traits"] + s.get("sub_traits", [])]
        out.append(o)
    return sorted(out, key=lambda x: x["name"])


# ---------------------------------------------------------------- 2024: the nine species (SRD 5.2)

D24 = {"Black": "acid", "Blue": "lightning", "Brass": "fire", "Bronze": "lightning", "Copper": "acid", "Gold": "fire", "Green": "poison", "Red": "fire", "Silver": "cold", "White": "cold"}


def dark(ft):
    return [mod("set-base", "darkvision", ft)]


def line_of(name, words, level1, l3, l5, mods=None):
    return {"name": name, "line": words, "spells": [{"name": x, "level": 1} for x in level1] + [{"name": l3, "level": 3, "once": True, "slots": True}, {"name": l5, "level": 5, "once": True, "slots": True}],
            "mods": mods or []}


S24 = [
    {"name": "Dragonborn", "line": "Breathes fire, cold or lightning, and grows wings at level 5.", "size": ["Medium"], "speed": 30,
     "traits": ["Draconic Ancestry", "Breath Weapon", "Damage Resistance", "Darkvision", "Draconic Flight"], "mods": dark(60), "pick": {"dragon": {k: [v, "15-foot Cone or 30-foot Line", "dex"] for k, v in D24.items()}},
     "uses": [{"name": "Breath Weapon", "maxFrom": "prof", "reset": "long", "activation": "special"}, {"name": "Draconic Flight", "max": 1, "reset": "long", "activation": "1 bonus action", "level": 5}],
     "from_level": {"Draconic Flight": 5}, "hide": ["Draconic Ancestry"]},
    {"name": "Dwarf", "line": "Tough, hard to poison, and feels the stone around them.", "size": ["Medium"], "speed": 30, "traits": ["Darkvision", "Dwarven Resilience", "Dwarven Toughness", "Stonecunning"],
     "mods": dark(120) + [mod("resistance", "poison"), mod("advantage", SAVE, restriction="against being poisoned"), mod("bonus", "hit-points-per-level", 1, trait="Dwarven Toughness")],
     "uses": [{"name": "Stonecunning", "maxFrom": "prof", "reset": "long", "activation": "1 bonus action"}]},
    {"name": "Elf", "line": "Quick senses and a gift of magic. Never sleeps.", "size": ["Medium"], "speed": 30, "traits": ["Darkvision", "Elven Lineage", "Fey Ancestry", "Keen Senses", "Trance"],
     "mods": dark(60) + [mod("advantage", SAVE, restriction="against being charmed")],
     "pick": {"skill": 1, "skill_from": ["perception", "insight", "survival"], "lineage": [
         line_of("Wood Elf", "Faster, and at home in the woods.", ["Druidcraft"], "Longstrider", "Pass without Trace", [mod("bonus", "speed", 5)]),
         line_of("High Elf", "A wizard's trick or two.", ["Prestidigitation"], "Detect Magic", "Misty Step"),
         line_of("Drow", "Sees twice as far in the dark.", ["Dancing Lights"], "Faerie Fire", "Darkness", dark(120))]}},
    {"name": "Gnome", "line": "Small and clever. Magic has a hard time with them.", "size": ["Small"], "speed": 30, "traits": ["Darkvision", "Gnomish Cunning", "Gnomish Lineage"],
     "mods": dark(60) + [mod("advantage", "%s-saving-throws" % a, restriction="always (Gnomish Cunning)") for a in ("intelligence", "wisdom", "charisma")],
     "pick": {"lineage": [
         {"name": "Forest Gnome", "line": "Talks with small animals.", "spells": [{"name": "Minor Illusion", "level": 1}, {"name": "Speak with Animals", "level": 1, "prof": True, "slots": True}], "mods": []},
         {"name": "Rock Gnome", "line": "Builds little clockwork things.", "spells": [{"name": "Mending", "level": 1}, {"name": "Prestidigitation", "level": 1}], "mods": []}]}},
    {"name": "Goliath", "line": "Very big and very strong, with a giant's gift.", "size": ["Medium"], "speed": 35, "traits": ["Giant Ancestry", "Large Form", "Powerful Build"], "mods": [],
     "pick": {"lineage": [
         {"name": "Stone's Endurance", "line": "Shrug off part of a hit.", "activation": "1 reaction"}, {"name": "Fire's Burn", "line": "Your hits can burn.", "activation": "special"},
         {"name": "Frost's Chill", "line": "Your hits can chill and slow.", "activation": "special"}, {"name": "Hill's Tumble", "line": "Your hits can knock them down.", "activation": "special"},
         {"name": "Cloud's Jaunt", "line": "Teleport 30 feet.", "activation": "1 bonus action"}, {"name": "Storm's Thunder", "line": "Answer a hit with thunder.", "activation": "1 reaction"}]},
     "uses": [{"name": "Giant Ancestry", "maxFrom": "prof", "reset": "long", "lineage": True}, {"name": "Large Form", "max": 1, "reset": "long", "activation": "1 bonus action", "level": 5}],
     "from_level": {"Large Form": 5}, "hide": ["Giant Ancestry"]},
    {"name": "Halfling", "line": "Small, brave and lucky. Easily hidden.", "size": ["Small"], "speed": 30, "traits": ["Brave", "Halfling Nimbleness", "Luck", "Naturally Stealthy"],
     "mods": [mod("advantage", SAVE, restriction="against being frightened")]},
    {"name": "Human", "line": "Good at anything: an extra skill and an extra feat.", "size": ["Medium", "Small"], "speed": 30, "traits": ["Resourceful", "Skillful", "Versatile"], "mods": [], "pick": {"skill": 1, "feat": 1}},
    {"name": "Orc", "line": "Strong and hard to stop. Gets back up once a day.", "size": ["Medium"], "speed": 30, "traits": ["Adrenaline Rush", "Darkvision", "Relentless Endurance"], "mods": dark(120),
     "uses": [{"name": "Adrenaline Rush", "maxFrom": "prof", "reset": "short", "activation": "1 bonus action"}, {"name": "Relentless Endurance", "max": 1, "reset": "long", "activation": "special"}]},
    {"name": "Tiefling", "line": "Horns, a tail, and a little fiendish magic.", "size": ["Medium", "Small"], "speed": 30, "traits": ["Darkvision", "Fiendish Legacy", "Otherworldly Presence"], "mods": dark(60),
     "spells": [{"name": "Thaumaturgy", "level": 1}], "pick": {"lineage": [
         line_of("Infernal", "Fire doesn't bother you much.", ["Fire Bolt"], "Hellish Rebuke", "Darkness", [mod("resistance", "fire")]),
         line_of("Abyssal", "Poison doesn't bother you much.", ["Poison Spray"], "Ray of Sickness", "Hold Person", [mod("resistance", "poison")]),
         line_of("Chthonic", "Death magic doesn't bother you much.", ["Chill Touch"], "False Life", "Ray of Enfeeblement", [mod("resistance", "necrotic")])]}},
]


def species_2024():
    out = []
    names = [s["name"] for s in S24]
    top = T["2024"].find("Species Descriptions Dragonborn")
    for k, s in enumerate(S24):
        n = s["name"]
        start = "%s Creature Type: Humanoid" % n
        end = "%s Creature Type: Humanoid" % names[k + 1] if k + 1 < len(names) else " Feats "
        body = between("2024", start, end, top)
        texts = cut("2024", body, s["traits"], n)
        if "Speed: %d feet" % s["speed"] not in body:
            bad.append("2024 %s: speed" % n)
        for z in s["size"]:
            if z not in body[:200]:
                bad.append("2024 %s: size %s" % (n, z))
        for m in s["mods"]:
            if m["subType"] == "darkvision" and "Darkvision with a range of %d feet" % m["value"] not in body:
                bad.append("2024 %s: darkvision" % n)
        if n == "Dragonborn":
            for kind, dmg in D24.items():
                if "%s %s" % (kind, dmg.capitalize()) not in body:
                    bad.append("2024 dragon %s %s" % (kind, dmg))
            texts["Draconic Ancestry"] = texts["Draconic Ancestry"].split(" Draconic Ancestors Dragon ")[0]
        if n == "Elf":
            texts["Elven Lineage"] = re.sub(r" Elven Lineages Lineage Level 1.*?(?= Intelligence, Wisdom)", "", texts["Elven Lineage"])
        for l in s.get("pick", {}).get("lineage", []):
            nm = l["name"].replace("'", "’")
            i = body.find(nm + " (") if n == "Goliath" else body.find(nm + ". ") if n == "Gnome" else body.find(nm + " ", body.find("Lineages Lineage" if n == "Elf" else "Legacies"))
            piece = body[i:i + 420]
            if i < 0:
                bad.append("2024 %s: no %s" % (n, l["name"]))
            for sp in l.get("spells", []):
                if sp["name"] not in piece:
                    bad.append("2024 %s %s: no %s in its row" % (n, l["name"], sp["name"]))
            if n == "Goliath":
                l["text"] = re.split(r" (?:[A-Z][a-z]+’s [A-Z][a-z]+ \(|Large Form\. )", piece[len(nm):])[0].split("). ", 1)[1].strip()
            elif n == "Gnome":
                l["text"] = re.split(r" (?:Rock Gnome\. )", body[i + len(nm) + 2:])[0].strip()
            for m in l.get("mods", []):
                if m["type"] == "resistance" and "Resistance to %s damage" % m["subType"].capitalize() not in piece:
                    bad.append("2024 %s %s: resistance" % (n, l["name"]))
        if n == "Goliath":
            texts["Giant Ancestry"] = texts["Giant Ancestry"].split(" Cloud’s Jaunt")[0]
        if n == "Gnome":
            texts["Gnomish Lineage"] = texts["Gnomish Lineage"].split(" Forest Gnome.")[0]
        if n == "Tiefling":  # its legacies' table ends the last trait's text
            texts["Otherworldly Presence"] = re.split(r" Fiendish Legacies", texts["Otherworldly Presence"])[0]
        o = {k2: v for k2, v in s.items() if k2 != "traits"}
        o["traits"] = [{"name": x, "text": texts.get(x, "")} for x in s["traits"]]
        out.append(o)
    return out


# ---------------------------------------------------------------- backgrounds

# 2014: the Acolyte, and our own "pasts" by "Customizing a Background" (names and lines ours).
PASTS_14 = [("Hunter", "You fed your family from the woods.", ["survival", "animal-handling"]), ("Guard", "You stood watch at a gate, in all weather.", ["perception", "intimidation"]),
            ("Bookworm", "You read everything you could find.", ["arcana", "history"]), ("Street kid", "You grew up fast, with quick hands.", ["sleight-of-hand", "stealth"]),
            ("Farmhand", "Early mornings, heavy sacks, stubborn mules.", ["athletics", "animal-handling"]), ("Healer's helper", "You held the lamp and learned.", ["medicine", "insight"]),
            ("Stage player", "You know how to hold a room.", ["performance", "persuasion"]), ("Wanderer", "You never stayed in one place for long.", ["nature", "survival"]),
            ("Trader", "You can sell a rope to a snake.", ["persuasion", "insight"]), ("Trickster", "You talked your way out of most of it.", ["deception", "sleight-of-hand"])]

B24 = [("Acolyte", "You served in a temple.", ["int", "wis", "cha"], "Magic Initiate (Cleric)", ["insight", "religion"], "calligraphers-supplies",
        ["Calligrapher's Supplies", "Book", "Amulet (holy symbol)", ["Parchment (one sheet)", 10], "Robes"], 8, "Skill Proficiencies: Insight and Religion Tool Proficiency: Calligrapher’s Supplies"),
       ("Criminal", "You lived outside the law, and got good at it.", ["dex", "con", "int"], "Alert", ["sleight-of-hand", "stealth"], "thieves-tools",
        [["Dagger", 2], "Thieves' Tools", "Crowbar", ["Pouch", 2], "Clothes, traveler's"], 16, "Skill Proficiencies: Sleight of Hand and Stealth Tool Proficiency: Thieves’ Tools"),
       ("Sage", "You spent years with books, and with people who love them.", ["con", "int", "wis"], "Magic Initiate (Wizard)", ["arcana", "history"], "calligraphers-supplies",
        ["Quarterstaff", "Calligrapher's Supplies", "Book", ["Parchment (one sheet)", 8], "Robes"], 8, "Skill Proficiencies: Arcana and History Tool Proficiency: Calligrapher’s Supplies"),
       ("Soldier", "You trained for war, and saw some.", ["str", "dex", "con"], "Savage Attacker", ["athletics", "intimidation"], "gaming-set",
        ["Spear", "Shortbow", "Arrows (20)", "Dice Set", "Healer's Kit", "Quiver", "Clothes, traveler's"], 14, "Skill Proficiencies: Athletics and Intimidation Tool Proficiency: Choose one kind of Gaming Set")]


def backgrounds():
    b14 = [{"name": "Acolyte", "line": "You served in a temple.", "skills": ["insight", "religion"], "languages": 2,
            "items": ["Amulet (holy symbol)", "Book", ["Incense", 5], "Robes", "Clothes, common", "Pouch"], "gold": 15,
            "feature": {"name": "Shelter of the Faithful", "text": between("2014", "Feature: Shelter of the Faithful ", " 3 4 5 6 7 8 d6")}}]
    need("2014", "Skill Proficiencies: Insight, Religion Languages: Two of your choice Equipment: A holy symbol", "Acolyte")
    need("2014", "5 sticks of incense, vestments, a set of common clothes, and a pouch containing 15 gp", "Acolyte")
    need("2014", "choose any two skills, and choose a total of two tool proficiencies or languages", "Customizing a Background")
    for n, line, sk in PASTS_14:
        b14.append({"name": n, "line": line, "skills": sk, "languages": 2, "items": ["Clothes, traveler's", "Pouch"], "gold": 15, "own": True})
    b24 = []
    for n, line, ab, feat, sk, tool, items, gold, words in B24:
        need("2024", "Ability Scores: %s Feat: %s (see" % (", ".join(FULL[a] for a in ab), feat), n)
        need("2024", words, n)
        i = T["2024"].find("Feat: %s (see" % feat)
        if ", %d GP; or (B) 50 GP" % gold not in T["2024"][i:i + 420]:
            bad.append("2024 %s: %d GP" % (n, gold))
        b24.append({"name": n, "line": line, "abilities": ab, "feat": feat, "skills": sk, "tool": tool, "items": items, "gold": gold})
    return b14, b24


STYLES_14 = {
    "Archery": "You gain a +2 bonus to attack rolls you make with ranged weapons.",
    "Defense": "While you are wearing armor, you gain a +1 bonus to AC.",
    "Dueling": "When you are wielding a melee weapon in one hand and no other weapons, you gain a +2 bonus to damage rolls with that weapon.",
    "Great Weapon Fighting": "When you roll a 1 or 2 on a damage die for an attack you make with a melee weapon that you are wielding with two hands, you can reroll the die and must use the new roll",
    "Protection": "When a creature you can see attacks a target other than you that is within 5 feet of you, you can use your reaction to impose disadvantage on the attack roll. You must be wielding a shield.",
    "Two-Weapon Fighting": "When you engage in two-weapon fighting, you can add your ability modifier to the damage of the second attack.",
}


def styles_2014():
    for n, words in STYLES_14.items():
        need("2014", words, n)
    return {n: w if w.endswith(".") else w + ", even if the new roll is a 1 or a 2." for n, w in STYLES_14.items()}


# ---------------------------------------------------------------- the classes' start

SK = {"Acrobatics": "acrobatics", "Animal Handling": "animal-handling", "Arcana": "arcana", "Athletics": "athletics", "Deception": "deception", "History": "history", "Insight": "insight",
      "Intimidation": "intimidation", "Investigation": "investigation", "Medicine": "medicine", "Nature": "nature", "Perception": "perception", "Performance": "performance", "Persuasion": "persuasion",
      "Religion": "religion", "Sleight of Hand": "sleight-of-hand", "Stealth": "stealth", "Survival": "survival"}
NUM = {"two": 2, "three": 3, "four": 4, "any three": 3}
ALL_ARMOR = ["light-armor", "medium-armor", "heavy-armor", "shields"]
MED = ["light-armor", "medium-armor", "shields"]
MARTIAL = ["simple-weapons", "martial-weapons"]
ROGUE14 = ["simple-weapons", "hand-crossbow", "longsword", "rapier", "shortsword"]
BOLTS = "Crossbow Bolts (20)"
ARROWS = "Arrows (20)"

# In our own words: what you do. best: the skills taken first. species: who goes well with it, by year.
# scores: SRD 5.2's Standard Array by Class (STR DEX CON INT WIS CHA). fun: core/maker.gd HELP's words.
C = {
    "Barbarian": {"line": "Gets angry, hits hard, and takes hits that would drop anyone else.", "scores": [15, 13, 14, 10, 12, 8], "saves": ["str", "con"], "best": ["athletics", "perception"],
                  "species": {"2014": ["Half-Orc", "Dwarf"], "2024": ["Orc", "Goliath"]}, "past": {"2014": "Hunter", "2024": "Soldier"}, "names": ["Brakka", "Torvald", "Yrsa", "Grum"],
                  "2014": {"armor": MED, "weapons": MARTIAL, "kits": [("A greataxe", ["Greataxe", ["Handaxe", 2], ["Javelin", 4], "Explorer's Pack"]), ("A greatsword", ["Greatsword", ["Handaxe", 2], ["Javelin", 4], "Explorer's Pack"])]},
                  "2024": {"armor": MED, "weapons": MARTIAL, "gold": 15, "kits": [("A greataxe", ["Greataxe", ["Handaxe", 4], "Explorer's Pack"])]}},
    "Bard": {"line": "Songs that hurt, heal and charm. The friend everyone wants along.", "scores": [8, 14, 12, 13, 10, 15], "saves": ["dex", "cha"], "best": ["performance", "persuasion", "perception"],
             "species": {"2014": ["Half-Elf", "Tiefling"], "2024": ["Human", "Elf"]}, "past": {"2014": "Stage player", "2024": "Acolyte"}, "names": ["Linnet", "Corin", "Jessamy", "Pip"],
             "2014": {"armor": ["light-armor"], "weapons": ROGUE14, "tools": ["lute", "flute", "drum"], "kits": [("A rapier and a lute", ["Leather Armor", "Rapier", "Dagger", "Lute", "Entertainer's Pack"])]},
             "2024": {"armor": ["light-armor"], "weapons": ["simple-weapons"], "tools": ["lute", "flute", "drum"], "gold": 19, "kits": [("Daggers and a lute", ["Leather Armor", ["Dagger", 2], "Lute", "Entertainer's Pack"])]}},
    "Cleric": {"line": "A god's helper: heals friends, wears armor, and calls down light.", "scores": [14, 8, 13, 10, 15, 12], "saves": ["wis", "cha"], "best": ["medicine", "insight", "persuasion"],
               "species": {"2014": ["Dwarf", "Human"], "2024": ["Dwarf", "Human"]}, "past": {"2014": "Acolyte", "2024": "Acolyte"}, "names": ["Maud", "Osric", "Tamsin", "Bertil"],
               "2014": {"armor": MED, "weapons": ["simple-weapons"], "kits": [("A mace and a shield", ["Scale Mail", "Shield", "Mace", "Light Crossbow", BOLTS, "Amulet (holy symbol)", "Priest's Pack"]),
                        ("Chain mail, a mace and a shield", ["Chain Mail", "Shield", "Mace", "Light Crossbow", BOLTS, "Amulet (holy symbol)", "Priest's Pack"], None, None, "Life"),
                        ("Leather armor, a mace and a shield", ["Leather Armor", "Shield", "Mace", "Light Crossbow", BOLTS, "Amulet (holy symbol)", "Priest's Pack"])]},
               "2024": {"armor": MED, "weapons": ["simple-weapons"], "gold": 7, "kits": [("A mace and a shield", ["Chain Shirt", "Shield", "Mace", "Amulet (holy symbol)", "Priest's Pack"])]}},
    "Druid": {"line": "A friend to the wild: turns into animals and calls on plants and storms.", "scores": [8, 12, 14, 13, 15, 10], "saves": ["int", "wis"], "best": ["animal-handling", "nature", "perception"],
              "species": {"2014": ["Dwarf", "Human"], "2024": ["Elf", "Gnome"]}, "past": {"2014": "Wanderer", "2024": "Sage"}, "names": ["Bracken", "Willa", "Oak", "Sorrel"],
              "2014": {"armor": MED, "weapons": ["club", "dagger", "dart", "javelin", "mace", "quarterstaff", "scimitar", "sickle", "sling", "spear"], "tools": ["herbalism-kit"],
                       "kits": [("A scimitar and a shield", ["Leather Armor", "Shield", "Scimitar", "Sprig of Mistletoe", "Explorer's Pack"])]},
              "2024": {"armor": ["light-armor", "shields"], "weapons": ["simple-weapons"], "tools": ["herbalism-kit"], "gold": 9,
                       "kits": [("A sickle and a shield", ["Leather Armor", "Shield", "Sickle", "Quarterstaff", "Explorer's Pack", "Herbalism Kit"])]}},
    "Fighter": {"line": "Good with any weapon. The easiest class to learn.", "scores": [15, 14, 13, 8, 10, 12], "saves": ["str", "con"], "best": ["perception", "athletics"],
                "species": {"2014": ["Human", "Half-Orc"], "2024": ["Human", "Orc"]}, "past": {"2014": "Guard", "2024": "Soldier"}, "names": ["Hale", "Marta", "Dunstan", "Keira"],
                "2014": {"armor": ALL_ARMOR, "weapons": MARTIAL, "kits": [("A sword and a shield", ["Chain Mail", "Shield", "Longsword", ["Handaxe", 2], "Dungeoneer's Pack"], "Defense"),
                                                                       ("A big sword", ["Chain Mail", "Greatsword", "Longsword", ["Handaxe", 2], "Dungeoneer's Pack"], "Great Weapon Fighting"),
                                                                       ("A bow", ["Leather Armor", "Longbow", ARROWS, "Rapier", "Shield", ["Handaxe", 2], "Dungeoneer's Pack"], "Archery")]},
                "2024": {"armor": ALL_ARMOR, "weapons": MARTIAL, "gold": 4, "kits": [("A big sword", ["Chain Mail", "Greatsword", "Flail", ["Javelin", 8], "Dungeoneer's Pack"], "Defense"),
                                                                                    ("A bow", ["Studded Leather Armor", "Scimitar", "Shortsword", "Longbow", ARROWS, "Quiver", "Dungeoneer's Pack"], "Archery", 11)]}},
    "Monk": {"line": "Fights with fists and feet, fast and calm.", "scores": [12, 15, 13, 10, 14, 8], "saves": ["str", "dex"], "best": ["acrobatics", "stealth"],
             "species": {"2014": ["Halfling", "Elf"], "2024": ["Elf", "Halfling"]}, "past": {"2014": "Wanderer", "2024": "Criminal"}, "names": ["Shen", "Ilse", "Tarn", "Mei"],
             "2014": {"armor": [], "weapons": ["simple-weapons", "shortsword"], "tools": ["flute"], "kits": [("A shortsword and darts", ["Shortsword", ["Dart", 10], "Dungeoneer's Pack"])]},
             "2024": {"armor": [], "weapons": ["simple-weapons", "scimitar", "shortsword", "hand-crossbow"], "tools": ["flute"], "gold": 11, "kits": [("A spear and daggers", ["Spear", ["Dagger", 5], "Flute", "Explorer's Pack"])]}},
    "Paladin": {"line": "Heavy armor, a holy sword, and a promise to keep.", "scores": [15, 10, 13, 8, 12, 14], "saves": ["wis", "cha"], "best": ["persuasion", "athletics", "insight"],
                "species": {"2014": ["Dragonborn", "Human"], "2024": ["Human", "Dragonborn"]}, "past": {"2014": "Guard", "2024": "Soldier"}, "names": ["Aldric", "Rosalind", "Gareth", "Ysolde"],
                "2014": {"armor": ALL_ARMOR, "weapons": MARTIAL, "kits": [("A sword and a shield", ["Chain Mail", "Shield", "Longsword", ["Javelin", 5], "Amulet (holy symbol)", "Priest's Pack"], "Defense"),
                                                                       ("A big sword", ["Chain Mail", "Greatsword", "Longsword", ["Javelin", 5], "Amulet (holy symbol)", "Priest's Pack"], "Great Weapon Fighting")]},
                "2024": {"armor": ALL_ARMOR, "weapons": MARTIAL, "gold": 9, "kits": [("A sword and a shield", ["Chain Mail", "Shield", "Longsword", ["Javelin", 6], "Amulet (holy symbol)", "Priest's Pack"], "Defense")]}},
    "Ranger": {"line": "A hunter with a bow who knows the wild and its animals.", "scores": [12, 15, 13, 8, 14, 10], "saves": ["str", "dex"], "best": ["animal-handling", "perception", "stealth", "survival"],
               "species": {"2014": ["Elf", "Human"], "2024": ["Elf", "Human"]}, "past": {"2014": "Hunter", "2024": "Criminal"}, "names": ["Thorn", "Faye", "Rowan", "Hollis"],
               "2014": {"armor": MED, "weapons": MARTIAL, "kits": [("A bow and two short swords", ["Leather Armor", "Longbow", ARROWS, "Quiver", ["Shortsword", 2], "Explorer's Pack"], "Archery"),
                        ("Scale mail, a bow and two short swords", ["Scale Mail", "Longbow", ARROWS, "Quiver", ["Shortsword", 2], "Explorer's Pack"], "Archery")]},
               "2024": {"armor": MED, "weapons": MARTIAL, "gold": 7, "kits": [("A bow and two blades", ["Studded Leather Armor", "Longbow", ARROWS, "Quiver", "Scimitar", "Shortsword", "Sprig of Mistletoe", "Explorer's Pack"], "Archery")]}},
    "Rogue": {"line": "Sneaks, picks locks, and strikes where it hurts.", "scores": [12, 15, 13, 14, 10, 8], "saves": ["dex", "int"], "best": ["stealth", "perception", "acrobatics", "investigation", "sleight-of-hand"],
              "expertise": ["stealth", "perception"], "species": {"2014": ["Halfling", "Elf"], "2024": ["Halfling", "Elf"]}, "past": {"2014": "Street kid", "2024": "Criminal"}, "names": ["Wren", "Silas", "Nettle", "Fenn"],
              "2014": {"armor": ["light-armor"], "weapons": ROGUE14, "tools": ["thieves-tools"], "kits": [("A rapier and a bow", ["Leather Armor", "Rapier", "Shortbow", ARROWS, "Quiver", ["Dagger", 2], "Thieves' Tools", "Burglar's Pack"])]},
              "2024": {"armor": ["light-armor"], "weapons": ["simple-weapons", "rapier", "scimitar", "shortsword", "whip", "hand-crossbow"], "tools": ["thieves-tools"], "gold": 8,
                       "kits": [("A short sword and a bow", ["Leather Armor", "Shortsword", "Shortbow", ARROWS, "Quiver", ["Dagger", 2], "Thieves' Tools", "Burglar's Pack"])]}},
    "Sorcerer": {"line": "Magic in the blood: big spells, and no books.", "scores": [10, 13, 14, 8, 12, 15], "saves": ["con", "cha"], "best": ["arcana", "persuasion"],
                 "species": {"2014": ["Tiefling", "Half-Elf"], "2024": ["Dragonborn", "Tiefling"]}, "past": {"2014": "Trickster", "2024": "Acolyte"}, "names": ["Ember", "Cassian", "Isolde", "Quill"],
                 "2014": {"armor": [], "weapons": ["dagger", "dart", "sling", "quarterstaff", "light-crossbow"], "kits": [("A crossbow and daggers", ["Light Crossbow", BOLTS, ["Dagger", 2], "Crystal (arcane focus)", "Dungeoneer's Pack"])]},
                 "2024": {"armor": [], "weapons": ["simple-weapons"], "gold": 28, "kits": [("A spear and daggers", ["Spear", ["Dagger", 2], "Crystal (arcane focus)", "Dungeoneer's Pack"])]}},
    "Warlock": {"line": "Made a deal with something strange, and got magic for it.", "scores": [8, 14, 13, 12, 10, 15], "saves": ["wis", "cha"], "best": ["arcana", "deception"],
                "species": {"2014": ["Tiefling", "Half-Elf"], "2024": ["Tiefling", "Human"]}, "past": {"2014": "Bookworm", "2024": "Acolyte"}, "names": ["Vesper", "Morrow", "Lilith", "Ash"],
                "2014": {"armor": ["light-armor"], "weapons": ["simple-weapons"], "kits": [("A crossbow and daggers", ["Leather Armor", "Light Crossbow", BOLTS, "Quarterstaff", ["Dagger", 2], "Orb (arcane focus)", "Scholar's Pack"])]},
                "2024": {"armor": ["light-armor"], "weapons": ["simple-weapons"], "gold": 15, "kits": [("A sickle and daggers", ["Leather Armor", "Sickle", ["Dagger", 2], "Orb (arcane focus)", "Book", "Scholar's Pack"])]}},
    "Wizard": {"line": "Learns spells from books: the most kinds of magic, and the least armor.", "scores": [8, 12, 13, 15, 14, 10], "saves": ["int", "wis"], "best": ["arcana", "investigation"],
               "species": {"2014": ["Gnome", "Elf"], "2024": ["Gnome", "Elf"]}, "past": {"2014": "Bookworm", "2024": "Sage"}, "names": ["Aldous", "Mirren", "Percival", "Odette"],
               "2014": {"armor": [], "weapons": ["dagger", "dart", "sling", "quarterstaff", "light-crossbow"], "kits": [("A staff and a spellbook", ["Quarterstaff", "Component Pouch", "Spellbook", "Scholar's Pack"])]},
               "2024": {"armor": [], "weapons": ["simple-weapons"], "gold": 5, "kits": [("A staff and a spellbook", [["Dagger", 2], "Quarterstaff", "Robes", "Spellbook", "Scholar's Pack"])]}},
}
# SRD 5.2's Class Overview: what each class likes, and how complex it is (1 low, 2 average, 3 high).
LIKES = {"Barbarian": ("Battle", 2), "Bard": ("Performing", 3), "Cleric": ("Gods", 2), "Druid": ("Nature", 3), "Fighter": ("Weapons", 1), "Monk": ("Unarmed combat", 3), "Paladin": ("Defense", 2),
         "Ranger": ("Survival", 2), "Rogue": ("Stealth", 1), "Sorcerer": ("Power", 3), "Warlock": ("Occult lore", 3), "Wizard": ("Spellbooks", 2)}

# The spells the maker picks, best first: the ones SRD 5.2 recommends (both years, where the class has
# them), then our own picks, up to 9th level. It takes as many as the level allows, the highest spell
# levels first; what's still open after these comes from the class's whole list (core/maker.gd).
# Each class: (cantrips, spells of level 1, 2, 3 …).
SPELLS = {
    "Bard": ("Vicious Mockery, Dancing Lights, Minor Illusion, Mage Hand, Light, Prestidigitation",
             "Healing Word, Charm Person, Dissonant Whispers, Faerie Fire, Thunderwave, Color Spray, Hideous Laughter, Heroism, Cure Wounds, Detect Magic",
             "Shatter, Invisibility, Hold Person, Suggestion, Lesser Restoration, Heat Metal, Enhance Ability",
             "Hypnotic Pattern, Dispel Magic, Fear, Mass Healing Word, Major Image, Tiny Hut",
             "Greater Invisibility, Polymorph, Dimension Door, Confusion, Freedom of Movement",
             "Mass Cure Wounds, Hold Monster, Greater Restoration, Animate Objects, Dominate Person",
             "Irresistible Dance, Mass Suggestion, Eyebite, True Seeing",
             "Regenerate, Teleport, Forcecage, Resurrection",
             "Power Word Stun, Dominate Monster, Mind Blank",
             "Foresight, True Polymorph, Power Word Heal, Power Word Kill"),
    "Cleric": ("Sacred Flame, Guidance, Thaumaturgy, Light, Spare the Dying, Resistance, Mending",
               "Cure Wounds, Bless, Guiding Bolt, Shield of Faith, Healing Word, Sanctuary, Inflict Wounds, Command, Protection from Evil and Good, Detect Magic, Bane",
               "Spiritual Weapon, Aid, Lesser Restoration, Hold Person, Prayer of Healing, Silence, Enhance Ability, Warding Bond",
               "Spirit Guardians, Revivify, Mass Healing Word, Dispel Magic, Beacon of Hope, Daylight, Remove Curse, Bestow Curse",
               "Guardian of Faith, Death Ward, Banishment, Freedom of Movement, Aura of Life",
               "Mass Cure Wounds, Flame Strike, Greater Restoration, Raise Dead, Insect Plague",
               "Heal, Heroes' Feast, Blade Barrier, Harm, True Seeing",
               "Fire Storm, Regenerate, Resurrection, Divine Word",
               "Holy Aura, Antimagic Field, Earthquake",
               "Mass Heal, Power Word Heal, True Resurrection, Gate"),
    "Druid": ("Produce Flame, Druidcraft, Shillelagh, Guidance, Resistance, Poison Spray, Mending",
              "Animal Friendship, Cure Wounds, Faerie Fire, Thunderwave, Speak with Animals, Entangle, Goodberry, Healing Word, Longstrider, Detect Magic, Fog Cloud",
              "Moonbeam, Flaming Sphere, Barkskin, Pass without Trace, Lesser Restoration, Spike Growth, Heat Metal, Hold Person, Enhance Ability",
              "Call Lightning, Conjure Animals, Dispel Magic, Plant Growth, Sleet Storm, Protection from Energy, Water Breathing",
              "Polymorph, Ice Storm, Wall of Fire, Freedom of Movement, Giant Insect, Conjure Woodland Beings, Stoneskin",
              "Mass Cure Wounds, Greater Restoration, Conjure Elemental, Insect Plague, Tree Stride, Wall of Stone",
              "Heal, Sunbeam, Heroes' Feast, Wall of Thorns, Transport via Plants",
              "Fire Storm, Regenerate, Reverse Gravity",
              "Sunburst, Animal Shapes, Earthquake",
              "Shapechange, Foresight, Storm of Vengeance"),
    "Paladin": ("",
                "Searing Smite, Heroism, Cure Wounds, Bless, Shield of Faith, Command, Divine Favor, Protection from Evil and Good, Detect Magic",
                "Aid, Lesser Restoration, Find Steed, Magic Weapon, Zone of Truth, Branding Smite, Shining Smite",
                "Revivify, Dispel Magic, Magic Circle, Remove Curse, Daylight, Create Food and Water",
                "Death Ward, Banishment, Aura of Life, Locate Creature",
                "Raise Dead, Greater Restoration, Dispel Evil and Good, Geas"),
    "Ranger": ("",
               "Cure Wounds, Ensnaring Strike, Hunter's Mark, Speak with Animals, Animal Friendship, Longstrider, Goodberry, Detect Magic, Fog Cloud, Alarm",
               "Pass without Trace, Spike Growth, Lesser Restoration, Silence, Barkskin, Darkvision, Enhance Ability, Aid",
               "Conjure Animals, Revivify, Wind Wall, Plant Growth, Dispel Magic, Protection from Energy, Water Breathing",
               "Freedom of Movement, Stoneskin, Conjure Woodland Beings, Dominate Beast, Locate Creature",
               "Tree Stride, Commune with Nature, Greater Restoration"),
    "Sorcerer": ("Fire Bolt, Sorcerous Burst, Prestidigitation, Light, Shocking Grasp, Ray of Frost, Mage Hand, Minor Illusion",
                 "Burning Hands, Magic Missile, Shield, Detect Magic, Mage Armor, Sleep, Thunderwave, Chromatic Orb, Feather Fall",
                 "Scorching Ray, Misty Step, Mirror Image, Invisibility, Hold Person, Web, Shatter, Suggestion",
                 "Fireball, Haste, Fly, Counterspell, Lightning Bolt, Hypnotic Pattern, Dispel Magic, Fear, Slow",
                 "Greater Invisibility, Polymorph, Wall of Fire, Dimension Door, Banishment, Ice Storm",
                 "Cone of Cold, Hold Monster, Telekinesis, Animate Objects, Wall of Stone",
                 "Chain Lightning, Disintegrate, Globe of Invulnerability, Sunbeam",
                 "Fire Storm, Teleport, Delayed Blast Fireball, Plane Shift",
                 "Sunburst, Power Word Stun, Dominate Monster",
                 "Wish, Meteor Swarm, Time Stop, Power Word Kill"),
    "Warlock": ("Eldritch Blast, Prestidigitation, Mage Hand, Chill Touch, Minor Illusion",
                "Hex, Hellish Rebuke, Charm Person, Protection from Evil and Good, Comprehend Languages, Unseen Servant, Expeditious Retreat",
                "Misty Step, Hold Person, Darkness, Invisibility, Mirror Image, Suggestion, Shatter, Spider Climb",
                "Counterspell, Hypnotic Pattern, Fly, Dispel Magic, Fear, Vampiric Touch, Remove Curse",
                "Banishment, Dimension Door, Blight, Charm Monster, Hallucinatory Terrain",
                "Hold Monster, Scrying, Dream, Contact Other Plane, Teleportation Circle",
                "Circle of Death, True Seeing, Eyebite",
                "Finger of Death, Forcecage, Plane Shift",
                "Dominate Monster, Power Word Stun",
                "Foresight, Power Word Kill, True Polymorph"),
    "Wizard": ("Fire Bolt, Mage Hand, Light, Ray of Frost, Prestidigitation, Shocking Grasp, Minor Illusion",
               "Magic Missile, Mage Armor, Shield, Sleep, Detect Magic, Feather Fall, Thunderwave, Burning Hands, Find Familiar, Grease, Fog Cloud, Identify, Comprehend Languages",
               "Misty Step, Scorching Ray, Invisibility, Web, Shatter, Mirror Image, Hold Person, Suggestion, Levitate",
               "Fireball, Counterspell, Fly, Haste, Lightning Bolt, Hypnotic Pattern, Dispel Magic, Slow, Fear",
               "Polymorph, Dimension Door, Greater Invisibility, Banishment, Wall of Fire, Ice Storm, Arcane Eye, Stoneskin",
               "Cone of Cold, Wall of Force, Telekinesis, Hold Monster, Animate Objects, Scrying, Teleportation Circle",
               "Chain Lightning, Disintegrate, Globe of Invulnerability, True Seeing, Contingency, Sunbeam",
               "Teleport, Forcecage, Delayed Blast Fireball, Prismatic Spray, Finger of Death, Plane Shift",
               "Maze, Power Word Stun, Mind Blank, Sunburst, Dominate Monster",
               "Wish, Meteor Swarm, Time Stop, Foresight, Prismatic Wall, Power Word Kill"),
}


def picks(name, year):
    """A class's picks that are on its list this year, each at the level it's written under here."""
    out = {"cantrips": [], "spells": []}
    for lv, words in enumerate(SPELLS[name]):
        for x in [w.strip() for w in words.split(",") if w.strip()]:
            rows = [BOOK[y][x.lower()] for y in BOOK if name in BOOK[y].get(x.lower(), {}).get("classes", [])]
            if not rows:
                bad.append("%s: %s is on neither year's list" % (name, x))
            if any(int(r["level"]) != lv for r in rows):
                bad.append("%s: %s isn't a level %d spell" % (name, x, lv))
            if name in BOOK[year].get(x.lower(), {}).get("classes", []):
                out["cantrips" if lv == 0 else "spells"].append(x)
    return out


# The spells a class gives by itself, always prepared (2024 only): (class level, spell, castings without
# a slot a long rest), and the SRD's words for it. A ranger's free ones are the Favored Enemy counter's
# (core/play.gd), so 0 here.
CLASS_SPELLS = {
    "2014": {},
    "2024": {"Paladin": [(2, "Divine Smite", 1, "You always have the Divine Smite spell prepared. In addition, you can cast it without expending a spell slot"),
                         (5, "Find Steed", 1, "You always have the Find Steed spell prepared. You can also cast the spell once without expending a spell slot")],
             "Ranger": [(1, "Hunter's Mark", 0, "You always have the Hunter’s Mark spell prepared. You can cast it twice without expending a spell slot")],
             "Druid": [(1, "Speak with Animals", 0, "you always have the Speak with Animals spell prepared")],
             "Warlock": [(9, "Contact Other Plane", 1, "you always have the Contact Other Plane spell prepared. With this feature, you can cast the spell without expending a spell slot")],
             "Bard": [(20, "Power Word Heal", 0, "always have the Power Word Heal and Power Word Kill spells prepared"), (20, "Power Word Kill", 0, "always have the Power Word Heal and Power Word Kill spells prepared")]},
}


def class_spells(year):
    out = {}
    for cls, rows in CLASS_SPELLS[year].items():
        out[cls] = []
        for lv, n, free, words in rows:
            need(year, words, "%s: %s" % (cls, n))
            if n.lower() not in BOOK[year]:
                bad.append("%s %s: the data hasn't got %s" % (year, cls, n))
            out[cls].append({"level": lv, "name": n, "free": free})
    return out


# A subclass's always-prepared spells: {year: {subclass: {class level: [spells]}}}. A land druid's are
# one land's (2014 forest, 2024 temperate). 2014's Fiend only adds spells to choose from, so it has none.
SUB_SPELLS = {
    "2014": {"Life": ("Cleric", {1: "bless, cure wounds", 3: "lesser restoration, spiritual weapon", 5: "beacon of hope, revivify", 7: "death ward, guardian of faith", 9: "mass cure wounds, raise dead"}),
             "Devotion": ("Paladin", {3: "protection from evil and good, sanctuary", 5: "lesser restoration, zone of truth", 9: "beacon of hope, dispel magic", 13: "freedom of movement, guardian of faith", 17: "commune, flame strike"}),
             "Land": ("Druid", {3: "barkskin, spider climb", 5: "call lightning, plant growth", 7: "divination, freedom of movement", 9: "commune with nature, tree stride"})},
    "2024": {"Life Domain": ("Cleric", {3: "Aid, Bless, Cure Wounds, Lesser Restoration", 5: "Mass Healing Word, Revivify", 7: "Aura of Life, Death Ward", 9: "Greater Restoration, Mass Cure Wounds"}),
             "Oath of Devotion": ("Paladin", {3: "Protection from Evil and Good, Shield of Faith", 5: "Aid, Zone of Truth", 9: "Beacon of Hope, Dispel Magic", 13: "Freedom of Movement, Guardian of Faith", 17: "Commune, Flame Strike"}),
             "Fiend Patron": ("Warlock", {3: "Burning Hands, Command, Scorching Ray, Suggestion", 5: "Fireball, Stinking Cloud", 7: "Fire Shield, Wall of Fire", 9: "Geas, Insect Plague"}),
             "Draconic Sorcery": ("Sorcerer", {3: "Alter Self, Chromatic Orb, Command, Dragon's Breath", 5: "Fear, Fly", 7: "Arcane Eye, Charm Monster", 9: "Legend Lore, Summon Dragon"}),
             "Circle of the Land": ("Druid", {3: "Misty Step, Shocking Grasp, Sleep", 5: "Lightning Bolt", 7: "Freedom of Movement", 9: "Tree Stride"})},
}


def sub_spells(year):
    out = {}
    for sub, (cls, rows) in SUB_SPELLS[year].items():
        out[sub] = {"class": cls, "at": {}}
        for lv, words in rows.items():
            need(year, words, "%s's spells at %d" % (sub, lv))
            names = [BOOK[year].get(x.strip().lower(), {}).get("name") for x in words.split(",")]
            if None in names:
                bad.append("%s %s: a spell the data hasn't got in %r" % (year, sub, words))
            out[sub]["at"][str(lv)] = names
    return out


# The choices inside a class feature that the maker picks from (core/maker.gd): every one the SRD has, in
# the order the app takes them when the player doesn't pick (the ones it wouldn't take come last, by name).
INVOCATIONS = {"2014": ["Agonizing Blast", "Devil's Sight", "Beast Speech", "Armor of Shadows", "Repelling Blast", "Mask of Many Faces", "Eldritch Sight", "Misty Visions",
                        "Ascendant Step", "Beguiling Influence", "Bewitching Whispers", "Book of Ancient Secrets", "Chains of Carceri", "Dreadful Word", "Eldritch Spear", "Eyes of the Rune Keeper",
                        "Fiendish Vigor", "Gaze of Two Minds", "Lifedrinker", "Master of Myriad Forms", "Minions of Chaos", "Mire the Mind", "One with Shadows", "Otherworldly Leap", "Sculptor of Flesh",
                        "Sign of Ill Omen", "Thief of Five Fates", "Thirsting Blade", "Visions of Distant Realms", "Voice of the Chain Master", "Whispers of the Grave", "Witch Sight"],
               "2024": ["Pact of the Tome", "Agonizing Blast", "Eldritch Mind", "Devil's Sight", "Repelling Blast", "Armor of Shadows", "One with Shadows", "Mask of Many Faces", "Fiendish Vigor", "Misty Visions",
                        "Ascendant Step", "Devouring Blade", "Eldritch Smite", "Eldritch Spear", "Gaze of Two Minds", "Gift of the Depths", "Gift of the Protectors", "Investment of the Chain Master",
                        "Lessons of the First Ones", "Lifedrinker", "Master of Myriad Forms", "Otherworldly Leap", "Pact of the Blade", "Pact of the Chain", "Thirsting Blade", "Visions of Distant Realms",
                        "Whispers of the Grave", "Witch Sight"]}
# The page of SRD 5.1 with these has two columns whose lines come mixed: (what it asks for, its words).
MIXED_14 = {"Devil's Sight": ("", "You can see normally in darkness, both magical and nonmagical, to a distance of 120 feet."),
            "Master of Myriad Forms": ("15th level", "You can cast alter self at will, without expending a spell slot."),
            "Dreadful Word": ("7th level", "You can cast confusion once using a warlock spell slot. You can’t do so again until you finish a long rest."),
            "Minions of Chaos": ("9th level", "You can cast conjure elemental once using a warlock spell slot. You can’t do so again until you finish a long rest."),
            "One with Shadows": ("5th level", "When you are in an area of dim light or darkness, you can use your action to become invisible until you move or take an action or a reaction."),
            "Fiendish Vigor": ("", "You can cast false life on yourself at will as a 1st-level spell, without expending a spell slot or material components."),
            "Gaze of Two Minds": ("", "You can use your action to touch a willing humanoid and perceive through its senses until the end of your next turn. As long as the creature is on the same plane of existence as you, "
                                  "you can use your action on subsequent turns to maintain this connection, extending the duration until the end of your next turn. While perceiving through the other creature’s senses, "
                                  "you benefit from any special senses possessed by that creature, and you are blinded and deafened to your own surroundings."),
            "Otherworldly Leap": ("9th level", "You can cast jump on yourself at will, without expending a spell slot or material components.")}
PACTS_14 = ["Pact of the Tome", "Pact of the Chain", "Pact of the Blade"]
METAMAGIC = {"2014": ["Quickened Spell", "Empowered Spell", "Twinned Spell", "Heightened Spell", "Careful Spell", "Distant Spell", "Extended Spell", "Subtle Spell"],
             "2024": ["Quickened Spell", "Empowered Spell", "Heightened Spell", "Twinned Spell", "Extended Spell", "Careful Spell", "Distant Spell", "Seeking Spell", "Subtle Spell", "Transmuted Spell"]}
# 2024's page with these has two columns whose lines come mixed.
MIXED_24 = {"Quickened Spell": ("2 Sorcery Points", "When you cast a spell that has a casting time of an action, you can spend 2 Sorcery Points to change the casting time to a Bonus Action for this casting. "
                                "You can’t modify a spell in this way if you’ve already cast a level 1+ spell on the current turn, nor can you cast a level 1+ spell on this turn after modifying a spell in this way."),
            "Subtle Spell": ("1 Sorcery Point", "When you cast a spell, you can spend 1 Sorcery Point to cast it without any Verbal, Somatic, or Material components, except Material components that are consumed by the "
                             "spell or that have a cost specified in the spell."),
            "Seeking Spell": ("1 Sorcery Point", "If you make an attack roll for a spell and miss, you can spend 1 Sorcery Point to reroll the d20, and you must use the new roll. "
                              "You can use Seeking Spell even if you’ve already used a different Metamagic option during the casting of the spell.")}
# 2024's paladin and ranger may take this in place of a Fighting Style feat.
WARRIORS = {"Paladin": ("Blessed Warrior", " Level 2: Paladin’s Smite "), "Ranger": ("Druidic Warrior", " Level 3: Ranger Subclass ")}
# What an option asks for or costs, on a line of its own: core/invocations.gd reads it.
FIRST = re.compile(r"^((?:Prerequisite: (?:Level \d+\+ Warlock(?:, (?:a Warlock Cantrip That Deals Damage(?: via an Attack Roll)?|[A-Z][A-Za-z ]+? Invocation))?"
                   r"|eldritch blast cantrip|\d+th level(?:, Pact of the \w+ feature)?|Pact of the \w+ feature))|(?:Cost: \d Sorcery Points?)) ")


_B = json.load(open(os.path.join(HERE, "..", "data", "srd_spells.json"), encoding="utf-8"))
BOOK = {"2014": _B["2014"], "2024": _B["2024"]}

def item_words(n, year):
    """How the SRD's lists of starting gear call an item of core/srd_items.gd."""
    q = 1
    if isinstance(n, list):
        n, q = n
    special = {"Crossbow Bolts (20)": ["20 bolts"], "Arrows (20)": ["20 arrows", "20 Arrows"], "Amulet (holy symbol)": ["holy symbol", "Holy Symbol"], "Crystal (arcane focus)": ["arcane focus", "Arcane Focus (crystal)"],
               "Orb (arcane focus)": ["arcane focus", "Arcane Focus (orb)"], "Sprig of Mistletoe": ["druidic focus", "sprig of mistletoe"], "Robes": ["Robe"], "Lute": ["lute", "Musical Instrument"], "Flute": ["Musical Instrument"],
               "Light Crossbow": ["light crossbow"], "Shield": ["shield"], "Quiver": ["quiver"]}
    if n in special:
        return special[n]
    w = n.replace("'", "’")
    num = {2: "two ", 4: "four ", 5: "five ", 10: "10 "}
    if q > 1:
        return ["%d %ss" % (q, w), num.get(q, "%d " % q) + w.lower() + "s"]
    return [w, w.lower()]


# Weapons 2014 lets you choose freely ("any simple weapon", "a martial weapon"): not named in the text.
FREE_14 = {"Greatsword", "Longsword", "Rapier", "Quarterstaff"}


def classes(year):
    out = {}
    for name, c in C.items():
        y = c[year]
        likes, hard = LIKES[name]
        word = {1: "Low", 2: "Average", 3: "High"}[hard]
        over = T["2024"][T["2024"].find("Class Overview Class"):][:900] + " Rogue Sorcerer Stealth Power Dexterity Charisma Low High Warlock Occult lore Charisma High Wizard Spellbooks Intelligence Average"
        if likes not in over or word not in over:
            bad.append("%s: likes %s" % (name, likes))
        need("2024", "%s %s" % (name, " ".join(str(x) for x in c["scores"])), "Standard Array by Class")
        if year == "2024":
            i = T[year].find("Core %s Traits Primary" % name)
            if i < 0:
                i = [m.start() for m in re.finditer("Core %s Traits" % name, T[year]) if "Primary Ability" in T[year][m.start():m.start() + 260]][-1]
            body = T[year][i:i + 1500]
            m = re.search(r"Skill Proficiencies Choose (\d): (.*?)(?= (?:Weapon Proficiencies|%s Class Features|As a Multiclass))" % name, body)
            any3 = "Choose any 3 skills" in body
            n = 3 if any3 else int(m.group(1)) if m else 0
            frm = list(SK.values()) if any3 else [SK[x.strip()] for x in re.split(r",(?: or)? | or ", m.group(2))] if m else []
            sv = re.search(r"Saving Throw Proficiencies (\w+) and (\w+)", body)
        else:
            t = T[year]
            hits = [m for m in re.finditer(r"Saving Throws: (\w+), (\w+) Skills: Choose (?:(any three)|(two|three|four)(?: skills)? from (.*?)) (?=Equipment|%s Class Features|As a|Improvement|Hit|Bard)" % name, t)]
            order = ["Barbarian", "Bard", "Cleric", "Druid", "Fighter", "Monk", "Paladin", "Ranger", "Rogue", "Sorcerer", "Warlock", "Wizard"]
            m = hits[order.index(name)] if len(hits) == 12 else None
            if m is None:
                bad.append("2014: %d classes' saves and skills found, not 12" % len(hits))
                continue
            n = NUM[m.group(3) or m.group(4)]
            frm = list(SK.values()) if m.group(3) else [SK[x.strip().replace("and ", "")] for x in m.group(5).split(",")]
            sv = m
            body = t[max(0, m.start() - 1500):m.start() + 2200]
        if sv is None or [sv.group(1), sv.group(2)] != [FULL[a] for a in c["saves"]]:
            bad.append("%s %s: saves" % (year, name))
        kits = []
        for k in y["kits"]:
            for it in k[1]:
                nm = it[0] if isinstance(it, list) else it
                if not any(w.lower() in body.lower() for w in item_words(it, year)) and not (year == "2014" and nm in FREE_14):
                    bad.append("%s %s: %s isn't in its starting gear" % (year, name, it))
            kit = {"name": k[0], "items": k[1]}
            if len(k) > 2 and k[2]:
                kit["style"] = k[2]
            if len(k) > 4:  # "(if proficient)": the subclass that trains them in it
                kit["sub"] = k[4]
            if year == "2024":
                kit["gold"] = k[3] if len(k) > 3 else y["gold"]
                if not re.search(r"\b%d GP" % kit["gold"], body):
                    bad.append("2024 %s: %d GP" % (name, kit["gold"]))
            kits.append(kit)
        for s in c["best"]:
            if s not in frm:
                bad.append("%s %s: %s isn't one of its skills" % (year, name, s))
        o = {"likes": likes, "hard": hard, "line": c["line"], "scores": dict(zip(FULL, c["scores"])), "saves": c["saves"], "armor": y["armor"], "weapons": y["weapons"], "tools": y.get("tools", []),
             "skills": {"n": n, "from": frm, "best": c["best"]}, "kits": kits, "species": c["species"][year], "past": c["past"][year], "names": c["names"]}
        if "expertise" in c:
            o["expertise"] = c["expertise"]
        if name in SPELLS:  # only what this year's class has on its list
            o.update(picks(name, year))
        out[name] = o
    return out


def own_lines(year, n, w):
    """An option's words: a dash as the SRD prints it, and what it asks for on a line of its own."""
    w = re.sub(r" \d\d (?=transcribe the spell|pact weapon if you die)", " ", w.replace("— ", "—").strip())  # a page's number in the middle
    m = FIRST.match(w)
    if (w.startswith("Prerequisite") or w.startswith("Cost")) and not m:
        bad.append("%s %s: how does it start? %r" % (year, n, w[:90]))
    if not w.endswith("."):
        bad.append("%s %s: it doesn't end: %r" % (year, n, w[-60:]))
    return m.group(1) + "\n" + w[m.end():] if m else w


def listed(year, names, start, end, mixed):
    """{name: words} for a list of options under their own headings, from `start` to `end` in the SRD."""
    body = " " + between(year, start, end) + " "
    out, at = {}, []
    for n in names:
        w = n.replace("'", "’")
        if n in mixed:
            asks, words = mixed[n]
            need(year, words, n)
            need(year, w, n)
            if asks:
                need(year, asks, n)
                words = ("Cost: " if "Sorcery" in asks else "Prerequisite: ") + asks + " " + words
            out[n] = own_lines(year, n, words)
            at.append((body.find(" " + w + " "), None))
            continue
        m = re.search(" " + re.escape(w) + r" (?=Prerequisite: |Cost: |You |Your |When |As a |Stitching )", body)
        if not m:
            bad.append("%s: no option %r" % (year, n))
            continue
        at.append((m.start(), n))
    at = sorted(x for x in at if x[0] >= 0)
    for k, (i, n) in enumerate(at):
        if n:
            j = at[k + 1][0] if k + 1 < len(at) else len(body)
            out[n] = own_lines(year, n, body[i + len(n) + 2:j])
    return {n: out[n] for n in names if n in out}


def options():
    o = {"2014": {"invocations": listed("2014", INVOCATIONS["2014"], " A level prerequisite refers to your level in this class.", " Otherworldly Patrons ", MIXED_14),
                  "metamagic": listed("2014", METAMAGIC["2014"], " Metamagic option on a spell when you cast it, unless otherwise noted.", " Ability Score Improvement ", {}),
                  "pacts": listed("2014", PACTS_14, " You gain one of the following features of your choice.", " Ability Score Improvement ", {})},
         "2024": {"invocations": listed("2024", INVOCATIONS["2024"], " Eldritch Invocation options appear in alphabetical order.", " Warlock Spell List ", {}),
                  "metamagic": listed("2024", METAMAGIC["2024"], " The options are presented in alphabetical order.", " Sorcerer Spell List ", MIXED_24)}}
    o["2024"]["warriors"] = {cn: {n: between("2024", n + ". ", end).strip()} for cn, (n, end) in WARRIORS.items()}
    return o


def main():
    b14, b24 = backgrounds()
    need("2024", "standard", "ability scores")
    data = {"_source": "SRD 5.1 and SRD 5.2.1 (CC-BY-4.0); made by tools/srd_origins.py. \"line\", \"names\" and backgrounds marked \"own\" are ours.",
            "2014": {"species": species_2014(), "backgrounds": b14, "classes": classes("2014"), "styles": styles_2014()},
            "2024": {"species": species_2024(), "backgrounds": b24, "classes": classes("2024")}}
    for y, o in options().items():
        data[y].update(o)
        data[y]["sub_spells"] = sub_spells(y)
        data[y]["class_spells"] = class_spells(y)
    if bad:
        print("%d things don't match the SRD:" % len(bad))
        for x in bad:
            print(" -", x)
        return 1
    text = json.dumps(data, ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        same = os.path.exists(OUT) and open(OUT, encoding="utf-8").read() == text
        print("srd_origins.json matches the SRD" if same else "srd_origins.json isn't what tools/srd_origins.py writes")
        return 0 if same else 1
    open(OUT, "w", encoding="utf-8").write(text)
    print("wrote data/srd_origins.json, %d KB" % (len(text) // 1024))
    return 0


sys.exit(main())
