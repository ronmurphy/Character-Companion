#!/usr/bin/env python3
"""Builds app/data/srd_spells.json: every spell of the free rules, in the app's spell shape
(core/srd_spells.gd fills a character's spells that came without their text, as a PDF import's do).
Source: Open5e's API (https://api.open5e.com), documents srd-2014 (System Reference Document 5.1)
and srd-2024 (System Reference Document 5.2), by Wizards of the Coast LLC, CC-BY-4.0. Only the SRD.
  python3 -I app/tools/srd_spells.py fetch /tmp/srd          # raw-srd-2014.json, raw-srd-2024.json
  python3 -I app/tools/srd_spells.py build /tmp/srd app/data/srd_spells.json
  python3 -I app/tools/srd_spells.py classes app/data/srd_spells.json   # only the class lists, in place
  python3 -I app/tools/srd_spells.py fix app/data/srd_spells.json       # only FIXES, HEADS and DAMAGE_WHEN again, in place
  python3 -I app/tools/srd_spells.py heads app/data/srd_spells.json SRD_CC_v5.1.pdf SRD_CC_v5.2.1.pdf   # each spell's level, casting time, range, components and duration beside the books' (needs pdftotext): prints what differs
Each spell: name, level, school, castingTime, range {origin, feet, aoeType, aoeValue}, components,
duration, concentration, ritual, attack ("ranged"/"melee"/null), save ("dex"…/null), damage
{dice, type, scaling ("slot-level"/"character-level"/null), steps [{level, dice}], slots {"5": dice}
when a higher slot doesn't add the same dice each level, choose [types] when you pick it, plus {dice, type,
scaling, steps} when a second part of another type comes with it (Ice Storm's cold)}, healing (dice or
"all" or null), description (HTML: the text, then At Higher Levels), rider {dice, type} (damage it adds to
your weapon hits while it lasts, or null), inApp [tags] (in_app: what the app does with it), and optional
damageWhen ("later" when damage is dealt on a later turn or trigger rather than at the cast, "again" when
it's dealt at the cast and again on later turns while the spell lasts, "special" when damage only happens
in a rare/conditional case or represents a non-cast roll; omitted for normal spells), and classes [names]: the classes whose spell list has it (the class lists only, not a subclass's
extra spells: 2014 from the SRD 5.1 lists as the 5e SRD API gives them, https://www.dnd5eapi.co, since
Open5e's 2014 data mixes in the Circle of the Land's; 2024 from each spell's own line in SRD 5.2, as
Open5e gives it). Keyed by the name in lower case."""
import html, json, re, sys, urllib.request

DOCS = {"srd-2014": "2014", "srd-2024": "2024"}
ABIL = {"strength": "str", "dexterity": "dex", "constitution": "con", "intelligence": "int", "wisdom": "wis", "charisma": "cha"}
TIME = {"action": "1 action", "bonus-action": "1 bonus action", "reaction": "1 reaction"}


def fetch(folder):
    for doc in DOCS:
        url = "https://api.open5e.com/v2/spells/?document__key=%s&limit=100" % doc
        out = []
        while url:
            req = urllib.request.Request(url, headers={"User-Agent": "CharacterCompanion-tools/1 (SRD spell list)", "Accept": "application/json"})
            with urllib.request.urlopen(req, timeout=60) as r:
                d = json.load(r)
            out += d["results"]
            url = d.get("next")
        json.dump(out, open("%s/raw-%s.json" % (folder, doc), "w"))
        print(doc, len(out))


def casting_time(v):
    if v in TIME:
        return TIME[v]
    m = re.match(r"(\d+)([a-z]+)$", v)
    return "%s %s" % (m.group(1), m.group(2)) if m else v


def rng(s):
    out = {"origin": None, "feet": 0, "aoeType": None, "aoeValue": None}
    t = (s.get("range_text") or "").strip()
    m = re.match(r"(\d+) (feet|foot|miles?)$", t)
    if m:
        out["origin"] = "Ranged"
        out["feet"] = int(m.group(1)) * (5280 if m.group(2).startswith("mile") else 1)
    elif t:
        out["origin"] = t[:1].upper() + t[1:]
    if s.get("shape_type"):
        out["aoeType"] = s["shape_type"].capitalize()
        out["aoeValue"] = s.get("shape_size")
    return out


def components(s):
    c = [k for k, on in (("V", s.get("verbal")), ("S", s.get("somatic")), ("M", s.get("material"))) if on]
    txt = ", ".join(c)
    mat = (s.get("material_specified") or "").strip().rstrip(".")
    if s.get("material") and mat:
        txt += " (%s)" % (mat[:1].lower() + mat[1:])
    return txt


def duration(s):
    d = (s.get("duration") or "").strip()
    d = d[:1].upper() + d[1:]
    return "Concentration, up to " + d[:1].lower() + d[1:] if s.get("concentration") else d


def attack(s):
    # Only mark melee/ranged when the SRD text explicitly calls for a spell attack roll.
    # Open5e sets attack_roll=True for 2024 spells that merely mention "attack roll" (Bless, Bane, Blur...).
    low = s.get("desc", "").lower()
    if "melee spell attack" in low:
        return "melee"
    if "ranged spell attack" in low:
        return "ranged"
    return None


def save(s):
    a = ABIL.get((s.get("saving_throw_ability") or "").lower())
    if a:
        return a
    m = re.search(r"\b(strength|dexterity|constitution|intelligence|wisdom|charisma) saving throw", s.get("desc", ""), re.I)
    return ABIL[m.group(1).lower()] if m else None


def count(d):
    m = re.match(r"(\d+)d(\d+)", d or "")
    return (int(m.group(1)), m.group(2)) if m else None


