#!/usr/bin/env python3
"""Builds app/data/srd_magic_items.json: every magic item of the free rules, for the Gear tab's
"Add an item" suggestions (core/srd_items.gd), the item's text on the sheet and the agent's srd_items.
Source: Open5e's API (https://api.open5e.com), documents srd-2014 (System Reference Document 5.1) and
srd-2024 (System Reference Document 5.2), by Wizards of the Coast LLC, CC-BY-4.0. Only the SRD.
  python3 -I app/tools/srd_magic_items.py fetch /tmp/srd          # raw-items-srd-2014.json (magic), raw-gear-… (gear)
  python3 -I app/tools/srd_magic_items.py build /tmp/srd app/data/srd_magic_items.json
Out: {"_source", "2014": [item], "2024": [item], "texts": {id: text}}. Each item: name ("Longsword, +1"
as D&D Beyond names them), type (Wand, Wondrous Item, Weapon…), rarity, attune (true, or who may:
"by a wizard"), weight (lb; 0 when the rules give none: the app then takes the base item's), charges,
reset (the words on getting them back: "regains 1d6 + 1 expended charges daily at dawn"), base (the
weapon or armour it's made from, a name in srd_items.gd's WEAPONS or ARMOR), mods [[type, subType,
value]] (what it changes on the sheet, as D&D Beyond's modifiers: a weapon's +1 is ["bonus", "magic",
1]), text (an id in texts: the variants of one item share their text). Only what's set is written."""
import json, os, re, sys, urllib.request

DOCS = {"srd-2014": "2014", "srd-2024": "2024"}
HERE = os.path.dirname(os.path.abspath(__file__))
ABIL = ["Strength", "Dexterity", "Constitution", "Intelligence", "Wisdom", "Charisma"]
# The 2014 belts give "a score granted by the belt" (a table): by the giant in the name.
GIANT = {"hill": 21, "stone": 23, "frost": 23, "fire": 25, "cloud": 27, "storm": 29}
# SRD 5.2 gives these no weapon or armour, and their text doesn't name one.
BASE = {"Dwarven Thrower": "Warhammer", "Sun Blade": "Longsword", "Armor of Invulnerability": "Plate Armor"}


def fetch(folder):
    os.makedirs(folder, exist_ok=True)
    for doc in DOCS:
        get(folder, "magicitems", doc, "raw-items-%s.json" % doc)
        get(folder, "items", doc, "raw-gear-%s.json" % doc)


def get(folder, ep, doc, file):
    url = "https://api.open5e.com/v2/%s/?document__key=%s&limit=200" % (ep, doc)
    out = []
    while url:
        req = urllib.request.Request(url, headers={"User-Agent": "CharacterCompanion-tools/1 (SRD magic items)", "Accept": "application/json"})
        with urllib.request.urlopen(req, timeout=60) as r:
            d = json.load(r)
        out += d["results"]
        url = d.get("next")
    json.dump(out, open(os.path.join(folder, file), "w"))
    print(ep, doc, len(out))


def app_names(const):
    src = open(os.path.join(HERE, "..", "core", "srd_items.gd")).read()
    block = src.split("const %s := [" % const)[1].split("\n]\n")[0]
    return re.findall(r'^\s*\["([^"]+)"', block, re.M)


def words(n):
    n = n.lower().replace("-", " ").replace(",", " ")
    return " ".join(sorted(w for w in n.split() if w != "armor"))


WEAPONS = {words(n): n for n in app_names("WEAPONS")}
ARMOR = {words(n): n for n in app_names("ARMOR")}


def tidy_part(p):
    """'Crossbow-Hand' -> 'Hand Crossbow', 'Chain-Mail' -> 'Chain Mail'."""
    m = re.match(r"^Crossbow-(\w+)$", p)
    if m:
        return "%s Crossbow" % m.group(1)
    return p.replace("-", " ")


