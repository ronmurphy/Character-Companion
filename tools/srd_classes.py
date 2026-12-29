#!/usr/bin/env python3
"""Builds app/data/srd_classes.json: what each class gets at each level, for the level-up window
(ui/level_up.gd, core/level_up.gd), in the 2014 rules (SRD 5.1) and the 2024 rules (SRD 5.2).
Source: 5e-bits/5e-database (the System Reference Document 5.1 and 5.2 by Wizards of the Coast LLC,
CC-BY-4.0; the project MIT). Only the SRD: its one subclass per class, its feats. Nothing else.
  for y in 2014 2024; do for f in Classes Levels Features Feats; do
    curl -sfL -o /tmp/srd/$y-$f.json https://raw.githubusercontent.com/5e-bits/5e-database/main/src/$y/en/5e-SRD-$f.json; done; done
  python3 -I app/tools/srd_classes.py /tmp/srd app/data/srd_classes.json
  python3 -I app/tools/srd_classes.py --tidy app/data/srd_classes.json    only tidies the file's texts again
  python3 -I app/tools/srd_classes.py --needs /tmp/srd app/data/srd_classes.json    only what each feat needs, in place
Shape: {"2014"|"2024": {"classes": {"Warlock": {"die": 8, "caster": "full"|"half"|"pact"|"",
  "levels": [null, {prof, features: [{name, text}], slots: [9], cantrips, known|prepared,
  extra: {label: value}}, ...], "subclasses": {"Fiend": {"3": [{name, text}]}}}},
  "feats": [{name, type, text, asi: {from: [abilities] | "any", max: 20|30} | null, min_level,
    prereq: "STR or DEX 13", needs: {scores: {strength: 13, dexterity: 13} (one of them), feature:
    "Fighting Style"}, again: true (it may be taken more than once)}]}}  (the last two only when there are any)"""
import json, re, sys

SRC, OUT = sys.argv[-2], sys.argv[-1]

# Words the source lost or misspelt, by the SRD 5.2.1's own (Duet, 2026-12-29).
FIXES = [
    ("Fog Cloud, Hold Person\n5 / Sleet Storm", "Fog Cloud, Hold Person, Ray of Frost\n5 / Sleet Storm"),
    ("3 / Misty Step\n5 / Lightning Bolt", "3 / Misty Step, Shocking Grasp, Sleep\n5 / Lightning Bolt"),
    ("cantrip of your choice.\nanother Wizard cantrip", "cantrip of your choice.\nWhen you reach Wizard levels 4 and 10, you learn another Wizard cantrip"),
    ("Shielf of Faith", "Shield of Faith"),
]

def tidy(x):
    """The texts as the app shows them: no ** marks (it has no bold there), and the words the PDF's
    lines broke in two whole again ("Blud- geoning")."""
    if isinstance(x, dict):
        return {k: tidy(v) for k, v in x.items()}
    if isinstance(x, list):
        return [tidy(v) for v in x]
    if not isinstance(x, str):
        return x
    x = x.replace("**", "").replace("at a time- the", "at a time—the")
    for a, b in FIXES:
        x = x.replace(a, b)
    x = re.sub(r"\b(\d+(?:st|nd|rd|th)|two)- (level|handed)\b", r"\1-\2", x)
    return re.sub(r"\b([A-Za-z]+)- ([a-z]+)\b", r"\1\2", x)

def write(data):
    with open(OUT, "w") as fh:
        json.dump(data, fh, ensure_ascii=False, separators=(",", ":"))

FULL = {"STR": "strength", "DEX": "dexterity", "CON": "constitution", "INT": "intelligence", "WIS": "wisdom", "CHA": "charisma"}

def needs_of(f):
    """What a feat asks for beside its level: 2014 a list of scores, 2024 {minimum_level, feature_named} with
    scores to choose from beside it (Duet's night list, 2026-12-23: 2024's were read as nothing)."""
    pre = f.get("prerequisites")
    asked = pre if isinstance(pre, list) else (((f.get("prerequisite_options") or {}).get("from") or {}).get("options") or [])
    scores = [(p["ability_score"]["name"], int(p["minimum_score"])) for p in asked if p.get("ability_score")]
    feature = pre.get("feature_named", "") if isinstance(pre, dict) else ""
    out = {"prereq": ""}
    if scores:
        out["prereq"] = "%s %d" % (" or ".join(n for n, _ in scores), scores[0][1])
        out["needs"] = {"scores": {FULL[n]: v for n, v in scores}}
    if feature:
        out["prereq"] = ", ".join(x for x in (out["prereq"], "the %s feature" % feature) if x)
        out.setdefault("needs", {})["feature"] = feature
    if f.get("repeatable"):
        out["again"] = True
    return out

if len(sys.argv) > 3 and sys.argv[1] == "--needs":
    was = json.load(open(OUT))
    for y in was:
        src = {f["name"]: f for f in json.load(open(f"{SRC}/{y}-Feats.json"))}
        for f in was[y]["feats"]:
            for k in ("needs", "again"):
                f.pop(k, None)
            f.update(needs_of(src[f["name"]]))
    write(was)
    sys.exit()

