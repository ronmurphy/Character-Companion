# Equipment from the System Reference Document 5.1 for the Gear tab's "Add an item"
# suggestions: name, weight, cost, and what the Sheet needs (weapon damage, armour AC).
# This work includes material taken from the System Reference Document 5.1 ("SRD 5.1") by
# Wizards of the Coast LLC, available at https://dnd.wizards.com/resources/systems-reference-document.
# The SRD 5.1 is licensed under the Creative Commons Attribution 4.0 International License,
# https://creativecommons.org/licenses/by/4.0/legalcode.
extends RefCounted

# [name, category ("simple"/"martial"), "melee"/"ranged", damage, type, lb, cost, properties, versatile, range, long range]
const WEAPONS := [
	["Club", "simple", "melee", "1d4", "Bludgeoning", 2, "1 sp", ["Light"], "", 0, 0],
	["Dagger", "simple", "melee", "1d4", "Piercing", 1, "2 gp", ["Finesse", "Light", "Thrown"], "", 20, 60],
	["Greatclub", "simple", "melee", "1d8", "Bludgeoning", 10, "2 sp", ["Two-Handed"], "", 0, 0],
	["Handaxe", "simple", "melee", "1d6", "Slashing", 2, "5 gp", ["Light", "Thrown"], "", 20, 60],
	["Javelin", "simple", "melee", "1d6", "Piercing", 2, "5 sp", ["Thrown"], "", 30, 120],
	["Light Hammer", "simple", "melee", "1d4", "Bludgeoning", 2, "2 gp", ["Light", "Thrown"], "", 20, 60],
	["Mace", "simple", "melee", "1d6", "Bludgeoning", 4, "5 gp", [], "", 0, 0],
	["Quarterstaff", "simple", "melee", "1d6", "Bludgeoning", 4, "2 sp", ["Versatile"], "1d8", 0, 0],
	["Sickle", "simple", "melee", "1d4", "Slashing", 2, "1 gp", ["Light"], "", 0, 0],
	["Spear", "simple", "melee", "1d6", "Piercing", 3, "1 gp", ["Thrown", "Versatile"], "1d8", 20, 60],
	["Light Crossbow", "simple", "ranged", "1d8", "Piercing", 5, "25 gp", ["Ammunition", "Loading", "Two-Handed"], "", 80, 320],
	["Dart", "simple", "ranged", "1d4", "Piercing", 0.25, "5 cp", ["Finesse", "Thrown"], "", 20, 60],
	["Shortbow", "simple", "ranged", "1d6", "Piercing", 2, "25 gp", ["Ammunition", "Two-Handed"], "", 80, 320],
	["Sling", "simple", "ranged", "1d4", "Bludgeoning", 0, "1 sp", ["Ammunition"], "", 30, 120],
	["Battleaxe", "martial", "melee", "1d8", "Slashing", 4, "10 gp", ["Versatile"], "1d10", 0, 0],
	["Flail", "martial", "melee", "1d8", "Bludgeoning", 2, "10 gp", [], "", 0, 0],
	["Glaive", "martial", "melee", "1d10", "Slashing", 6, "20 gp", ["Heavy", "Reach", "Two-Handed"], "", 0, 0],
	["Greataxe", "martial", "melee", "1d12", "Slashing", 7, "30 gp", ["Heavy", "Two-Handed"], "", 0, 0],
	["Greatsword", "martial", "melee", "2d6", "Slashing", 6, "50 gp", ["Heavy", "Two-Handed"], "", 0, 0],
	["Halberd", "martial", "melee", "1d10", "Slashing", 6, "20 gp", ["Heavy", "Reach", "Two-Handed"], "", 0, 0],
	["Lance", "martial", "melee", "1d12", "Piercing", 6, "10 gp", ["Reach", "Special"], "", 0, 0],
	["Longsword", "martial", "melee", "1d8", "Slashing", 3, "15 gp", ["Versatile"], "1d10", 0, 0],
	["Maul", "martial", "melee", "2d6", "Bludgeoning", 10, "10 gp", ["Heavy", "Two-Handed"], "", 0, 0],
	["Morningstar", "martial", "melee", "1d8", "Piercing", 4, "15 gp", [], "", 0, 0],
	["Pike", "martial", "melee", "1d10", "Piercing", 18, "5 gp", ["Heavy", "Reach", "Two-Handed"], "", 0, 0],
	["Rapier", "martial", "melee", "1d8", "Piercing", 2, "25 gp", ["Finesse"], "", 0, 0],
	["Scimitar", "martial", "melee", "1d6", "Slashing", 3, "25 gp", ["Finesse", "Light"], "", 0, 0],
	["Shortsword", "martial", "melee", "1d6", "Piercing", 2, "10 gp", ["Finesse", "Light"], "", 0, 0],
	["Trident", "martial", "melee", "1d6", "Piercing", 4, "5 gp", ["Thrown", "Versatile"], "1d8", 20, 60],
	["War Pick", "martial", "melee", "1d8", "Piercing", 2, "5 gp", [], "", 0, 0],
	["Warhammer", "martial", "melee", "1d8", "Bludgeoning", 2, "15 gp", ["Versatile"], "1d10", 0, 0],
	["Whip", "martial", "melee", "1d4", "Slashing", 3, "2 gp", ["Finesse", "Reach"], "", 0, 0],
	["Blowgun", "martial", "ranged", "1", "Piercing", 1, "10 gp", ["Ammunition", "Loading"], "", 25, 100],
	["Hand Crossbow", "martial", "ranged", "1d6", "Piercing", 3, "75 gp", ["Ammunition", "Light", "Loading"], "", 30, 120],
	["Heavy Crossbow", "martial", "ranged", "1d10", "Piercing", 18, "50 gp", ["Ammunition", "Heavy", "Loading", "Two-Handed"], "", 100, 400],
	["Longbow", "martial", "ranged", "1d8", "Piercing", 2, "50 gp", ["Ammunition", "Heavy", "Two-Handed"], "", 150, 600],
]