def tidy_name(n):
    m = re.match(r"^(.*?) (?:\(\+(\d)\)|\+(\d))$", n)
    if m:
        return "%s, +%s" % (tidy_part(m.group(1)), m.group(2) or m.group(3))
    m = re.match(r"^(.*) \((.*)\)$", n)
    if m:
        return "%s (%s)" % (m.group(1), tidy_part(m.group(2)))
    return n


# A magic item's weight when the rules give none: what such a thing weighs (a cloak 1 lb, a wand 1 lb,
# a staff 4 lb, as the plain gear of its kind), else 0.
KIND_LB = {"Potion": 0.5, "Wand": 1, "Rod": 2, "Staff": 4}
WORD_LB = [(r"\b(?:cloak|cape|mantle|boots|slippers|gloves|gauntlets|bracers|belt|amulet|necklace|periapt|medallion|scarab|brooch|"
            r"headband|helm|hat|goggles|eyes|lantern|horn|pipes|figurine|stone|gem|deck|bead|feather|ioun|talisman|censer|bowl|brazier)\b", 1),
           (r"\b(?:robe|vestments|carpet|rope|net)\b", 3), (r"\b(?:manual|tome|book|libram)\b", 5)]


# SRD 5.1's "Armor, +1, +2, or +3", "Shield, +1, +2, or +3" and "Ammunition, +1, +2, or +3", which Open5e's
# 2014 list hasn't got: one for each armour and bonus, in the shape of Open5e's items.
PLUS_TEXT = {
    "armor": "You have a bonus to AC while wearing this armor. The bonus is determined by its rarity.",
    "shield": "While holding this shield, you have a bonus to AC determined by the shield's rarity. This bonus is in addition to the shield's normal bonus to AC.",
    "ammo": "You have a bonus to attack and damage rolls made with this piece of magic ammunition. The bonus is determined by the rarity of the ammunition. Once it hits a target, the ammunition is no longer magical.",
}
PLUS_RARITY = {"armor": ["Rare", "Very Rare", "Legendary"], "shield": ["Uncommon", "Rare", "Very Rare"], "ammo": ["Uncommon", "Rare", "Very Rare"]}


def plus_items_2014(names):
    out = []
    for n in app_names("ARMOR"):
        kind = "shield" if n == "Shield" else "armor"
        for i in (1, 2, 3):
            name = "%s (+%d)" % (n, i)
            if name not in names:
                out.append({"name": name, "desc": PLUS_TEXT[kind], "category": {"name": "Shield" if kind == "shield" else "Armor"},
                            "rarity": {"name": PLUS_RARITY[kind][i - 1]}, "armor": {"name": n}, "requires_attunement": False})
    for i in (1, 2, 3):
        out.append({"name": "Ammunition (+%d)" % i, "desc": PLUS_TEXT["ammo"], "category": {"name": "Ammunition"},
                    "rarity": {"name": PLUS_RARITY["ammo"][i - 1]}, "requires_attunement": False})
    return out


def guess_lb(n, kind):
    if kind in KIND_LB:
        return KIND_LB[kind]
    if kind == "Wondrous Item":
        for pat, lb in WORD_LB:
            if re.search(pat, n.lower()):
                return lb
    return 0


def base_by_name(n, d, kind):
    """No weapon or armour in the data ("Dagger of Venom", "Glamoured Studded Leather"): the longest
    of ours whose words are all in the name, else one the text names ("… a magic warhammer")."""
    have = set(n.lower().replace("-", " ").replace(",", " ").replace("(", " ").replace(")", " ").split())
    table = ARMOR if kind in ("Armor", "Shield") else WEAPONS
    if n in BASE:
        return BASE[n], "armor" if table is ARMOR else "weapon"
    best = ""
    for k, v in table.items():
        if k and set(k.split()) <= have and len(k) > len(words(best)):
            best = v
    if not best:
        for k, v in table.items():
            if re.search(r"\b(?:magic|this) %s\b" % re.escape(v.lower()), d.lower()) and len(v) > len(best):
                best = v
    return best, ("armor" if table is ARMOR else "weapon") if best else ""