if SRC == "--tidy":
    write(tidy(json.load(open(OUT))))
    sys.exit()
CASTER = {"bard": "full", "cleric": "full", "druid": "full", "sorcerer": "full", "wizard": "full",
          "paladin": "half", "ranger": "half", "warlock": "pact"}
# What each class's own numbers are called, and how a value reads ("" leaves it out).
LABEL = {
    "rage_count": "Rages", "rage_damage_bonus": "Rage damage", "brutal_critical_dice": "Brutal Critical dice",
    "bardic_inspiration_die": "Bardic Inspiration die", "song_of_rest_die": "Song of Rest die",
    "channel_divinity_charges": "Channel Divinity uses", "destroy_undead_cr": "Destroy Undead (CR)",
    "wild_shape_max_cr": "Wild Shape (highest CR)", "wild_shape_swim": "Wild Shape: swimming beasts",
    "wild_shape_fly": "Wild Shape: flying beasts", "wild_shape_uses": "Wild Shape uses",
    "action_surges": "Action Surge uses", "indomitable_uses": "Indomitable uses", "extra_attacks": "Extra attacks",
    "second_wind_uses": "Second Wind uses", "weapon_mastery": "Weapon Mastery weapons",
    "martial_arts": "Martial Arts die", "martial_arts_die": "Martial Arts die", "ki_points": "Ki points",
    "focus_points": "Focus points", "unarmored_movement": "Unarmored Movement", "unarmored_movement_bonus": "Unarmored Movement",
    "aura_range": "Aura range", "favored_enemies": "Favored enemies", "favored_terrain": "Favored terrain",
    "sneak_attack": "Sneak Attack", "sorcery_points": "Sorcery points", "metamagic_known": "Metamagic options",
    "invocations_known": "Eldritch Invocations", "eldritch_invocations": "Eldritch Invocations",
    "mystic_arcanum_level_6": "Mystic Arcanum (a level 6 spell)", "mystic_arcanum_level_7": "Mystic Arcanum (a level 7 spell)",
    "mystic_arcanum_level_8": "Mystic Arcanum (a level 8 spell)", "mystic_arcanum_level_9": "Mystic Arcanum (a level 9 spell)",
    "arcane_recovery_levels": "Arcane Recovery (slot levels)",
}
FEET = {"unarmored_movement", "unarmored_movement_bonus", "aura_range"}
DIE = {"bardic_inspiration_die", "song_of_rest_die", "martial_arts_die"}
PLUS = {"rage_damage_bonus"}
CR = {0.25: "1/4", 0.5: "1/2"}

# Where 5e-bits' copy differs from the SRD's own table (checked against D&D Beyond, 2026-12-12: a
# 2014 Warlock 4 knows 2 invocations; 5e-bits says 3 at levels 4 and 6). SRD 5.1's Warlock table.
# SRD 5.2's own tables (Antigravity's read, 2026-12-13): the 2024 Druid's cantrips go up at 4 and 10
# only (5e-bits has 4 at 7 and 5 at 16); the 2024 Wizard prepares 18, 19, 21… from level 14 (5e-bits
# copied the Cleric's column; core/play.gd PREP_2024 has the same numbers).
# SRD 5.1 again (2026-12-22): the Sorcerer's fourth Metamagic option comes at 17, not 16; and the
# challenge ratings under 1, which were written as 0 (Beast Shapes: 1/4 at 2, 1/2 at 4, 1 at 8;
# Destroy Undead: 1/2 at 5).
FIX = {("2014", "warlock", "invocations_known"): {2: 2, 3: 2, 4: 2, 5: 3, 6: 3, 7: 4, 8: 4, 9: 5, 10: 5, 11: 5, 12: 6,
                                                  13: 6, 14: 6, 15: 7, 16: 7, 17: 7, 18: 8, 19: 8, 20: 8},
       ("2014", "sorcerer", "metamagic_known"): {16: 3},
       ("2014", "druid", "wild_shape_max_cr"): {n: 0.25 if n < 4 else (0.5 if n < 8 else 1) for n in range(2, 21)},
       ("2014", "cleric", "destroy_undead_cr"): {n: 0.5 for n in (5, 6, 7)},
       ("2024", "druid", "cantrips_known"): {n: 2 if n < 4 else (3 if n < 10 else 4) for n in range(1, 21)},
       ("2024", "wizard", "prepared_spells"): {14: 18, 15: 19, 16: 21, 17: 22, 18: 23, 19: 24, 20: 25}}