def damage(s):
    dice = (s.get("damage_roll") or "").strip()
    typ = (s.get("damage_types") or [None])[0]
    types = "acid|bludgeoning|cold|fire|force|lightning|necrotic|piercing|poison|psychic|radiant|slashing|thunder"
    if not dice:
        # In the text only: "1d4 + 1 force damage" (Magic Missile), "force damage equal to 1d8"
        # (Spiritual Weapon, 2014).
        m = re.search(r"(\d+d\d+(?: ?\+ ?\d+)?) (%s) damage" % types, s.get("desc", ""), re.I)
        m2 = re.search(r"\b(%s) damage equal to (\d+d\d+)" % types, s.get("desc", ""), re.I)
        if m:
            dice, typ = m.group(1), m.group(2).lower()
        elif m2:
            dice, typ = m2.group(2), m2.group(1).lower()
        else:
            return None
    picks = []
    if not typ:
        if healing(s):
            return None  # a roll with no damage type that heals: healing (Cure Wounds in 5.2)
        picks = choose(s)  # a type you choose when you cast it (Chromatic Orb, Sorcerous Burst in 5.2)
        if not picks:
            return None  # dice that aren't damage (Resistance in 5.2 takes 1d4 off)
    dice = dice.replace(" ", "")
    out = {"dice": dice, "type": typ.lower() if typ else None, "scaling": None, "steps": []}
    if picks:
        out["choose"] = picks
    opts = [o for o in s.get("casting_options", []) if o.get("damage_roll")]
    base = count(dice)
    slots = sorted((int(o["type"].rsplit("_", 1)[1]), o["damage_roll"]) for o in opts if o["type"].startswith("slot_level_"))
    lvls = sorted((int(o["type"].rsplit("_", 1)[1]), o["damage_roll"]) for o in opts if o["type"].startswith("player_level_"))
    if slots and base:
        # Dice per slot level above the spell's: the first step up, if every level adds the same.
        lv0 = int(s.get("level", 0))
        per = None
        for lv, d in slots:
            c = count(d)
            if not c or c[1] != base[1] or lv <= lv0 or (c[0] - base[0]) % (lv - lv0):
                per = None
                break
            p = (c[0] - base[0]) // (lv - lv0)
            if per is not None and p != per:
                per = None
                break
            per = p
        if per:
            out["scaling"] = "slot-level"
            out["steps"] = [{"level": 1, "dice": "%dd%s" % (per, base[1])}]
        else:
            # Not the same dice each level up: the dice at each slot (core/srd_spells.gd, ui/sheet.gd dice_at).
            out["scaling"] = "slot-level"
            out["slots"] = {str(lv): d.replace(" ", "") for lv, d in slots}
    elif not slots and not lvls and base and int(s.get("level", 0)) > 0:
        # Only in the text: "the damage increases by 1d6 for each slot level above 2nd" (Branding
        # Smite), "by 1d8 for every two slot levels above 2nd" (Spiritual Weapon).
        hl = s.get("higher_level") or ""
        m = re.search(r"damage increases by (\d+)d(\d+) for (each|every two) (?:spell )?slot levels?", hl)
        if m and m.group(2) == base[1]:
            out["scaling"] = "slot-level"
            if m.group(3) == "each":
                out["steps"] = [{"level": 1, "dice": "%sd%s" % (m.group(1), m.group(2))}]
            else:
                lv0 = int(s["level"])
                out["slots"] = {str(lv): "%dd%s" % (base[0] + int(m.group(1)) * ((lv - lv0) // 2), base[1]) for lv in range(lv0 + 1, 10)}
    elif lvls:
        # A cantrip: the dice at the character levels where they grow.
        out["scaling"] = "character-level"
        last = dice
        for lv, d in lvls:
            if d != last:
                out["steps"].append({"level": lv, "dice": d})
                last = d
    return out


TYPES = ["acid", "bludgeoning", "cold", "fire", "force", "lightning", "necrotic", "piercing", "poison", "psychic", "radiant", "slashing", "thunder"]


def choose(s):
    """The damage types you pick from when you cast it (Chromatic Orb, Dragon's Breath), or []."""
    if "reduces the total damage" in s.get("desc", "").lower():
        return []  # Resistance (5.2): the type it protects from, not damage it deals
    for sent in re.split(r"(?<=[.])\s+", s.get("desc", "")):
        low = sent.lower()
        if ("choose" in low or "choice" in low) and "resistance" not in low and "reduce" not in low:
            found = [t for t in TYPES if re.search(r"\b%s\b" % t, low)]
            if len(found) >= 2:
                return sorted(found, key=lambda t: low.index(t))
    return []


def rider(s):
    """Damage it adds to your weapon hits while it lasts (Hunter's Mark, Divine Favor), or None.
    Not a smite's (once, on the next hit: it rolls as the spell's damage), nor one curse of several."""
    if "smite" in s["name"].lower() or "next time you hit" in s.get("desc", "").lower():
        return None
    for sent in re.split(r"(?<=[.])\s+", s.get("desc", "")):
        low = sent.lower()
        if not any(w in low for w in ("until the spell ends", "whenever you hit", "while these weapons", "on a hit", "attacks with", "when you hit")):
            continue
        # "an extra 1d6 damage … whenever you hit it with a weapon attack" (Hunter's Mark, Hex in
        # 5.2), "attacks with them deal 1d4 extra damage" (Enlarge/Reduce, 2014).
        m = re.search(r"(?:extra (\d+d\d+)|(\d+d\d+) extra) (?:(%s) )?damage" % "|".join(TYPES), low)
        if m and "target's attacks" in low:
            return None  # Enlarge/Reduce: the target's weapons (an ally's, mostly), not yours
        if m and ("hit" in low or "attack" in low):
            return {"dice": m.group(1) or m.group(2), "type": m.group(3)}
    return None


def in_app(s, dm, rd):
    """What the app does with it, beyond rolling (the user's idea, 2026-12-08: an "inApp" line the
    sheet doesn't show): "choose" asks the damage type when cast; "rider" adds its dice to your
    weapon hits while it lasts; "mark" asks who it's on (Hunter's Mark, Hex: the dice only on that
    target; when it drops, the mark can move); "lasts" stays on without concentration (Divine Favor
    in 5.2) until it's ended or the fight is over; "concentration" as the spell says."""
    tags = []
    if dm and dm.get("choose"):
        tags.append("choose")
    if rd:
        tags.append("rider")
        if re.search(r"(mark|curse) a new creature|move the mark", s.get("desc", ""), re.I):
            tags.append("mark")
        if not s.get("concentration"):
            tags.append("lasts")
    if s.get("concentration"):
        tags.append("concentration")
    return tags


def healing(s):
    m = re.search(r"regains? (?:a number of )?hit points equal to (\d+d\d+)", s.get("desc", ""), re.I)
    return m.group(1) if m else None


def to_html(text):
    out = []
    for para in re.split(r"\n\s*\n", (text or "").strip()):
        p = html.escape(para.strip(), quote=False)
        p = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", p)
        p = re.sub(r"(?<![\w*])[*_](?!\s)(.+?)(?<!\s)[*_](?![\w*])", r"<em>\1</em>", p)
        p = p.replace("\n", "<br>")
        if p:
            out.append("<p>%s</p>" % p)
    return "".join(out)


def shape(s):
    desc = to_html(s.get("desc"))
    hl = (s.get("higher_level") or "").strip()
    if hl:
        desc += "<p><strong>%s</strong> %s</p>" % ("At Higher Levels." if s["document"]["key"] == "srd-2014" else "Using a Higher-Level Spell Slot.", html.escape(hl, quote=False))  # (a cantrip's: apply_fixes)
    rd = rider(s)
    dm = damage(s)
    if rd and dm and dm["dice"] == rd["dice"]:
        dm = None  # its dice are the rider (Divine Favor): casting it deals nothing by itself
    return {"name": s["name"], "level": int(s.get("level", 0)), "school": (s.get("school") or {}).get("name"),
            "castingTime": casting_time(s.get("casting_time", "")), "range": rng(s), "components": components(s),
            "duration": duration(s), "concentration": bool(s.get("concentration")), "ritual": bool(s.get("ritual")),
            "attack": attack(s), "save": save(s), "damage": dm, "healing": healing(s), "description": desc,
            "rider": rd, "inApp": in_app(s, dm, rd)}


# SRD field fixes applied in build() so a fresh Open5e fetch keeps them. Each cites the SRD text.
FIXES = {
    # Wrong saving throw ability in Open5e's structured data.
    ("2014", "animal friendship"): {"save": "wis"},      # SRD 5.1: "must succeed on a Wisdom saving throw"
    ("2014", "detect thoughts"): {"save": "wis"},        # SRD 5.1: "the target must make a Wisdom saving throw"
    ("2014", "glyph of warding"): {                      # SRD 5.1: Explosive Runes "must make a Dexterity saving throw"
        "save": "dex",                                   # … "the damage of an explosive runes glyph increases by 1d8 for each slot level above 3rd"
        "damage": {"dice": "5d8", "type": "acid", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d8"}], "choose": ["acid", "cold", "fire", "lightning", "thunder"]},
        "inApp": ["choose"],                             # "acid, cold, fire, lightning, or thunder damage … (your choice when you create the glyph)"
    },
    ("2014", "ray of enfeeblement"): {"save": "con"},    # SRD 5.1: "can make a Constitution saving throw" at turn end
    ("2024", "conjure animals"): {"save": "dex"},        # SRD 5.2: Str save is caster advantage; targets save Dexterity
    ("2014", "legend lore"): {                           # Open5e: "incense worth 250 inches that fate consumes and four sticks of ivory"
        "components": "V, S, M (incense worth at least 250 gp, which the spell consumes, and four ivory strips worth at least 50 gp each)",
    },
    # SRD 5.1 p. 154; and two texts with a line lost on the way.
    ("2014", "heroism"): {"higher": "When you cast this spell using a spell slot of 2nd level or higher, you can target one additional creature for each slot level above 1st."},
    ("2024", "command"): {                               # SRD 5.2 p. 116: Approach
        "description": "<p>You speak a one-word command to a creature you can see within range. The target must succeed on a Wisdom saving throw or follow the command on its next turn. Choose the command from these options:</p><p>- <strong>Approach.</strong> The target moves toward you by the shortest and most direct route, ending its turn if it moves within 5 feet of you.<br>- <strong>Drop.</strong> The target drops whatever it is holding and then ends its turn.<br>- <strong>Flee.</strong> The target spends its turn moving away from you by the fastest available means.<br>- <strong>Grovel.</strong> The target has the Prone condition and then ends its turn.<br>- <strong>Halt.</strong> On its turn, the target doesn't move and takes no action or Bonus Action.</p><p><strong>Using a Higher-Level Spell Slot.</strong> You can affect one additional creature for each spell slot level above 1.</p>",
    },
    ("2014", "create or destroy water"): {               # SRD 5.1 p. 132: "extinguishing exposed flames in the area"
        "description": "<p>You either create or destroy water.</p><p><strong>Create Water.</strong> You create up to 10 gallons of clean water within range in an open container. Alternatively, the water falls as rain in a 30-foot cube within range, extinguishing exposed flames in the area.</p><p><strong>Destroy Water.</strong> You destroy up to 10 gallons of water in an open container within range. Alternatively, you destroy fog in a 30-foot cube within range.</p><p><strong>At Higher Levels.</strong> When you cast this spell using a spell slot of 2nd level or higher, you create or destroy 10 additional gallons of water, or the size of the cube increases by 5 feet, for each slot level above 1st.</p>",
    },
    # A first paragraph Open5e hasn't got ("first").
    ("2024", "moonbeam"): {                              # SRD 5.2 p. 151: with it, its area is read (core/area.gd)
        "first": "A silvery beam of pale light shines down in a 5-foot-radius, 40-foot-high Cylinder centered on a point within range. Until the spell ends, Dim Light fills the Cylinder, and you can take a Magic action on later turns to move the Cylinder up to 60 feet.",
    },
    ("2024", "greater invisibility"): {"first": "A creature you touch has the Invisible condition until the spell ends."},  # SRD 5.2 p. 137 (it had no text)
    # Wrong damage type / area / bogus leaked fields in Open5e.
    ("2024", "wall of ice"): {                           # SRD 5.2: "10d6 Cold damage" (Open5e listed fire first); "The damage the wall deals when it appears increases by 2d6" (Open5e's 1d6 is the frigid air's)
        "damage": {"dice": "10d6", "type": "cold", "scaling": "slot-level", "steps": [{"level": 1, "dice": "2d6"}]},
    },
    ("2014", "flaming sphere"): {"aoeValue": 5},         # SRD 5.1: "A 5-foot-diameter sphere" (20 ft is its light)
    ("2024", "freedom of movement"): {                   # SRD 5.2: Touch buff; Open5e leaked Freezing Sphere's 10d6/con/60ft
        "save": None, "damage": None, "aoeType": None, "aoeValue": None,
    },
    # Missing damage dice in Open5e raw data / typo in SRD 5.1 text.
    ("2014", "delayed blast fireball"): {                # SRD 5.1: "base damage is 12d6", +1d6 per slot above 7th
        "damage": {"dice": "12d6", "type": "fire", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}]},
    },
    ("2014", "symbol"): {                                # SRD 5.1 Death option: "10d10 necrotic damage" (raw typo "10d 10"), "a constitution saving throw" (Open5e took Insanity's)
        "save": "con",
        "damage": {"dice": "10d10", "type": "necrotic", "scaling": None, "steps": []},
    },
    # Missing healing strings (not matched by "hit points equal to XdY").
    ("2014", "regenerate"): {"healing": "4d8+15"},       # SRD 5.1: "The target regains 4d8 + 15 hit points"
    ("2024", "regenerate"): {"healing": "4d8+15"},       # SRD 5.2: "A creature you touch regains 4d8 + 15 Hit Points"
    ("2024", "power word heal"): {"healing": "all"},     # SRD 5.2: "The target regains all its Hit Points"
    ("2024", "prayer of healing"): {                     # SRD 5.2: "Casting Time: 10 minutes" … "regain 2d8 Hit Points" (no modifier)
        "healing": "2d8", "castingTime": "10 minutes",
    },
    # Higher-level dice Open5e left out (Duet's report and the spell sweep, 2026-12-17).
    ("2014", "acid arrow"): {                            # SRD 5.1: "the damage (both initial and later) increases by 1d4 for each slot level above 2nd"
        "damage": {"dice": "4d4", "type": "acid", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d4"}]},
    },
    ("2014", "arcane hand"): {                           # SRD 5.1: "the clenched fist option increases by 2d8 … for each slot level above 5th"
        "damage": {"dice": "4d8", "type": "force", "scaling": "slot-level", "steps": [{"level": 1, "dice": "2d8"}]},
    },
    ("2024", "arcane hand"): {                           # SRD 5.2: "The damage of the Clenched Fist increases by 2d8 … for each spell slot level above 5"
        "damage": {"dice": "5d8", "type": "force", "scaling": "slot-level", "steps": [{"level": 1, "dice": "2d8"}]},
    },
    ("2024", "ice knife"): {                             # SRD 5.2: "The Cold damage increases by 1d6": the explosion's, not the 1d10 Piercing
        "damage": {"dice": "1d10", "type": "piercing", "scaling": None, "steps": []},
    },
    ("2014", "wall of ice"): {                           # SRD 5.1: "the damage the wall deals when it appears increases by 2d6 … for each slot level above 6th"
        "damage": {"dice": "10d6", "type": "cold", "scaling": "slot-level", "steps": [{"level": 1, "dice": "2d6"}]},
    },
    ("2014", "wall of thorns"): {                        # SRD 5.1: "both types of damage increase by 1d8 for each slot level above 6th"
        "damage": {"dice": "7d8", "type": "piercing", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d8"}]},
    },
    # Duet's night list, 2026-12-23. The bolt, not the cloud (60 ft): "Each creature within 5 feet of that point".
    ("2014", "call lightning"): {"aoeType": "Sphere", "aoeValue": 5},
    ("2024", "call lightning"): {"aoeType": "Sphere", "aoeValue": 5},
    ("2014", "heal"): {"healing": "70"},                 # SRD 5.1: "causing it to regain 70 hit points" (+10 a slot level: core/heal_to.gd reads the words)
    ("2024", "heal"): {"healing": "70"},                 # SRD 5.2: "restoring 70 Hit Points"
    # Their schools as the SRD 5.1's own PDF has them (read with core/pdf_text.gd, 2026-12-23): Open5e says conjuration.
    ("2014", "mass cure wounds"): {"school": "Evocation"},
    ("2014", "revivify"): {"school": "Necromancy"},
    ("2014", "mass heal"): {"healing": "700", "school": "Evocation"},  # SRD 5.1: "up to 700 hit points, divided as you choose" (core/heal_to.gd pool_of)
    ("2024", "mass heal"): {"healing": "700"},           # SRD 5.2: the same
    ("2024", "dissonant whispers"): {                    # SRD 5.2: "The damage increases by 1d6 for each spell slot level above 1."
        "damage": {"dice": "3d6", "type": "psychic", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}]},
        "higher": "The damage increases by 1d6 for each spell slot level above 1.",
    },
    ("2024", "glyph of warding"): {                      # SRD 5.2: "5d8 Acid, Cold, Fire, Lightning, or Thunder damage (your choice when you create the glyph)"; "increases by 1d8 for each spell slot level above 3"
        "damage": {"dice": "5d8", "type": "acid", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d8"}], "choose": ["acid", "cold", "fire", "lightning", "thunder"]},
        "inApp": ["choose"],
    },
    ("2014", "forbiddance"): {                           # SRD 5.1: "5d10 radiant or necrotic damage (your choice when you cast this spell)"
        "damage": {"dice": "5d10", "type": "necrotic", "scaling": None, "steps": [], "choose": ["radiant", "necrotic"]}, "inApp": ["choose"],
    },
    ("2024", "forbiddance"): {                           # SRD 5.2: "5d10 Radiant or Necrotic damage (your choice when you cast this spell)"
        "damage": {"dice": "5d10", "type": "necrotic", "scaling": None, "steps": [], "choose": ["radiant", "necrotic"]}, "inApp": ["choose"],
    },
    ("2024", "prismatic spray"): {                       # SRD 5.2: rays 1 to 5 deal "12d6" of their own type (Open5e's 1d8 is the die that picks the ray): core/srd_spells.gd RAYS
        "damage": {"dice": "12d6", "type": "fire", "scaling": None, "steps": []},
    },
    ("2024", "prismatic wall"): {                        # SRD 5.2: the first layer, red: "12d6 Fire damage" (Open5e listed lightning, the third's)
        "save": "dex",                                   # SRD 5.2: "Each layer forces the creature to make a Dexterity saving throw"
        "damage": {"dice": "12d6", "type": "fire", "scaling": None, "steps": []},
    },
    ("2014", "wall of fire"): {                          # SRD 5.1's own words (Open5e's last lines were garbled and one was there twice)
        "damage": {"dice": "5d8", "type": "fire", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d8"}]},  # "the damage increases by 1d8 for each slot level above 4th"
        "description": "<p>You create a wall of fire on a solid surface within range. You can make the wall up to 60 feet long, 20 feet high, and 1 foot thick, or a ringed wall up to 20 feet in diameter, 20 feet high, and 1 foot thick. The wall is opaque and lasts for the duration.</p>"
                       "<p>When the wall appears, each creature within its area must make a Dexterity saving throw. On a failed save, a creature takes 5d8 fire damage, or half as much damage on a successful save.</p>"
                       "<p>One side of the wall, selected by you when you cast this spell, deals 5d8 fire damage to each creature that ends its turn within 10 feet of that side or inside the wall. A creature takes the same damage when it enters the wall for the first time on a turn or ends its turn there. The other side of the wall deals no damage.</p>"
                       "<p><strong>At Higher Levels.</strong> When you cast this spell using a spell slot of 5th level or higher, the damage increases by 1d8 for each slot level above 4th.</p>",
    },
    # Levels 4 and 5, read beside both books (2026-12-25).
    ("2024", "guardian of faith"): {                     # SRD 5.2 p. 137: "taking 20 Radiant damage on a failed save or half as much damage" (Open5e has none)
        "damage": {"dice": "20", "type": "radiant", "scaling": None, "steps": []},
    },
    ("2014", "phantasmal killer"): {"words": [("At the start of each of the target's turns", "At the end of each of the target's turns")]},  # SRD 5.1 p. 167
    ("2014", "weird"): {"words": [("At the start of each of the frightened creature's turns", "At the end of each of the frightened creature's turns")]},  # SRD 5.1 p. 192
    ("2014", "polymorph"): {"words": [("A shapechanger automatically succeeds on this saving throw.", "The spell has no effect on a shapechanger or a creature with 0 hit points.")]},  # SRD 5.1 p. 169
    ("2014", "fabricate"): {"aoeValue": 10},             # SRD 5.1 p. 141: "contained within a 10-foot cube" (5 is for metal and stone)
    ("2014", "fire shield"): {                           # SRD 5.1's own words, p. 144 (Open5e's were a rewording: "depending on the model")
        "description": "<p>Thin and wispy flames wreathe your body for the duration, shedding bright light in a 10-foot radius and dim light for an additional 10 feet. You can end the spell early by using an action to dismiss it.</p>"
                       "<p>The flames provide you with a warm shield or a chill shield, as you choose. The warm shield grants you resistance to cold damage, and the chill shield grants you resistance to fire damage.</p>"
                       "<p>In addition, whenever a creature within 5 feet of you hits you with a melee attack, the shield erupts with flame. The attacker takes 2d8 fire damage from a warm shield, or 2d8 cold damage from a cold shield.</p>",
    },
    ("2014", "hold monster"): {                          # SRD 5.1's own words, p. 154 (Open5e's: "At the end of each round", "a level 6 or higher location")
        "description": "<p>Choose a creature that you can see within range. The target must succeed on a Wisdom saving throw or be paralyzed for the duration. This spell has no effect on undead. At the end of each of its turns, the target can make another Wisdom saving throw. On a success, the spell ends on the target.</p>"
                       "<p><strong>At Higher Levels.</strong> When you cast this spell using a spell slot of 6th level or higher, you can target one additional creature for each slot level above 5th. The creatures must be within 30 feet of each other when you target them.</p>",
    },
    ("2014", "dispel evil and good"): {"attack": None},  # SRD 5.1 p. 136: the melee spell attack is Dismissal's, a later action; the cast has none
    ("2024", "hallow"): {"words": [("- <strong><em>Silence.</em></strong>", "- <strong><em>Resistance.</em></strong> Creatures of any types you choose have Resistance to one damage type of your choice while in the area.<br>- <strong><em>Silence.</em></strong>")]},  # SRD 5.2 p. 138 (Open5e left it out)
    # The save its damage asks for, not the spell's first one (the review of 2026-12-23): the app's own
    # copy of these is core/srd_spells.gd SAVES, for sheets that keep another.
    ("2014", "earthquake"): {"save": "dex"},             # SRD 5.1: "must make a dexterity saving throw … knocked prone"; CON is only for a concentrating creature's concentration
    ("2014", "prismatic wall"): {"save": "dex"},         # SRD 5.1: each layer "a dexterity saving throw"; CON is against blindness near the wall
    ("2024", "wall of thorns"): {"damage_type": "piercing"},  # SRD 5.2: "taking 7d8 Piercing damage" as it appears; the slashing is for entering it (core/srd_spells.gd SECOND)
    ("2014", "reverse gravity"): {"aoeValue": 50},       # SRD 5.1: "a 50-foot-radius, 100-foot high cylinder"
    # A save the spell doesn't have (Duet's SRD check, 2026-12-17).
    ("2014", "shapechange"): {"save": None},             # SRD 5.1: no saving throw (Open5e read "Charisma scores")
    # Nor these (2026-12-23): Open5e read the bonus or the later save out of their words.
    ("2014", "haste"): {"save": None},                   # SRD 5.1: "it has advantage on Dexterity saving throws"
    ("2024", "haste"): {"save": None},                   # SRD 5.2: "it has Advantage on Dexterity saving throws"
    ("2014", "beacon of hope"): {"save": None},          # SRD 5.1: "advantage on Wisdom saving throws and death saving throws"
    ("2024", "beacon of hope"): {"save": None},          # SRD 5.2: the same
    ("2014", "gaseous form"): {"save": None},            # SRD 5.1: "a willing creature you touch"; it has advantage on CON saves
    ("2024", "gaseous form"): {"save": None},            # SRD 5.2: the same
    ("2014", "plant growth"): {"castingTime": "1 action or 8 hours"},  # SRD 5.1's own header
    ("2024", "plant growth"): {"castingTime": "1 action or 8 hours"},  # SRD 5.2: "Action (Overgrowth) or 8 hours (Enrichment)"
    ("2014", "water walk"): {"components": "V, S, M (a piece of cork)"},  # SRD 5.1
    ("2014", "irresistible dance"): {"save": None},      # SRD 5.1: no save at the cast; a dancing creature's action makes a WIS save
    ("2014", "gaseous form"): {"save": None},            # both years: its good is advantage on STR, DEX and CON saves
    ("2024", "gaseous form"): {"save": None},
    ("2014", "heroes' feast"): {"save": None},           # SRD 5.1: "makes all wisdom saving throws with advantage": its good, not a save against it
    ("2024", "heroes' feast"): {"damage": None},         # SRD 5.2: the 2d10 is the hit point maximum's, not damage
    ("2024", "conjure celestial"): {                     # SRD 5.2: Searing Light, "6d12 Radiant damage … or half as much"; "The healing and damage increase by 1d12"
        "save": "dex", "damage": {"dice": "6d12", "type": "radiant", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d12"}]},
        "aoeType": "Cylinder", "aoeValue": 10,
    },
    ("2014", "magic circle"): {"save": None},            # SRD 5.1: only one that tries to pass by teleport saves
    ("2024", "magic circle"): {"save": None},            # SRD 5.2: the same
    # A second damage part of another type, rolled with the first (Duet's SRD gaps, 2026-12-20, #7:
    # Open5e gives the first only). plus {dice, type, scaling, steps}: its own dice at higher slots.
    ("2014", "ice storm"): {                             # SRD 5.1: "2d8 bludgeoning damage and 4d6 cold damage"; "the bludgeoning damage increases by 1d8"
        "damage": {"dice": "2d8", "type": "bludgeoning", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d8"}], "plus": {"dice": "4d6", "type": "cold"}},
    },
    ("2024", "ice storm"): {                             # SRD 5.2: "2d10 Bludgeoning damage and 4d6 Cold damage"; "The Bludgeoning damage increases by 1d10"
        "damage": {"dice": "2d10", "type": "bludgeoning", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d10"}], "plus": {"dice": "4d6", "type": "cold"}},
    },
    ("2014", "flame strike"): {                          # SRD 5.1: "4d6 fire damage and 4d6 radiant damage"; "the fire damage or the radiant damage (your choice) increases by 1d6": the fire
        "damage": {"dice": "4d6", "type": "fire", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}], "plus": {"dice": "4d6", "type": "radiant"}},
    },
    ("2024", "flame strike"): {                          # SRD 5.2: "5d6 Fire damage and 5d6 Radiant damage"; "The Fire damage and the Radiant damage increase by 1d6"
        "damage": {"dice": "5d6", "type": "fire", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}],
                   "plus": {"dice": "5d6", "type": "radiant", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}]}},
    },
    ("2014", "meteor swarm"): {                          # SRD 5.1: "20d6 fire damage and 20d6 bludgeoning damage"
        "damage": {"dice": "20d6", "type": "fire", "scaling": None, "steps": [], "plus": {"dice": "20d6", "type": "bludgeoning"}},
    },
    ("2024", "meteor swarm"): {                          # SRD 5.2: "20d6 Fire damage and 20d6 Bludgeoning damage"
        "damage": {"dice": "20d6", "type": "fire", "scaling": None, "steps": [], "plus": {"dice": "20d6", "type": "bludgeoning"}},
    },
}

# Spells whose damage field is NOT dealt when cast (omitted for normal cast-time damage spells):
#   "later"   - dealt on a later turn, when entering/starting/ending a turn in the area, moving, or on a trigger
#   "special" - only in a rare/conditional edge case, optional mode, or a non-cast roll (e.g. colour/HP die)
# and those dealt at the cast and again while the spell lasts, with no new slot:
#   "again"   - on your later turns (what it takes of the turn: core/srd_spells.gd AGAIN_COST) or a trigger
DAMAGE_WHEN = {
    # Later turn / area trigger / summoned attack / stored glyph.
    ("2014", "black tentacles"): "later",    # SRD 5.1: 3d6 when a creature enters or starts its turn there (2024 hits on cast)
    ("2014", "cloudkill"): "later",          # SRD 5.1: 5d8 when a creature enters or starts its turn in the cloud
    ("2024", "conjure animals"): "later",    # SRD 5.2: 3d10 when a creature enters/ends its turn within 10 ft of the pack
    ("2024", "conjure elemental"): "later",  # SRD 5.2: 8d8 when a creature enters/ends its turn within 5 ft of the spirit
    ("2024", "dragon's breath"): "later",    # SRD 5.2: 3d6 rolled later by the touched creature as a Magic action
    ("2014", "faithful hound"): "later",     # SRD 5.1: 4d8 when the hound bites a creature within 5 ft on your turns
    ("2024", "faithful hound"): "later",     # SRD 5.2: 4d8 when the hound bites on a Dex save at the start of your turns
    ("2014", "fire shield"): "later",        # SRD 5.1: 2d8 to a creature that hits you with a melee attack from within 5 ft
    ("2024", "fire shield"): "later",        # SRD 5.2: 2d8 retaliation when hit by a melee attack within 5 ft
    ("2014", "flaming sphere"): "later",     # SRD 5.1: 2d6 when a creature ends its turn within 5 ft or is rammed
    ("2024", "flaming sphere"): "later",     # SRD 5.2: 2d6 when a creature ends its turn within 5 ft or is rammed
    ("2014", "glyph of warding"): "later",   # SRD 5.1: 5d8 when the stored Explosive Runes glyph triggers
    ("2014", "guardian of faith"): "later",  # SRD 5.1: 20 radiant when a hostile creature moves within 10 ft
    ("2024", "guardian of faith"): "later",  # SRD 5.2: the same, or starts its turn there
    ("2014", "moonbeam"): "later",           # SRD 5.1: 2d10 when a creature enters or starts its turn in the beam (2024 hits on cast)
    ("2014", "phantasmal killer"): "later",  # SRD 5.1: 4d10 at the end of the target's turns (2024 hits on cast)
    ("2014", "spike growth"): "later",       # SRD 5.1: 2d4 piercing per 5 ft moved through the area
    ("2024", "spike growth"): "later",       # SRD 5.2: 2d4 piercing per 5 ft moved through the area
    ("2014", "spirit guardians"): "later",   # SRD 5.1: 3d8 when an enemy enters or starts its turn in the area
    ("2024", "spirit guardians"): "later",   # SRD 5.2: 3d8 when an enemy enters or ends its turn in the emanation
    ("2014", "symbol"): "later",             # SRD 5.1: 10d10 Death glyph only when triggered
    ("2024", "symbol"): "later",             # SRD 5.2: 10d10 Death glyph only when triggered
    ("2014", "web"): "later",                # SRD 5.1: 2d4 fire only if the webs are ignited
    ("2024", "web"): "later",                # SRD 5.2: 2d4 fire only if the webs are ignited
    ("2014", "weird"): "later",              # SRD 5.1: 4d10 at the end of each of the target's turns (2024 hits on cast)
    # Rare / conditional edge case or non-cast roll.
    ("2014", "bestow curse"): "special",     # SRD 5.1: 1d8 necrotic is only curse option 4 (extra damage on your attacks/spells)
    ("2024", "bestow curse"): "special",     # SRD 5.2: 1d8 necrotic is only curse option 4 (extra damage on your attacks/spells)
    ("2014", "dimension door"): "special",   # SRD 5.1: 4d6 force only if arriving in an occupied space
    ("2024", "dimension door"): "special",   # SRD 5.2: 4d6 force only if arriving in an occupied space
    ("2014", "meld into stone"): "special",  # SRD 5.1: 6d6 bludgeoning only if the stone is partially destroyed/expelled
    ("2024", "meld into stone"): "special",  # SRD 5.2: 6d6 force only if the stone is partially destroyed/expelled
    ("2014", "teleport"): "special",         # SRD 5.1: 3d10 force only on a teleport mishap
    ("2014", "branding smite"): "later",     # SRD 5.1: cast first; the 2d6 comes with the next weapon hit
    # Duet's night list, 2026-12-23: sent to the DM at the cast, though nothing takes it yet.
    ("2014", "blade barrier"): "later",      # SRD 5.1: 6d10 "when a creature enters the wall's area for the first time on a turn or starts its turn there"
    ("2014", "forbiddance"): "later",        # SRD 5.1: 5d10 when a chosen creature "enters the spell's area for the first time on a turn or starts its turn there"
    ("2024", "forbiddance"): "later",        # SRD 5.2: the same, or "ends its turn there"
    ("2024", "conjure woodland beings"): "later",  # SRD 5.2: 5d8 whenever the emanation enters a creature's space, it enters the emanation or ends its turn there
    ("2014", "prismatic wall"): "later",     # SRD 5.1: each layer's damage as a creature reaches into or passes through the wall
    ("2024", "prismatic wall"): "later",     # SRD 5.2: the same
    ("2014", "geas"): "later",               # SRD 5.1: 5d10 "each time it acts in a manner directly counter to your instructions"
    ("2024", "geas"): "later",               # SRD 5.2: 5d10 "if it acts in a manner directly counter to your command"
    ("2014", "dream"): "later",              # SRD 5.1: 3d6 "when the target wakes up"
    ("2024", "dream"): "later",              # SRD 5.2: 3d6 "when it wakes up"
    ("2014", "control water"): "later",      # SRD 5.1: 2d8 only in the Whirlpool, as a creature enters it or starts its turn there
    ("2024", "control water"): "later",      # SRD 5.2: the same
    ("2014", "delayed blast fireball"): "later",  # SRD 5.1: "When the spell ends … the bead blossoms"; +1d6 at the end of each of your turns (core/srd_spells.gd GROWS)
    ("2024", "delayed blast fireball"): "later",  # SRD 5.2: the same
    ("2024", "glyph of warding"): "later",   # SRD 5.2: 5d8 when the Explosive Rune is triggered
    ("2024", "ensnaring strike"): "later",   # SRD 5.2: "While Restrained, the target takes 1d6 Piercing damage at the start of each of its turns"
    ("2024", "phantasmal force"): "later",   # SRD 5.2: "On each of your turns, such a phantasm can deal 2d8 Psychic damage"
    ("2014", "earthquake"): "later",         # SRD 5.1: 5d6 only to a creature near a structure that collapses (the cast knocks prone: data/in_app.json)
    ("2024", "earthquake"): "later",         # SRD 5.2: 12d6, the same
    ("2014", "wish"): "special",             # SRD 5.1: 1d10 a level to the caster, for spells cast after the stress of a wish
    ("2024", "wish"): "special",             # SRD 5.2: the same
    ("2014", "contact other plane"): "special",  # SRD 5.1: 6d6 to the caster, on their own failed save
    ("2024", "contact other plane"): "special",  # SRD 5.2: the same
    ("2024", "blade barrier"): "again",      # SRD 5.2: "also makes that save if it enters the wall's space or ends its turn there"
    ("2024", "black tentacles"): "again",    # SRD 5.2: "also makes that save if it enters the area or ends it turn there"
    ("2014", "incendiary cloud"): "again",   # SRD 5.1: "must also make this saving throw when it enters the spell's area for the first time on a turn or ends its turn there"
    ("2024", "incendiary cloud"): "again",   # SRD 5.2: the same, and when the cloud moves into its space
    # At the cast, and again on later turns while it lasts (Duet's SRD gaps, 2026-12-20, #5: a second
    # cast and slot was the only way).
    ("2014", "call lightning"): "again",     # SRD 5.1: "On each of your turns until the spell ends, you can use your action to call down lightning in this way again"
    ("2024", "call lightning"): "again",     # SRD 5.2: "you can take a Magic action to call down lightning in that way again"
    ("2014", "heat metal"): "again",         # SRD 5.1: "you can use a bonus action on each of your subsequent turns to cause this damage again"
    ("2024", "heat metal"): "again",         # SRD 5.2: "you can take a Bonus Action on each of your later turns to deal this damage again"
    ("2014", "vampiric touch"): "again",     # SRD 5.1: "you can make the attack again on each of your turns as an action"
    ("2024", "vampiric touch"): "again",     # SRD 5.2: "you can make the attack again on each of your turns as a Magic action"
    ("2014", "flame blade"): "later",        # SRD 5.1: "You can use your action to make a melee spell attack with the fiery blade"
    ("2024", "flame blade"): "later",        # SRD 5.2: "As a Magic action, you can make a melee spell attack with the fiery blade"
    ("2014", "sunbeam"): "again",            # SRD 5.1: "You can create a new line of radiance as your action on any turn until the spell ends"
    ("2024", "sunbeam"): "again",            # SRD 5.2: "you can take a Magic action to create a new Line of radiance"
    ("2014", "wall of fire"): "again",       # SRD 5.1: 5d8 "to each creature that ends its turn within 10 feet of that side or inside the wall"
    ("2024", "wall of fire"): "again",       # SRD 5.2: the same, and "when it enters the wall for the first time on a turn"
    ("2024", "cloudkill"): "again",          # SRD 5.2 p. 116: "Each creature in the Sphere makes a Constitution saving throw"; and "when the Sphere moves into its space and when it enters the Sphere or ends its turn there"
    ("2014", "insect plague"): "again",      # SRD 5.1: "must also make this saving throw when it enters the spell's area for the first time on a turn or ends its turn there"
    ("2024", "insect plague"): "again",      # SRD 5.2: "also makes this save when it enters the spell's area for the first time on a turn or ends its turn there"
    # Again, and not the cast's own damage: core/srd_spells.gd SECOND (found beside Duet's list of 2026-12-23).
    ("2014", "acid arrow"): "again",         # SRD 5.1: "and 2d4 acid damage at the end of its next turn"
    ("2024", "acid arrow"): "again",         # SRD 5.2: the same
    ("2024", "ice knife"): "again",          # SRD 5.2: "Hit or miss, the shard then explodes": 2d6 cold
    ("2024", "phantasmal killer"): "again",  # SRD 5.2: at the end of each of its turns, "On a failed save, it takes the Psychic damage again"
    ("2024", "searing smite"): "again",      # SRD 5.2: "At the start of each of its turns until the spell ends, the target takes 1d6 Fire damage"
    ("2014", "storm of vengeance"): "again", # SRD 5.1: rounds 2 to 10, each its own
    ("2024", "storm of vengeance"): "again", # SRD 5.2: turns 2 to 10
    ("2024", "tsunami"): "again",            # SRD 5.2: 5d10 as the wall moves, 1d10 less each round
    ("2024", "vitriolic sphere"): "again",   # SRD 5.2: "another 5d4 Acid damage at the end of its next turn"
    ("2014", "wall of ice"): "again",        # SRD 5.1: 5d6 cold (CON) for "moving through the sheet of frigid air"
    ("2024", "wall of ice"): "again",        # SRD 5.2: the same
    ("2014", "wall of thorns"): "again",     # SRD 5.1: 7d8 slashing when a creature "enters the wall on a turn or ends its turn there"
    ("2024", "wall of thorns"): "again",     # SRD 5.2: the same
    ("2024", "weird"): "again",              # SRD 5.2: 5d10 on a failed save at the end of its turn
    ("2024", "conjure celestial"): "again",  # SRD 5.2: when the light moves over a creature, or it "enters the Cylinder or ends its turn there"
    ("2024", "conjure fey"): "again",        # SRD 5.2: "As a Bonus Action on your later turns, you can teleport the spirit … and make the attack against a creature within 5 feet of it"
    ("2024", "moonbeam"): "again",           # SRD 5.2: "also makes this save when the spell's area moves into its space and when it enters the spell's area or ends its turn there"
}


# The lines over a spell's text where Open5e has them wrong, as the two books print them (every spell of both
# read by the "heads" command, 2026-12-25). Open5e's 2024 "10 minutes" came as "1 minute", its 8, 12 and 24 hours as "1 hour".
HEADS = {
    ("2024", "awaken"): {"castingTime": "8 hours"},
    ("2024", "clairvoyance"): {"castingTime": "10 minutes"},
    ("2024", "contingency"): {"castingTime": "10 minutes"},
    ("2024", "control weather"): {"castingTime": "10 minutes"},
    ("2024", "fabricate"): {"castingTime": "10 minutes"},
    ("2024", "hallow"): {"castingTime": "24 hours"},
    ("2024", "hallucinatory terrain"): {"castingTime": "10 minutes"},
    ("2024", "heroes' feast"): {"castingTime": "10 minutes"},
    ("2024", "legend lore"): {"castingTime": "10 minutes"},
    ("2024", "mirage arcane"): {"castingTime": "10 minutes"},
    ("2024", "planar ally"): {"castingTime": "10 minutes"},
    ("2024", "plant growth"): {"castingTime": "1 action"},  # "Action (Overgrowth) or 8 hours (Enrichment)": the action, as 2014's (a turn goes by it)
    ("2024", "private sanctum"): {"castingTime": "10 minutes"},
    ("2024", "scrying"): {"castingTime": "10 minutes"},
    ("2024", "simulacrum"): {"castingTime": "12 hours"},
    ("2014", "etherealness"): {"duration": "Up to 8 hours"},
    ("2024", "etherealness"): {"duration": "Up to 8 hours"},
    ("2014", "prestidigitation"): {"duration": "Up to 1 hour"},
    ("2024", "prestidigitation"): {"duration": "Up to 1 hour"},
    ("2014", "thaumaturgy"): {"duration": "Up to 1 minute"},
    ("2024", "thaumaturgy"): {"duration": "Up to 1 minute"},
    ("2014", "confusion"): {"components": "V, S, M (three nut shells)"},
    ("2014", "detect thoughts"): {"components": "V, S, M (a copper piece)"},
    ("2014", "enlarge/reduce"): {"components": "V, S, M (a pinch of powdered iron)"},
    ("2014", "feather fall"): {"components": "V, M (a small feather or piece of down)"},
    ("2014", "fire shield"): {"components": "V, S, M (a bit of phosphorus or a firefly)"},
    ("2014", "hold monster"): {"components": "V, S, M (a small, straight piece of iron)"},
    ("2014", "illusory script"): {"components": "S, M (a lead-based ink worth at least 10 gp, which the spell consumes)"},
    ("2014", "see invisibility"): {"components": "V, S, M (a pinch of talc and a small sprinkling of powdered silver)"},
    ("2014", "shatter"): {"components": "V, S, M (a chip of mica)"},
    ("2014", "spike growth"): {"components": "V, S, M (seven sharp thorns or seven small twigs, each sharpened to a point)"},
    ("2014", "stone shape"): {"components": "V, S, M (soft clay, which must be worked into roughly the desired shape of the stone object)"},
    ("2014", "water breathing"): {"components": "V, S, M (a short reed or piece of straw)"},
    ("2014", "water walk"): {"components": "V, S, M (a piece of cork)"},
    ("2024", "jump"): {"components": "V, S, M (a grasshopper's hind leg)"},
}

# Lines Open5e lost from a spell's text, or got wrong: [as it has them, as the book does], levels 6 to 9.
WORDS = {
    ("2024", "chain lightning"): [["half as much damage on a successful one.</p>", "half as much damage on a successful one.</p><p><strong>Using a Higher-Level Spell Slot.</strong> One additional bolt leaps from the first target to another target for each spell slot level above 6.</p>"]],
    ("2024", "conjure celestial"): [["shines on it: Until the spell ends", "shines on it:</p><p><strong>Healing Light.</strong> The target regains Hit Points equal to 4d12 plus your spellcasting ability modifier.</p>"
        "<p><strong>Searing Light.</strong> The target makes a Dexterity saving throw, taking 6d12 Radiant damage on a failed save or half as much damage on a successful one.</p><p>Until the spell ends"]],
    ("2024", "antimagic field"): [["counts against its duration.</p>", "counts against its duration.</p><p><em>Dispel Magic</em> has no effect on the aura, and the auras created by different <em>Antimagic Field</em> spells don't nullify each other.</p>"]],
    ("2024", "tsunami"): [[" ### U-Z Spells", ""]],
    ("2014", "mirror image"): [["  roll a d20 to determine", ""]],
    ("2014", "mending"): [["no longer than 1 foot", "no larger than 1 foot"]],
    ("2014", "unseen servant"): [["pouring wind", "pouring wine"]],
    ("2014", "disguise self"): [["inspect your apperance", "inspect your appearance"]],
    ("2014", "animate objects"): [["### Animated Object Statistics", "Animated Object Statistics"]],
    ("2014", "phantasmal killer"): [["At the start of each of the target's turns", "At the end of each of the target's turns"]],
    ("2014", "weird"): [["At the start of each of the frightened creature's turns", "At the end of each of the frightened creature's turns"]],
    ("2014", "divine word"): [["50hp or less:", "50 hit points or fewer:"], ["40 hp or less:", "40 hit points or fewer:"], ["30 hp or less: blinded, deafened and dazed", "30 hit points or fewer: blinded, deafened, and stunned"],
        ["20 hp or less:", "20 hit points or fewer:"]],
    ("2014", "control weather"): [["you can change its direction.</p>", "you can change its direction.</p>"
        "<p><strong>Precipitation.</strong> Stage 1: clear. 2: light clouds. 3: overcast or ground fog. 4: rain, hail, or snow. 5: torrential rain, driving hail, or blizzard.</p>"
        "<p><strong>Temperature.</strong> Stage 1: unbearable heat. 2: hot. 3: warm. 4: cool. 5: cold. 6: arctic cold.</p>"
        "<p><strong>Wind.</strong> Stage 1: calm. 2: moderate wind. 3: strong wind. 4: gale. 5: storm.</p>"]],
    ("2014", "teleport"): [["<p><strong>Familiarity.</strong>",
        "<p><strong>Permanent circle or associated object:</strong> on target 01-100.<br><strong>Very familiar:</strong> mishap 01-05, similar area 06-13, off target 14-24, on target 25-100."
        "<br><strong>Seen casually:</strong> mishap 01-33, similar area 34-43, off target 44-53, on target 54-100."
        "<br><strong>Viewed once, or description:</strong> mishap 01-43, similar area 44-53, off target 54-73, on target 74-100."
        "<br><strong>False destination:</strong> mishap 01-50, similar area 51-100.</p><p><strong>Familiarity.</strong>"]],
}


def heads(data_path, pdfs):
    """Each spell's lines over its text beside the book's own: what differs, printed. Not differences: 2014's
    "1 action or 8 hours" (Plant Growth: the action), a Self area's words, "one minute" for "1 minute"."""
    import subprocess
    data = json.load(open(data_path))
    plain = lambda v: re.sub(r"[^a-z0-9+]", "", v.lower())
    n = 0
    for rules, pdf, first, last in (("2014", pdfs[0], 114, 194), ("2024", pdfs[1], 107, 175)):
        t = ""
        for page in range(first, last + 1):
            for x in (0, 306):  # one column at a time: pdftotext's own order mixes them
                t += subprocess.run(["pdftotext", "-f", str(page), "-l", str(page), "-x", str(x), "-y", "0", "-W", "306", "-H", "792", pdf, "-"], capture_output=True, text=True, check=True).stdout
        for a, b in (("\u00ad", ""), ("\u2010", "-"), ("\u2011", "-"), ("\u2019", "'"), ("\f", " ")):
            t = t.replace(a, b)
        t = re.sub(r"\s+", " ", re.sub(r"(\d+\s+)?System\s+Reference\s+Document\s+5[.\d]*(\s+\d+)?", " ", t))
        for key, sp in sorted(data[rules].items()):
            sch = sp["school"]
            top = {"2014": r"%d\w\w[- ]*level %s" % (sp["level"], sch) if sp["level"] else "%s cantrip" % sch, "2024": r"Level %d %s \(" % (sp["level"], sch) if sp["level"] else r"%s Cantrip \(" % sch}[rules]
            m = re.search(r"%s %s(.{0,80}?)(?:Casting Time: (.*?) )?Range: (.*?) Components?: (.*?) Duration: (.{90})" % (re.escape(sp["name"]).replace("/", " ?/ ?"), top), t, re.I)
            if not m:
                print(rules, key, "not found in the book, or its level or school differ:", sp["level"], sch)
                n += 1
                continue
            ct, r, comp, dur = (v or "" for v in m.groups()[1:])
            far = sp["range"]["feet"]
            mr = re.match(r"([\d,]+) (feet|foot|mile)", r)
            for what, book, ours, same in (
                    ("casting time", ct, sp["castingTime"], ct == "" or plain(re.sub("(?i)^(action|bonus|reaction)", r"1 \1", ct.replace("Ritual", "").replace("ritual", ""))).startswith(plain(sp["castingTime"]))),
                    ("range", r, sp["range"], far == int(mr.group(1).replace(",", "")) * (5280 if mr.group(2) == "mile" else 1) if mr else plain(r).startswith(plain(sp["range"]["origin"]))),
                    ("components", comp, sp["components"], plain(comp) == plain(sp["components"])),
                    ("duration", dur, sp["duration"], plain(dur.replace("one minute", "1 minute").replace("1 day", "24 hours")).startswith(plain(sp["duration"].replace("1 day", "24 hours")))),
                    ("ritual", m.group(1) + ct, sp["ritual"], ("ritual" in (m.group(1) + ct).lower()) == sp["ritual"])):
                if not same:
                    print("%s %s, %s: the book %r, the data %r" % (rules, key, what, book, ours))
                    n += 1
    print(n, "differ")
    return n


def apply_fixes(rules, key, sp):
    fix = FIXES.get((rules, key))
    if fix:
        for k, v in fix.items():
            if k == "damage_type" and sp.get("damage"):
                sp["damage"]["type"] = v
            elif k in ("aoeType", "aoeValue"):
                sp["range"][k] = v
            elif k == "higher":  # the higher slots' line, when Open5e has none
                line = "<p><strong>%s</strong> %s</p>" % ("At Higher Levels." if rules == "2014" else "Using a Higher-Level Spell Slot.", html.escape(v, quote=False))
                if not sp["description"].endswith(line):
                    sp["description"] += line
            elif k == "words":  # a sentence of Open5e's that isn't the book's
                for was, now in v:
                    if now not in sp["description"]:
                        sp["description"] = sp["description"].replace(was, now)
            elif k == "first":  # the first paragraph, when Open5e has none
                line = "<p>%s</p>" % html.escape(v, quote=False)
                if not sp["description"].startswith(line):
                    sp["description"] = line + sp["description"]
            else:
                sp[k] = v
    sp.update(HEADS.get((rules, key), {}))
    for was, book in WORDS.get((rules, key), []):
        if book not in sp["description"] or book == "":
            sp["description"] = sp["description"].replace(was, book)
    when = DAMAGE_WHEN.get((rules, key))
    if when:
        sp["damageWhen"] = when
    else:
        sp.pop("damageWhen", None)
    if rules == "2024" and sp["level"] == 0:  # SRD 5.2's heading for a cantrip: no slot makes it grow
        sp["description"] = sp["description"].replace("<strong>Using a Higher-Level Spell Slot.</strong>", "<strong>Cantrip Upgrade.</strong>")
    sp["description"] = re.sub(r"\bo f\b", "of", sp["description"])  # the PDF's lines broke "of" in two (Hold Monster)
    # SRD 5.1's hyphens came as "-", a soft hyphen and "--": "10-foot-radius" wasn't read as an area (Shatter).
    sp["description"] = re.sub("-*\u00ad-*", "-", sp["description"])
    return sp


CASTERS = ["bard", "cleric", "druid", "paladin", "ranger", "sorcerer", "warlock", "wizard"]


def _get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "CharacterCompanion-tools/1 (SRD spell list)", "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.load(r)


# The 5e SRD API's class lists, where SRD 5.1's own "Spell Lists" say otherwise (all eight 2014 lists read
# against its text, 2026-12-21; the 2024 lists agree with SRD 5.2's spell headers).
CLASS_FIXES = {
    ("2014", "faerie fire"): ["Bard", "Druid"],
    ("2014", "divination"): ["Cleric"],
    ("2014", "arcane eye"): ["Wizard"],
    ("2014", "meld into stone"): ["Cleric", "Druid"],
    ("2014", "create food and water"): ["Cleric", "Paladin"],
}


def class_lists():
    """{rules: {spell name in lower case: [class names]}} for both rule sets."""
    out = {"2014": {}, "2024": {}}
    for c in CASTERS:
        for x in _get("https://www.dnd5eapi.co/api/2014/classes/%s/spells" % c)["results"]:
            out["2014"].setdefault(x["name"].lower(), []).append(c.capitalize())
    url = "https://api.open5e.com/v2/spells/?document__key=srd-2024&limit=100&fields=name,classes"
    while url:
        d = _get(url)
        for x in d["results"]:
            out["2024"][x["name"].lower()] = sorted(k["name"] for k in x.get("classes") or [])
        url = d.get("next")
    for (rules, key), names in CLASS_FIXES.items():
        out[rules][key] = names
    return out


def add_classes(data, lists):
    for rules in ("2014", "2024"):
        missing = [k for k in lists[rules] if k not in data[rules]]
        if missing:
            print(rules, "class lists name spells the data hasn't:", missing)
        for key, sp in data[rules].items():
            sp["classes"] = sorted(lists[rules].get(key, []))
        print(rules, "spells on no class list:", [k for k, sp in data[rules].items() if not sp["classes"]])


def fix_only(out_path):
    """FIXES and DAMAGE_WHEN on the file as it is, without fetching the spells again."""
    data = json.load(open(out_path))
    for rules, key in list(FIXES) + list(HEADS) + list(WORDS) + list(DAMAGE_WHEN):
        if key not in data[rules]:
            sys.exit("no such spell: %s %s" % (rules, key))
    for rules in ("2014", "2024"):
        for key, sp in data[rules].items():
            apply_fixes(rules, key, sp)
    json.dump(data, open(out_path, "w"), ensure_ascii=False, separators=(",", ":"), sort_keys=True)


def classes_only(out_path):
    data = json.load(open(out_path))
    add_classes(data, class_lists())
    data["_source"] = SOURCE
    json.dump(data, open(out_path, "w"), ensure_ascii=False, separators=(",", ":"), sort_keys=True)


SOURCE = ("System Reference Document 5.1 (2014 rules) and 5.2 (2024 rules) by Wizards of the Coast LLC, "
          "CC-BY-4.0 (https://creativecommons.org/licenses/by/4.0/). Data from Open5e (https://open5e.com); "
          "the 2014 class spell lists from the 5e SRD API (https://www.dnd5eapi.co).")


def build(folder, out_path):
    data = {"_source": SOURCE, "2014": {}, "2024": {}}
    for doc, rules in DOCS.items():
        for s in json.load(open("%s/raw-%s.json" % (folder, doc))):
            key = s["name"].lower()
            data[rules][key] = apply_fixes(rules, key, shape(s))
    add_classes(data, class_lists())
    json.dump(data, open(out_path, "w"), ensure_ascii=False, separators=(",", ":"), sort_keys=True)
    print(out_path, {k: len(v) for k, v in data.items() if isinstance(v, dict)})


if __name__ == "__main__":
    if sys.argv[1:2] == ["fetch"]:
        fetch(sys.argv[2])
    elif sys.argv[1:2] == ["build"]:
        build(sys.argv[2], sys.argv[3])
    elif sys.argv[1:2] == ["fix"]:
        fix_only(sys.argv[2])
    elif sys.argv[1:2] == ["heads"]:
        sys.exit(1 if heads(sys.argv[2], sys.argv[3:5]) else 0)
    elif sys.argv[1:2] == ["classes"]:
        classes_only(sys.argv[2])
    else:
        print(__doc__)
        sys.exit(2)