# [name, type, AC (shield: bonus), lb, cost, Strength needed, stealth disadvantage]
const ARMOR := [
	["Padded Armor", "light", 11, 8, "5 gp", 0, true],
	["Leather Armor", "light", 11, 10, "10 gp", 0, false],
	["Studded Leather Armor", "light", 12, 13, "45 gp", 0, false],
	["Hide Armor", "medium", 12, 12, "10 gp", 0, false],
	["Chain Shirt", "medium", 13, 20, "50 gp", 0, false],
	["Scale Mail", "medium", 14, 45, "50 gp", 0, true],
	["Breastplate", "medium", 14, 20, "400 gp", 0, false],
	["Half Plate Armor", "medium", 15, 40, "750 gp", 0, true],
	["Ring Mail", "heavy", 14, 40, "30 gp", 0, true],
	["Chain Mail", "heavy", 16, 55, "75 gp", 13, true],
	["Splint Armor", "heavy", 17, 60, "200 gp", 15, true],
	["Plate Armor", "heavy", 18, 65, "1,500 gp", 15, true],
	["Shield", "shield", 2, 6, "10 gp", 0, false],
]

# [name, lb, cost, note]; a container's note starts "holds".
const GEAR := [
	["Abacus", 2, "2 gp", ""], ["Acid (vial)", 1, "25 gp", ""], ["Alchemist's Fire (flask)", 1, "50 gp", ""],
	["Arrows (20)", 1, "1 gp", "ammunition"], ["Blowgun Needles (50)", 1, "1 gp", "ammunition"],
	["Crossbow Bolts (20)", 1.5, "1 gp", "ammunition"], ["Sling Bullets (20)", 1.5, "4 cp", "ammunition"],
	["Antitoxin (vial)", 0, "50 gp", ""], ["Backpack", 5, "2 gp", "holds 1 cubic foot / 30 lb"],
	["Ball Bearings (bag of 1,000)", 2, "1 gp", ""], ["Barrel", 70, "2 gp", "holds 40 gallons"], ["Basket", 2, "4 sp", "holds 2 cubic feet / 40 lb"],
	["Bedroll", 7, "1 gp", ""], ["Bell", 0, "1 gp", ""], ["Blanket", 3, "5 sp", ""], ["Block and Tackle", 5, "1 gp", ""],
	["Book", 5, "25 gp", ""], ["Bottle, glass", 2, "2 gp", ""], ["Bucket", 2, "5 cp", ""], ["Caltrops (bag of 20)", 2, "1 gp", ""],
	["Candle", 0, "1 cp", ""], ["Case, crossbow bolt", 1, "1 gp", "holds 20 bolts"], ["Case, map or scroll", 1, "1 gp", "holds 10 sheets"],
	["Chain (10 feet)", 10, "5 gp", ""], ["Chalk (1 piece)", 0, "1 cp", ""], ["Chest", 25, "5 gp", "holds 12 cubic feet / 300 lb"],
	["Climber's Kit", 12, "25 gp", ""], ["Clothes, common", 3, "5 sp", ""], ["Clothes, costume", 4, "5 gp", ""],
	["Clothes, fine", 6, "15 gp", ""], ["Clothes, traveler's", 4, "2 gp", ""], ["Component Pouch", 2, "25 gp", ""],
	["Crowbar", 5, "2 gp", ""], ["Fishing Tackle", 4, "1 gp", ""], ["Flask or Tankard", 1, "2 cp", ""],
	["Grappling Hook", 4, "2 gp", ""], ["Hammer", 3, "1 gp", ""], ["Hammer, sledge", 10, "2 gp", ""], ["Healer's Kit", 3, "5 gp", "10 uses"],
	["Holy Water (flask)", 1, "25 gp", ""], ["Hourglass", 1, "25 gp", ""], ["Hunting Trap", 25, "5 gp", ""],
	["Ink (1 ounce bottle)", 0, "10 gp", ""], ["Ink Pen", 0, "2 cp", ""], ["Jug or Pitcher", 4, "2 cp", ""],
	["Ladder (10-foot)", 25, "1 sp", ""], ["Lamp", 1, "5 sp", ""], ["Lantern, bullseye", 2, "10 gp", ""],
	["Lantern, hooded", 2, "5 gp", ""], ["Lock", 1, "10 gp", ""], ["Magnifying Glass", 0, "100 gp", ""],
	["Manacles", 6, "2 gp", ""], ["Mess Kit", 1, "2 sp", ""], ["Mirror, steel", 0.5, "5 gp", ""], ["Oil (flask)", 1, "1 sp", ""],
	["Paper (one sheet)", 0, "2 sp", ""], ["Parchment (one sheet)", 0, "1 sp", ""], ["Perfume (vial)", 0, "5 gp", ""],
	["Pick, miner's", 10, "2 gp", ""], ["Piton", 0.25, "5 cp", ""], ["Poison, basic (vial)", 0, "100 gp", ""],
	["Pole (10-foot)", 7, "5 cp", ""], ["Pot, iron", 10, "2 gp", ""], ["Pouch", 1, "5 sp", "holds 1/5 cubic foot / 6 lb"],
	["Quiver", 1, "1 gp", "holds 20 arrows"], ["Ram, portable", 35, "4 gp", ""], ["Rations (1 day)", 2, "5 sp", ""],
	["Robes", 4, "1 gp", ""], ["Rope, hempen (50 feet)", 10, "1 gp", ""], ["Rope, silk (50 feet)", 5, "10 gp", ""],
	["Sack", 0.5, "1 cp", "holds 1 cubic foot / 30 lb"], ["Scale, merchant's", 3, "5 gp", ""], ["Sealing Wax", 0, "5 sp", ""],
	["Shovel", 5, "2 gp", ""], ["Signal Whistle", 0, "5 cp", ""], ["Signet Ring", 0, "5 gp", ""], ["Soap", 0, "2 cp", ""],
	["Spellbook", 3, "50 gp", ""], ["Spikes, iron (10)", 5, "1 gp", ""], ["Spyglass", 1, "1,000 gp", ""],
	["Tent, two-person", 20, "2 gp", ""], ["Tinderbox", 1, "5 sp", ""], ["Torch", 1, "1 cp", ""], ["Vial", 0, "1 gp", ""],
	["Waterskin", 5, "2 sp", "full"], ["Whetstone", 1, "1 cp", ""],
	["Crystal (arcane focus)", 1, "10 gp", ""], ["Orb (arcane focus)", 3, "20 gp", ""], ["Rod (arcane focus)", 2, "10 gp", ""],
	["Staff (arcane focus)", 4, "5 gp", ""], ["Wand (arcane focus)", 1, "10 gp", ""], ["Sprig of Mistletoe", 0, "1 gp", "druidic focus"],
	["Totem", 0, "1 gp", "druidic focus"], ["Wooden Staff", 4, "5 gp", "druidic focus"], ["Yew Wand", 1, "10 gp", "druidic focus"],
	["Amulet (holy symbol)", 1, "5 gp", ""], ["Emblem (holy symbol)", 0, "5 gp", ""], ["Reliquary (holy symbol)", 2, "5 gp", ""],
	["Thieves' Tools", 1, "25 gp", ""], ["Herbalism Kit", 3, "5 gp", ""], ["Disguise Kit", 3, "25 gp", ""], ["Forgery Kit", 5, "15 gp", ""],
	["Poisoner's Kit", 2, "50 gp", ""], ["Navigator's Tools", 2, "25 gp", ""], ["Smith's Tools", 8, "20 gp", ""],
	["Tinker's Tools", 10, "50 gp", ""], ["Lute", 2, "35 gp", ""], ["Flute", 1, "2 gp", ""], ["Drum", 3, "6 gp", ""],
	["Playing Card Set", 0, "5 sp", ""], ["Dice Set", 0, "1 sp", ""],
]