def value(k, v):
    if isinstance(v, bool):
        return "yes" if v else ""
    if isinstance(v, dict) and "dice_count" in v:
        return "%dd%d" % (v["dice_count"], v["dice_value"])
    if not isinstance(v, (int, float)) or v == 0:
        return ""
    if v in CR:
        return CR[v]
    v = int(v)
    if k.startswith("mystic_arcanum"):
        return "yes"
    if k in FEET:
        return "+%d ft." % v if k.startswith("unarmored") else "%d ft." % v
    if k in DIE:
        return "d%d" % v
    if k in PLUS:
        return "+%d" % v
    return str(v)

def text_of(f):
    t = f.get("description")
    if t is None:
        t = "\n\n".join(f.get("desc", []))
    t = str(t or "").strip()
    # A choice in the free rules (a Fighting Style, say): its options' names.
    opts = (((f.get("feature_specific") or {}).get("subfeature_options") or {}).get("from") or {}).get("options") or []
    names = [o.get("item", {}).get("name", "") for o in opts if isinstance(o, dict)]
    names = [re.sub(r"^[^:]*:\s*", "", n) for n in names if n]
    if names:
        t += "\n\nIn the free rules: " + ", ".join(names) + "."
    return t

# The source says "one ability score of your choice" for every Epic Boon; SRD 5.2.1's own PDF (page 88)
# names the scores for two of them (read 2026-12-24).
BOON = "Increase one ability score of your choice by 1, to a maximum of 30."
FEAT_FIX = {"Boon of Irresistible Offense": (BOON, "Increase your Strength or Dexterity score by 1, to a maximum of 30."),
            "Boon of Spell Recall": (BOON, "Increase your Intelligence, Wisdom, or Charisma score by 1, to a maximum of 30.")}

def feat_asi(text):
    m = re.search(r"Increase your (\w+)(?:,? (?:or )?(\w+))?(?:,? or (\w+))? score by 1(?:, to a maximum of (\d+))?", text)
    if m:
        ab = [x.lower() for x in m.groups()[:3] if x]
        return {"from": ab, "max": int(m.group(4) or 20)}
    m = re.search(r"Increase one ability score of your choice by 1(?:, to a maximum of (\d+))?", text)
    if m:
        return {"from": "any", "max": int(m.group(1) or 20)}
    return None

def build(y):
    classes = json.load(open(f"{SRC}/{y}-Classes.json"))
    levels = json.load(open(f"{SRC}/{y}-Levels.json"))
    feats = {f["index"]: f for f in json.load(open(f"{SRC}/{y}-Features.json"))}
    out = {}
    for c in classes:
        out[c["name"]] = {"die": c["hit_die"], "caster": CASTER.get(c["index"], ""), "levels": [None] * 21, "subclasses": {}}
    by_index = {c["index"]: c["name"] for c in classes}
    for l in levels:
        cname = by_index[l["class"]["index"]]
        n = int(l["level"])
        fs = []
        for f in l.get("features", []):
            full = feats.get(f["index"], {})
            fs.append({"name": full.get("name", f.get("name", "")), "text": text_of(full)})
        if l.get("subclass"):
            out[cname]["subclasses"].setdefault(l["subclass"]["name"], {})[str(n)] = fs
            continue
        e = {"prof": int(l.get("prof_bonus", 2)), "features": fs}
        sc = l.get("spellcasting") or {}
        if sc:
            e["slots"] = [int(sc.get("spell_slots_level_%d" % i, 0) or 0) for i in range(1, 10)]
            ci = l["class"]["index"]
            if sc.get("cantrips_known"):
                e["cantrips"] = int(FIX.get((y, ci, "cantrips_known"), {}).get(n, sc["cantrips_known"]))
            if sc.get("spells_known"):
                e["known"] = int(sc["spells_known"])
            if sc.get("prepared_spells"):
                e["prepared"] = int(FIX.get((y, ci, "prepared_spells"), {}).get(n, sc["prepared_spells"]))
        extra = {}
        for k, v in (l.get("class_specific") or {}).items():
            v = FIX.get((y, l["class"]["index"], k), {}).get(n, v)
            if k in LABEL:
                s = value(k, v)
                if s:
                    extra[LABEL[k]] = s
        e["extra"] = extra
        out[cname]["levels"][n] = e
    feat_list = []
    for f in json.load(open(f"{SRC}/{y}-Feats.json")):
        t = str(f.get("description") or "\n\n".join(f.get("desc", []))).strip()
        t = t.replace(*FEAT_FIX.get(f["name"], ("", "")))
        pre = f.get("prerequisites")
        lvl = pre.get("minimum_level", 0) if isinstance(pre, dict) else 0
        feat_list.append({"name": f["name"], "type": f.get("type", "general"), "text": t, "asi": feat_asi(t),
                          "min_level": int(lvl or 0), **needs_of(f)})
    return {"classes": out, "feats": feat_list}

data = tidy({"2014": build("2014"), "2024": build("2024")})
write(data)
for y in data:
    cl = data[y]["classes"]
    gaps = [(n, i) for n, c in cl.items() for i in range(1, 21) if c["levels"][i] is None]
    print(y, len(cl), "classes;", len(data[y]["feats"]), "feats; missing levels:", gaps)