def text_of(d):
    d = d.replace("\r\n", "\n").replace("\r", "\n")
    if "\n" not in d:  # SRD 5.2's from Open5e: one paragraph, its headings inside ("… on a 1. Regaining Charges. The wand …")
        d = re.sub(r"(?<=[.!?]) ((?:[A-Z][a-z'’]+ ?){1,4}\.)(?= [A-Z])", r"\n\n\1", d)
    out = []
    for line in d.split("\n"):
        s = line.strip()
        if s.startswith("|"):
            cells = [c.strip() for c in s.strip("|").split("|")]
            if all(re.match(r"^:?-+:?$", c) for c in cells if c):
                continue
            s = " · ".join(c for c in cells if c)
        out.append(s)
    t = "\n".join(out)
    t = re.sub(r"\*\*([^*]+)\*\*", r"\1", t)
    t = re.sub(r"(?<![\w*])\*([^*\n]+)\*(?![\w*])", r"\1", t)
    t = re.sub(r"(?<![\w_])_([^_\n]+)_(?![\w_])", r"\1", t)
    t = re.sub(r"\n{3,}", "\n\n", t)
    return t.strip()


def mods_of(name, kind, d, base_kind, plus, is_weapon):
    """What the item changes on the sheet: only the plain, always-on bonuses."""
    out = []
    if plus:
        if base_kind == "weapon":
            return [["bonus", "magic", plus]]
        if base_kind == "armor":
            return [["bonus", "armor-class", plus]]
        if re.search(r"spell attack rolls", d):
            out.append(["bonus", "spell-attacks", plus])
        if re.search(r"saving throw DCs|spell save DC", d):
            out.append(["bonus", "spell-save-dc", plus])
        return out
    if kind in ("Potion", "Scroll"):
        return []
    m = re.search(r"\+(\d) bonus to attack (?:rolls )?and damage rolls made with (?:this (?:magic )?weapon|it)\b", d)
    if m and base_kind == "weapon":
        out.append(["bonus", "magic", int(m.group(1))])
    if not is_weapon:  # a weapon's "+2 bonus to AC" (Defender) is a choice, not always on
        for m in re.finditer(r"\+(\d) bonus to ((?:AC|Armor Class|saving throws|spell attack rolls)(?:,? (?:and )?(?:AC|Armor Class|saving throws|spell attack rolls))*)([^.]*)", d):
            rest = m.group(3)
            if re.match(r"^\s*(?:against|if|when|while (?:you're )?(?:not|wearing no))", rest):
                continue
            n = int(m.group(1))
            what = m.group(2)
            if "AC" in what or "Armor Class" in what:
                out.append(["bonus", "armor-class", n])
            if "saving throws" in what:
                out.append(["bonus", "saving-throws", n])
            if "spell attack rolls" in what:
                out.append(["bonus", "spell-attacks", n])
    for a in ABIL:
        m = re.search(r"%s (?:score )?is (\d+) while" % a, d)
        if m:
            out.append(["set", "%s-score" % a.lower(), int(m.group(1))])
        if re.search(r"%s (?:score )?changes to a score granted by the belt" % a, d):
            g = next((v for k, v in GIANT.items() if k in name.lower()), 0)
            if g:
                out.append(["set", "%s-score" % a.lower(), g])
        m = re.search(r"%s (?:score )?increases by (\d), to a maximum of 20" % a, d)
        if m:
            out.append(["bonus", "%s-score" % a.lower(), int(m.group(1))])
    seen = set()
    return [x for x in out if not (tuple(x) in seen or seen.add(tuple(x)))]