# [name, lb, rarity, attunement, charges, recharge text, contents weight (-1: not a container)]
# and, in BONUS, what an item changes on the sheet (as D&D Beyond's modifiers: type, subType, value).
const MAGIC := [
	["Bag of Holding", 15, "uncommon", false, 0, "", 0.0],
	["Handy Haversack", 5, "rare", false, 0, "", 0.0],
	["Potion of Healing", 0.5, "common", false, 0, "", -1.0],
	["Potion of Healing (Greater)", 0.5, "uncommon", false, 0, "", -1.0],
	["Potion of Healing (Superior)", 0.5, "rare", false, 0, "", -1.0],
	["Potion of Healing (Supreme)", 0.5, "very rare", false, 0, "", -1.0],
	["Potion of Climbing", 0.5, "common", false, 0, "", -1.0],
	["Cloak of Protection", 1, "uncommon", true, 0, "", -1.0],
	["Ring of Protection", 0, "rare", true, 0, "", -1.0],
	["Cloak of Elvenkind", 1, "uncommon", true, 0, "", -1.0],
	["Boots of Elvenkind", 1, "uncommon", false, 0, "", -1.0],
	["Bracers of Defense", 1, "rare", true, 0, "", -1.0],
	["Gauntlets of Ogre Power", 1, "uncommon", true, 0, "", -1.0],
	["Amulet of Health", 1, "rare", true, 0, "", -1.0],
	["Goggles of Night", 0, "uncommon", false, 0, "", -1.0],
	["Gloves of Thievery", 0, "uncommon", false, 0, "", -1.0],
	["Pearl of Power", 0, "uncommon", true, 1, "regains its use at dawn", -1.0],
	["Wand of Magic Missiles", 1, "uncommon", false, 7, "regains 1d6 + 1 expended charges daily at dawn", -1.0],
	["Wand of Web", 1, "uncommon", true, 7, "regains 1d6 + 1 expended charges daily at dawn", -1.0],
	["Wand of Secrets", 1, "uncommon", false, 3, "regains 1d3 expended charges daily at dawn", -1.0],
	["Rope of Climbing", 3, "uncommon", false, 0, "", -1.0],
	["Immovable Rod", 2, "uncommon", false, 0, "", -1.0],
	["Driftglobe", 1, "uncommon", false, 0, "", -1.0],
]

const BONUS := {
	"Cloak of Protection": [["bonus", "armor-class", 1], ["bonus", "saving-throws", 1]],
	"Ring of Protection": [["bonus", "armor-class", 1], ["bonus", "saving-throws", 1]],
	"Bracers of Defense": [["bonus", "unarmored-armor-class", 2]],
	"Gauntlets of Ogre Power": [["set", "strength-score", 19]],
	"Amulet of Health": [["set", "constitution-score", 19]],
	"Cloak of Elvenkind": [["advantage", "stealth", null]],
	"Boots of Elvenkind": [["advantage", "stealth", null]],
}

# Every entry as the fields Play.add_item takes, plus "line" (the suggestion's second line).
static func all() -> Array:
	var out := []
	for w in WEAPONS:
		var d := "%s %s" % [w[3], str(w[4]).to_lower()]
		if w[8] != "":
			d += " (%s two-handed)" % w[8]
		out.append({"name": w[0], "weight": float(w[5]), "type": "Weapon", "line": "%s weapon · %s · %s lb · %s" % [w[1], d, _lb(w[5]), w[6]],
			"weapon": {"category": w[1], "attack": w[2], "baseType": w[0], "damage": w[3], "damageType": w[4], "properties": w[7],
				"range": w[9] if w[9] > 0 else null, "longRange": w[10] if w[10] > 0 else null, "versatile": w[8] if w[8] != "" else null}})
	for a in ARMOR:
		var ac: String = ("+%d AC" % a[2]) if a[1] == "shield" else ("AC %d" % a[2])
		out.append({"name": a[0], "weight": float(a[3]), "type": "Armor", "line": "%s · %s · %s lb · %s" % ["shield" if a[1] == "shield" else a[1] + " armour", ac, _lb(a[3]), a[4]],
			"armor": {"type": a[1], "ac": a[2], "strength": a[5], "stealthDisadvantage": a[6]}})
	for g in GEAR:
		var box: bool = str(g[3]).begins_with("holds")
		var bits := ["%s lb" % _lb(g[1]), g[2]]
		if g[3] != "":
			bits.insert(0, g[3])
		out.append({"name": g[0], "weight": float(g[1]), "type": "Gear", "line": " · ".join(bits), "isContainer": box, "contentsWeight": 1.0})
	for m in MAGIC:
		var bits := ["magic (%s)" % m[2]]
		if m[3]:
			bits.append("attunement")
		if m[4] > 0:
			bits.append("%d charges" % m[4])
		bits.append("%s lb" % _lb(m[1]))
		var it := {"name": m[0], "weight": float(m[1]), "type": "Magic", "line": " · ".join(bits), "magic": true, "requiresAttunement": m[3],
			"charges": m[4], "resetText": m[5]}
		var mods := []
		for b in BONUS.get(m[0], []):
			mods.append({"type": b[0], "subType": b[1], "value": b[2], "requiresAttunement": m[3], "ability": null, "dice": null,
				"restriction": null, "source": m[0], "from": m[0]})
		if mods.size():
			it["modifiers"] = mods
		if m[6] >= 0.0:
			it["isContainer"] = true
			it["contentsWeight"] = m[6]
		out.append(it)
	return out