def build(folder, dest):
    texts, text_ids = {}, {}
    out = {"_source": "System Reference Document 5.1 (2014 rules) and 5.2 (2024 rules) by Wizards of the Coast LLC, CC-BY-4.0 (https://creativecommons.org/licenses/by/4.0/). Data from Open5e (https://open5e.com)."}
    for doc, year in DOCS.items():
        raw = json.load(open(os.path.join(folder, "raw-items-%s.json" % doc)))
        names = {m["name"] for m in raw}
        if year == "2014":
            raw += plus_items_2014(names)
        gear = os.path.join(folder, "raw-gear-%s.json" % doc)
        for g in json.load(open(gear)) if os.path.exists(gear) else []:
            cat = (g.get("category") or {}).get("name")
            if g["name"] not in names and ((cat == "Scroll" and g["name"].startswith("Spell Scroll")) or (cat == "Potion" and g["name"].startswith("Potion of"))):
                raw.append(g)
                names.add(g["name"])
        items = []
        for m in raw:
            n = m["name"]
            # "Defender" and "Defender (Longsword)" …: only the ones made from a weapon (they can attack).
            if any(x.startswith(n + " (") for x in names):
                continue
            kind = (m.get("category") or {}).get("name") or "Wondrous Item"
            d = m.get("desc") or ""
            base, base_kind = "", ""
            if m.get("weapon"):
                base = WEAPONS.get(words(m["weapon"]["name"]), "")
                base_kind = "weapon" if base else ""
            elif m.get("armor"):
                base = ARMOR.get(words(m["armor"]["name"]), "")
                base_kind = "armor" if base else ""
            if not base and kind == "Staff" and re.search(r"attack (?:rolls )?and damage rolls made with it", d):
                base, base_kind = "Quarterstaff", "weapon"  # a magic staff can be wielded as a quarterstaff
            if not base and kind in ("Weapon", "Armor", "Shield"):
                base, base_kind = base_by_name(n, d, kind)
            pm = re.search(r"(?:\(\+(\d)\)| \+(\d))$", n)
            plus = int(pm.group(1) or pm.group(2)) if pm else 0
            e = {"name": tidy_name(n), "type": kind, "rarity": ((m.get("rarity") or {}).get("name") or "").lower()}
            if m.get("requires_attunement"):
                e["attune"] = (m.get("attunement_detail") or "").strip() or True
            w = float(m.get("weight") or 0)
            if w <= 0 and "weighs an ounce" in d:  # a Bead of Force
                w = 0.06
            if w <= 0:
                wm = re.search(r"weighs (\d+(?:\.\d+)?) pounds", d)
                w = float(wm.group(1)) if wm else 0
            if w <= 0 and not m.get("weapon") and not m.get("armor"):
                w = guess_lb(n, kind)
            if w > 0:
                e["weight"] = int(w) if w == int(w) else w
            cm = re.search(r"\bhas (\d+) charges", d)
            if cm:
                e["charges"] = int(cm.group(1))
                rm = re.search(r"\b(regains [^.]*?(?:dawn|dusk|rest|midnight)[^.]*)\.", d)
                if rm:
                    e["reset"] = rm.group(1)
            if base:
                e["base"] = base
            mods = mods_of(n, kind, d, base_kind, plus, bool(m.get("weapon")))
            if mods:
                e["mods"] = mods
            t = text_of(d)
            if t not in text_ids:
                text_ids[t] = str(len(text_ids))
                texts[text_ids[t]] = t
            e["text"] = text_ids[t]
            items.append(e)
        items.sort(key=lambda e: e["name"].lower())
        out[year] = items
        print(year, len(items), "items,", sum(1 for e in items if "mods" in e), "with bonuses,", sum(1 for e in items if "charges" in e), "with charges")
    out["texts"] = texts
    json.dump(out, open(dest, "w"), ensure_ascii=False, separators=(",", ":"))
    print(dest, os.path.getsize(dest), "bytes,", len(texts), "texts")


if __name__ == "__main__":
    if len(sys.argv) >= 3 and sys.argv[1] == "fetch":
        fetch(sys.argv[2])
    elif len(sys.argv) >= 4 and sys.argv[1] == "build":
        build(sys.argv[2], sys.argv[3])
    else:
        print(__doc__)