static func _lb(x) -> String:
	var f := float(x)
	return str(int(f)) if f == floorf(f) else str(f)

# Up to `limit` entries matching the text: names starting with it first, then containing it.
static func search(q: String, limit := 4) -> Array:
	var needle := q.strip_edges().to_lower()
	if needle.length() < 2:
		return []
	var first := []
	var rest := []
	for e in all():
		var n := str(e.name).to_lower()
		if n.begins_with(needle):
			first.append(e)
		elif n.contains(needle):
			rest.append(e)
	return (first + rest).slice(0, limit)

# What using an item rolls (SRD 5.1). kind: "heal" (hit points regained) or "damage".
# "each": the roll is per dart/missile; "count" of them for the first charge, +1 per extra charge.
const USES := {
	"potion of healing": {"kind": "heal", "roll": "2d4+2"},
	"potion of healing (greater)": {"kind": "heal", "roll": "4d4+4"},
	"potion of greater healing": {"kind": "heal", "roll": "4d4+4"},
	"potion of healing (superior)": {"kind": "heal", "roll": "8d4+8"},
	"potion of superior healing": {"kind": "heal", "roll": "8d4+8"},
	"potion of healing (supreme)": {"kind": "heal", "roll": "10d4+20"},
	"potion of supreme healing": {"kind": "heal", "roll": "10d4+20"},
	"wand of magic missiles": {"kind": "damage", "roll": "1d4+1", "type": "force", "each": "dart", "count": 3},
	"acid (vial)": {"kind": "damage", "roll": "2d6", "type": "acid", "note": "ranged attack, 20 ft"},
	"alchemist's fire (flask)": {"kind": "damage", "roll": "1d4", "type": "fire", "note": "at the start of each of its turns"},
	"holy water (flask)": {"kind": "damage", "roll": "2d6", "type": "radiant", "note": "fiends and undead"},
}

# Things used up one at a time (the item pop-up shows "Use one").
const CONSUMABLE := ["potion", "scroll", "rations", "torch", "candle", "oil (flask)", "acid (vial)", "alchemist's fire", "holy water",
	"antitoxin", "poison", "arrows", "crossbow bolts", "sling bullets", "blowgun needles", "piton", "chalk", "paper", "parchment",
	"ink", "sealing wax", "soap", "caltrops", "ball bearings"]

# The roll for using item `it`, or {}: from USES by name, else from its text
# ("regain 2d4 + 2 hit points").
static func use_of(it: Dictionary) -> Dictionary:
	var n := str(it.get("name", "")).to_lower()
	if USES.has(n):
		return USES[n]
	var m := RegEx.create_from_string("regains?\\s+(\\d+d\\d+(?:\\s*\\+\\s*\\d+)?)\\s+hit points").search(str(it.get("description", "")))
	if m != null:
		return {"kind": "heal", "roll": m.get_string(1).replace(" ", "")}
	return {}

static func is_consumable(it: Dictionary) -> bool:
	if not use_of(it).is_empty() and not (it.get("charges") is Dictionary):
		return true
	var n := str(it.get("name", "")).to_lower()
	var ty := str(it.get("type", "")).to_lower()
	if ty in ["potion", "scroll", "ammunition"]:
		return true
	for c in CONSUMABLE:
		if n.begins_with(c) or n.contains(" " + c):
			return true
	return false
