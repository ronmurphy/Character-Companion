# Equipment and magic items from the System Reference Documents 5.1 and 5.2 for the Gear tab's
# "Add an item" suggestions: name, weight, cost, and what the Sheet needs (weapon damage, armour AC,
# a magic item's text, charges and bonuses). The magic items are in data/srd_magic_items.json (made by
# tools/srd_magic_items.py), both years: a character's own rules first, the other year's for those only
# it has (as the spells do).
# This work includes material taken from the System Reference Document 5.1 and 5.2 ("SRD 5.1",
# "SRD 5.2") by Wizards of the Coast LLC, available at
# https://dnd.wizards.com/resources/systems-reference-document. The SRD is licensed under the
# Creative Commons Attribution 4.0 International License, https://creativecommons.org/licenses/by/4.0/legalcode.
extends RefCounted

const U := preload("res://core/util.gd")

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
	["Net", "martial", "ranged", "", "", 3, "1 gp", ["Special", "Thrown"], "", 5, 15],
	["Musket", "martial", "ranged", "1d12", "Piercing", 10, "500 gp", ["Ammunition", "Loading", "Two-Handed"], "", 40, 120],
	["Pistol", "martial", "ranged", "1d10", "Piercing", 3, "250 gp", ["Ammunition", "Loading"], "", 30, 90],
	# Whatever is at hand, "1d4 damage", thrown 20/60, no proficiency (both years); its damage type is the DM's.
	["Improvised Weapon", "improvised", "melee", "1d4", "Bludgeoning", 0, "whatever is at hand; the DM picks the damage type", ["Thrown"], "", 20, 60],
]

# The four whose numbers 2024 changed (SRD 5.2, page 91), in place of their rows above.
const WEAPONS_2024 := {
	"Lance": ["Lance", "martial", "melee", "1d10", "Piercing", 6, "10 gp", ["Heavy", "Reach", "Two-Handed"], "", 0, 0],
	"Trident": ["Trident", "martial", "melee", "1d8", "Piercing", 4, "5 gp", ["Thrown", "Versatile"], "1d10", 20, 60],
	"War Pick": ["War Pick", "martial", "melee", "1d8", "Piercing", 2, "5 gp", ["Versatile"], "1d10", 0, 0],
	"Warhammer": ["Warhammer", "martial", "melee", "1d8", "Bludgeoning", 5, "15 gp", ["Versatile"], "1d10", 0, 0],
}

# In the 2024 rules only (SRD 5.2): a 2014 sheet doesn't see them (the user, 2026-12-12: "a 2014 char
# only sees 2014 everything, even if the DM plays a 2024").
const ONLY_2024 := ["Musket", "Pistol", "Firearm Bullets (10)"]
# And in 2014's only: 2024 has one Rope, and its Net is gear, not a weapon (GEAR_2024).
const ONLY_2014 := ["Net", "Rope, hempen (50 feet)", "Rope, silk (50 feet)"]
const GEAR_2024 := [["Net", 3, "1 gp", ""], ["Rope", 5, "1 gp", ""]]

# Each weapon's mastery in the 2024 rules (SRD 5.2): what a character with Weapon Mastery can use it for.
const MASTERY := {"Battleaxe": "Topple", "Blowgun": "Vex", "Club": "Slow", "Dagger": "Nick", "Dart": "Vex", "Flail": "Sap",
	"Glaive": "Graze", "Greataxe": "Cleave", "Greatclub": "Push", "Greatsword": "Graze", "Halberd": "Cleave", "Hand Crossbow": "Vex",
	"Handaxe": "Vex", "Heavy Crossbow": "Push", "Javelin": "Slow", "Lance": "Topple", "Light Crossbow": "Slow", "Light Hammer": "Nick",
	"Longbow": "Slow", "Longsword": "Sap", "Mace": "Sap", "Maul": "Topple", "Morningstar": "Sap", "Musket": "Slow", "Pike": "Push",
	"Pistol": "Vex", "Quarterstaff": "Topple", "Rapier": "Vex", "Scimitar": "Nick", "Shortbow": "Vex", "Shortsword": "Vex",
	"Sickle": "Nick", "Sling": "Slow", "Spear": "Sap", "Trident": "Topple", "War Pick": "Sap", "Warhammer": "Push", "Whip": "Slow"}

# A weapon's 2024 mastery by its base weapon or name ("Longsword", "Crossbow, Hand"), or "".
static func mastery_of(w: Dictionary, name := "") -> String:
	return str(MASTERY.get(mastery_kind(w, name), ""))

# Which of MASTERY's weapons it is ("Crossbow, Hand" is the Hand Crossbow), or "".
static func mastery_kind(w: Dictionary, name := "") -> String:
	if _mastery_keys.is_empty():
		for m in MASTERY:
			_mastery_keys[_words_key(m)] = m
	for n in [w.get("baseType"), name]:
		if n != null and str(n) != "" and _mastery_keys.has(_words_key(str(n))):
			return _mastery_keys[_words_key(str(n))]
	return ""

static var _mastery_keys := {}  # made once: the sheet asks for every weapon, every time it's worked out

static func _words_key(n: String) -> String:
	var parts := Array(n.to_lower().replace(",", " ").replace("-", " ").split(" ", false))
	parts.sort()
	return " ".join(parts)

# A magic weapon made from any of several (Defender, Vorpal Sword): the likeliest first in the suggestions.
const COMMON := ["Longsword", "Greatsword", "Rapier", "Shortsword", "Scimitar", "Battleaxe", "Warhammer", "Greataxe", "Dagger",
	"Longbow", "Shortbow", "Mace", "Handaxe", "Quarterstaff", "Spear", "Light Crossbow", "Hand Crossbow", "Heavy Crossbow"]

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

const KIT_USES := 10  # a Healer's Kit's, both years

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
	# What the spells name with a cost (SRD 5.1 and 5.2), its worth in its name: core/materials.gd reads it.
	["Diamond (50 gp)", 0, "50 gp", ""], ["Diamond (300 gp)", 0, "300 gp", ""], ["Diamond (500 gp)", 0, "500 gp", ""],
	["Diamond (1,000 gp)", 0, "1,000 gp", ""], ["Diamond (5,000 gp)", 0, "5,000 gp", ""],
	["Diamond Dust (25 gp)", 0, "25 gp", ""], ["Diamond Dust (100 gp)", 0, "100 gp", ""], ["Diamond Dust (200 gp)", 0, "200 gp", ""], ["Diamond Dust (1,000 gp)", 0, "1,000 gp", ""],
	["Ruby Dust (50 gp)", 0, "50 gp", ""], ["Ruby Dust (1,500 gp)", 0, "1,500 gp", ""], ["Gold Dust (25 gp)", 0, "25 gp", ""],
	["Jade Dust (10 gp)", 0, "10 gp", ""], ["Jade Dust (25 gp)", 0, "25 gp", ""], ["Silver Dust (100 gp)", 0, "100 gp", ""],
	["Pearl (100 gp)", 0, "100 gp", ""], ["Black Pearl (500 gp)", 0, "500 gp", ""], ["Black Onyx (150 gp)", 0, "150 gp", ""],
	["Agate (1,000 gp)", 0, "1,000 gp", ""], ["Sapphire (1,000 gp)", 0, "1,000 gp", ""], ["Jacinth (1,000 gp)", 0, "1,000 gp", ""],
	["Incense (10 gp)", 0, "10 gp", ""], ["Incense (25 gp)", 0, "25 gp", ""], ["Incense (250 gp)", 0, "250 gp", ""], ["Incense (1,000 gp)", 0, "1,000 gp", ""],
	["Platinum Rings (100 gp)", 0, "100 gp", "a pair"], ["Augury Sticks (25 gp)", 0, "25 gp", ""],
	# The odd ones, so nobody has to know what to type (2026-12-22): a bowl, a statuette, a circlet…
	["Divinatory Tools (100 gp)", 0, "100 gp", "cards, bones or runes"], ["Eye Ointment (25 gp)", 0, "25 gp", ""], ["Mushroom Powder (25 gp)", 0, "25 gp", ""],
	["Fine Ink (10 gp)", 0, "10 gp", ""], ["Rare Inks (50 gp)", 0, "50 gp", ""], ["Rare Oils (1,000 gp)", 0, "1,000 gp", ""],
	["Ruby Dust (1,000 gp)", 0, "1,000 gp", ""], ["Gem Dust (5,000 gp)", 0, "5,000 gp", ""], ["Silver Bar (100 gp)", 1, "100 gp", ""],
	["Ivory Strips (200 gp)", 0, "200 gp", "four of them"], ["Small Silver Rod (10 gp)", 0, "10 gp", ""], ["Forked Metal Rod (250 gp)", 1, "250 gp", "attuned to one plane"],
	["Miniature Platinum Sword (250 gp)", 0, "250 gp", ""], ["Miniature Door (15 gp)", 0, "15 gp", ""], ["Jeweled Horn (100 gp)", 1, "100 gp", "for hearing"], ["Glass Eye (100 gp)", 0, "100 gp", "for seeing"],
	["Small Statuette (5 gp)", 0, "5 gp", "in someone's likeness"], ["Ivory Statuette (1,500 gp)", 1, "1,500 gp", "in someone's likeness"], ["Statuette (5,000 gp)", 1, "5,000 gp", "in someone's likeness"],
	["Dragon Figurine (500 gp)", 0, "500 gp", ""], ["Jade Circlet (1,500 gp)", 0, "1,500 gp", ""], ["Gem-Encrusted Bowl (1,000 gp)", 1, "1,000 gp", ""], ["Reliquary (1,000 gp)", 1, "1,000 gp", "a sacred relic in it"],
	["Silver Mirror (1,000 gp)", 1, "1,000 gp", ""], ["Sealable Vessel (2,000 gp)", 0, "2,000 gp", "it holds a body"], ["Exquisite Chest (5,000 gp)", 25, "5,000 gp", ""], ["Tiny Chest Replica (50 gp)", 0, "50 gp", ""],
	["Dragonchess Set", 0.5, "1 gp", ""], ["Three-Dragon Ante Set", 0, "1 gp", ""],
	["Alchemist's Supplies", 8, "50 gp", ""],
	["Bagpipes", 6, "30 gp", ""],
	["Brewer's Supplies", 9, "20 gp", ""],
	["Calligrapher's Supplies", 5, "10 gp", ""],
	["Carpenter's Tools", 6, "8 gp", ""],
	["Cartographer's Tools", 6, "15 gp", ""],
	["Cobbler's Tools", 5, "5 gp", ""],
	["Cook's Utensils", 8, "1 gp", ""],
	["Dulcimer", 10, "25 gp", ""],
	["Glassblower's Tools", 5, "30 gp", ""],
	["Horn", 2, "3 gp", ""],
	["Jeweler's Tools", 2, "25 gp", ""],
	["Leatherworker's Tools", 5, "5 gp", ""],
	["Lyre", 2, "30 gp", ""],
	["Mason's Tools", 8, "10 gp", ""],
	["Painter's Supplies", 5, "10 gp", ""],
	["Pan Flute", 2, "12 gp", ""],
	["Potter's Tools", 3, "10 gp", ""],
	["Shawm", 1, "2 gp", ""],
	["Viol", 1, "30 gp", ""],
	["Weaver's Tools", 5, "1 gp", ""],
	["Woodcarver's Tools", 5, "1 gp", ""],
	["Firearm Bullets (10)", 2, "3 gp", "ammunition"], ["Saddle, exotic", 40, "60 gp", ""], ["Saddle, military", 30, "20 gp", ""],
	["Saddle, riding", 25, "10 gp", ""], ["String (10 feet)", 0, "1 sp", ""], ["Map", 0, "1 gp", "+5 to Survival to find your way there"],
]

# 2014's poisons (SRD 5.1, pages 204-205): [name, cost, how it's taken, the rules' text].
const POISONS := [
	["Assassin's Blood", "150 gp", "ingested", "A creature subjected to this poison must make a DC 10 Constitution saving throw. On a failed save, it takes 6 (1d12) poison damage and is poisoned for 24 hours. On a successful save, the creature takes half damage and isn't poisoned.\n\nIngested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing advantage on the saving throw or dealing only half damage on a failed save."],
	["Burnt Othur Fumes", "500 gp", "inhaled", "A creature subjected to this poison must succeed on a DC 13 Constitution saving throw or take 10 (3d6) poison damage, and must repeat the saving throw at the start of each of its turns. On each successive failed save, the character takes 3 (1d6) poison damage. After three successful saves, the poison ends.\n\nInhaled. These poisons are powders or gases that take effect when inhaled. Blowing the powder or releasing the gas subjects creatures in a 5-foot cube to its effect. The resulting cloud dissipates immediately afterward. Holding one's breath is ineffective against inhaled poisons, as they affect nasal membranes, tear ducts, and other parts of the body."],
	["Crawler Mucus", "200 gp", "contact", "This poison must be harvested from a dead or incapacitated crawler. A creature subjected to this poison must succeed on a DC 13 Constitution saving throw or be poisoned for 1 minute. The poisoned creature is paralyzed. The creature can repeat the saving throw at the end of each of its turns, ending the effect on itself on a success.\n\nContact. Contact poison can be smeared on an object and remains potent until it is touched or washed off. A creature that touches contact poison with exposed skin suffers its effects."],
	["Drow Poison", "200 gp", "injury", "This poison is typically made only by the drow, and only in a place far removed from sunlight. A creature subjected to this poison must succeed on a DC 13 Constitution saving throw or be poisoned for 1 hour. If the saving throw fails by 5 or more, the creature is also unconscious while poisoned in this way. The creature wakes up if it takes damage or if another creature takes an action to shake it awake.\n\nInjury. Injury poison can be applied to weapons, ammunition, trap components, and other objects that deal piercing or slashing damage and remains potent until delivered through a wound or washed off. A creature that takes piercing or slashing damage from an object coated with the poison is exposed to its effects."],
	["Essence of Ether", "300 gp", "inhaled", "A creature subjected to this poison must succeed on a DC 15 Constitution saving throw or become poisoned for 8 hours. The poisoned creature is unconscious. The creature wakes up if it takes damage or if another creature takes an action to shake it awake.\n\nInhaled. These poisons are powders or gases that take effect when inhaled. Blowing the powder or releasing the gas subjects creatures in a 5-foot cube to its effect. The resulting cloud dissipates immediately afterward. Holding one's breath is ineffective against inhaled poisons, as they affect nasal membranes, tear ducts, and other parts of the body."],
	["Malice", "250 gp", "inhaled", "A creature subjected to this poison must succeed on a DC 15 Constitution saving throw or become poisoned for 1 hour. The poisoned creature is blinded.\n\nInhaled. These poisons are powders or gases that take effect when inhaled. Blowing the powder or releasing the gas subjects creatures in a 5-foot cube to its effect. The resulting cloud dissipates immediately afterward. Holding one's breath is ineffective against inhaled poisons, as they affect nasal membranes, tear ducts, and other parts of the body."],
	["Midnight Tears", "1,500 gp", "ingested", "A creature that ingests this poison suffers no effect until the stroke of midnight. If the poison has not been neutralized before then, the creature must succeed on a DC 17 Constitution saving throw, taking 31 (9d6) poison damage on a failed save, or half as much damage on a successful one.\n\n Ingested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing advantage on the saving throw or dealing only half damage on a failed save."],
	["Oil of Taggit", "400 gp", "contact", "A creature subjected to this poison must succeed on a DC 13 Constitution saving throw or become poisoned for 24 hours. The poisoned creature is unconscious. The creature wakes up if it takes damage.\n\n Contact. Contact poison can be smeared on an object and remains potent until it is touched or washed off. A creature that touches contact poison with exposed skin suffers its effects."],
	["Pale Tincture", "250 gp", "ingested", "A creature subjected to this poison must succeed on a DC 16 Constitution saving throw or take 3 (1d6) poison damage and become poisoned. The poisoned creature must repeat the saving throw every 24 hours, taking 3 (1d6) poison damage on a failed save. Until this poison ends, the damage the poison deals can't be healed by any means. After seven successful saving throws, the effect ends and the creature can heal normally. \n\n Ingested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing advantage on the saving throw or dealing only half damage on a failed save."],
	["Purple Worm Poison", "2,000 gp", "injury", "This poison must be harvested from a dead or incapacitated purple worm. A creature subjected to this poison must make a DC 19 Constitution saving throw, taking 42 (12d6) poison damage on a failed save, or half as much damage on a successful one.\n\nInjury. Injury poison can be applied to weapons, ammunition, trap components, and other objects that deal piercing or slashing damage and remains potent until delivered through a wound or washed off. A creature that takes piercing or slashing damage from an object coated with the poison is exposed to its effects."],
	["Serpent Venom", "200 gp", "injury", "This poison must be harvested from a dead or incapacitated giant poisonous snake. A creature subjected to this poison must succeed on a DC 11 Constitution saving throw, taking 10 (3d6) poison damage on a failed save, or half as much damage on a successful one.\n\nInjury. Injury poison can be applied to weapons, ammunition, trap components, and other objects that deal piercing or slashing damage and remains potent until delivered through a wound or washed off. A creature that takes piercing or slashing damage from an object coated with the poison is exposed to its effects."],
	["Torpor", "600 gp", "ingested", "A creature subjected to this poison must succeed on a DC 15 Constitution saving throw or become poisoned for 4d6 hours. The poisoned creature is incapacitated.\n\nIngested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing advantage on the saving throw or dealing only half damage on a failed save."],
	["Truth Serum", "150 gp", "ingested", "A creature subjected to this poison must succeed on a DC 11 Constitution saving throw or become poisoned for 1 hour. The poisoned creature can't knowingly speak a lie, as if under the effect of a zone of truth spell.\n\nIngested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing advantage on the saving throw or dealing only half damage on a failed save."],
	["Wyvern Poison", "1,200 gp", "injury", "This poison must be harvested from a dead or incapacitated wyvern. A creature subjected to this poison must make a DC 15 Constitution saving throw, taking 24 (7d6) poison damage on a failed save, or half as much damage on a successful one.\n\nInjury. Injury poison can be applied to weapons, ammunition, trap components, and other objects that deal piercing or slashing damage and remains potent until delivered through a wound or washed off. A creature that takes piercing or slashing damage from an object coated with the poison is exposed to its effects."],
]

# 2024's poisons (SRD 5.2.1, pages 197-198): its own numbers, and Spider's Sting for Drow Poison. How each
# kind is taken goes under its text.
const POISON_HOW_2024 := {
	"contact": "Contact. Contact poison can be smeared on an object and remains potent until it is touched or washed off. A creature that touches contact poison with exposed skin suffers its effects.",
	"ingested": "Ingested. A creature must swallow an entire dose of ingested poison to suffer its effects. The dose can be delivered in food or a liquid. You may decide that a partial dose has a reduced effect, such as allowing Advantage on the saving throw or dealing only half as much damage on a failed save.",
	"inhaled": "Inhaled. Poisonous powders and gases take effect when inhaled. Blowing the powder or releasing the gas subjects creatures in a 5-foot Cube to its effect. The resulting cloud dissipates immediately afterward. Holding one's breath is ineffective against inhaled poisons, as they affect nasal membranes, tear ducts, and other parts of the body.",
	"injury": "Injury. Injury poison can be applied as a Bonus Action to a weapon, a piece of ammunition, or similar object. The poison remains potent until delivered through a wound or washed off. A creature that takes Piercing or Slashing damage from an object coated with the poison is exposed to its effects.",
}
const POISONS_2024 := [
	["Assassin's Blood", "150 gp", "ingested", "A creature subjected to Assassin's Blood makes a DC 10 Constitution saving throw. On a failed save, the creature takes 6 (1d12) Poison damage and has the Poisoned condition for 24 hours. On a successful save, the creature takes half as much damage only."],
	["Burnt Othur Fumes", "500 gp", "inhaled", "A creature subjected to Burnt Othur Fumes must succeed on a DC 13 Constitution saving throw or take 10 (3d6) Poison damage, and it must repeat the save at the start of each of its turns. On each successive failed save, the creature takes 3 (1d6) Poison damage. After three successful saves, the poison ends."],
	["Crawler Mucus", "200 gp", "contact", "A creature subjected to Crawler Mucus must succeed on a DC 13 Constitution saving throw or have the Poisoned condition for 1 minute. The creature also has the Paralyzed condition while Poisoned in this way. The creature repeats the save at the end of each of its turns, ending the effect on itself on a success."],
	["Essence of Ether", "300 gp", "inhaled", "A creature subjected to Essence of Ether must succeed on a DC 15 Constitution saving throw or have the Poisoned condition for 8 hours. The creature also has the Unconscious condition while Poisoned in this way. The creature wakes up if it takes damage or if another creature takes an action to shake it awake."],
	["Malice", "250 gp", "inhaled", "A creature subjected to Malice must succeed on a DC 15 Constitution saving throw or have the Poisoned condition for 1 hour. The creature also has the Blinded condition while Poisoned in this way."],
	["Midnight Tears", "1,500 gp", "ingested", "A creature that ingests Midnight Tears suffers no effect until the stroke of midnight. Any effect that ends the Poisoned condition neutralizes this poison. If the poison hasn't been neutralized before midnight, the creature makes a DC 17 Constitution saving throw, taking 31 (9d6) Poison damage on a failed save or half as much damage on a successful one."],
	["Oil of Taggit", "400 gp", "contact", "A creature subjected to Oil of Taggit must succeed on a DC 13 Constitution saving throw or have the Poisoned condition for 24 hours. The creature also has the Unconscious condition while Poisoned in this way. It wakes up if it takes damage."],
	["Pale Tincture", "250 gp", "ingested", "A creature subjected to Pale Tincture must succeed on a DC 16 Constitution saving throw or take 3 (1d6) Poison damage and have the Poisoned condition. The Poisoned creature repeats the save every 24 hours, taking 3 (1d6) Poison damage on a failed save. The damage the poison deals can't be healed by any means while the creature remains Poisoned. After seven successful saves against the poison, the creature is no longer Poisoned."],
	["Purple Worm Poison", "2,000 gp", "injury", "A creature subjected to Purple Worm Poison makes a DC 21 Constitution saving throw, taking 35 (10d6) Poison damage on a failed save or half as much damage on a successful one."],
	["Serpent Venom", "200 gp", "injury", "A creature subjected to Serpent Venom must succeed on a DC 11 Constitution saving throw, taking 10 (3d6) Poison damage on a failed save or half as much damage on a successful one."],
	["Spider's Sting", "200 gp", "injury", "A creature subjected to Spider's Sting must succeed on a DC 13 Constitution saving throw or have the Poisoned condition for 1 hour. If the creature fails the save by 5 or more, the creature also has the Unconscious condition while Poisoned in this way. The creature wakes up if it takes damage or if another creature takes an action to shake it awake."],
	["Torpor", "600 gp", "ingested", "A creature subjected to Torpor poison must succeed on a DC 15 Constitution saving throw or have the Poisoned condition for 4d6 hours. The creature's Speed is halved while the creature is Poisoned in this way."],
	["Truth Serum", "150 gp", "ingested", "A creature subjected to Truth Serum must succeed on a DC 11 Constitution saving throw or have the Poisoned condition for 1 hour. The Poisoned creature can't knowingly communicate a lie."],
	["Wyvern Poison", "1,200 gp", "injury", "A creature subjected to Wyvern Poison makes a DC 14 Constitution saving throw, taking 24 (7d6) Poison damage on a failed save or half as much damage on a successful one."],
]

# The equipment packs, as one item with what's in it in its text (as D&D Beyond has them), each
# year's own: name -> {year: [cost, lb, contents]}. 2014's weights are what's in them added up (the
# Priest's and Scholar's about: the rules give no weight for an alms box, censer, incense, vestments,
# a bag of sand or a small knife: 1 lb each, the vestments as common clothes).
const PACKS := {
	"Burglar's Pack": {"2014": ["16 gp", 47.5, "a backpack, a bag of 1,000 ball bearings, 10 feet of string, a bell, 5 candles, a crowbar, a hammer, 10 pitons, a hooded lantern, 2 flasks of oil, 5 days of rations, a tinderbox, a waterskin and 50 feet of hempen rope"],
		"2024": ["16 gp", 42, "a Backpack, Ball Bearings, a Bell, 10 Candles, a Crowbar, a Hooded Lantern, 7 flasks of Oil, 5 days of Rations, Rope, a Tinderbox and a Waterskin"]},
	"Diplomat's Pack": {"2014": ["39 gp", 36, "a chest, 2 cases for maps and scrolls, a set of fine clothes, a bottle of ink, an ink pen, a lamp, 2 flasks of oil, 5 sheets of paper, a vial of perfume, sealing wax and soap"],
		"2024": ["39 gp", 39, "a Chest, Fine Clothes, Ink, 5 Ink Pens, a Lamp, 2 Map or Scroll Cases, 4 flasks of Oil, 5 sheets of Paper, 5 sheets of Parchment, Perfume and a Tinderbox"]},
	"Dungeoneer's Pack": {"2014": ["12 gp", 61.5, "a backpack, a crowbar, a hammer, 10 pitons, 10 torches, a tinderbox, 10 days of rations, a waterskin and 50 feet of hempen rope"],
		"2024": ["12 gp", 55, "a Backpack, Caltrops, a Crowbar, 2 flasks of Oil, 10 days of Rations, Rope, a Tinderbox, 10 Torches and a Waterskin"]},
	"Entertainer's Pack": {"2014": ["40 gp", 38, "a backpack, a bedroll, 2 costumes, 5 candles, 5 days of rations, a waterskin and a disguise kit"],
		"2024": ["40 gp", 58.5, "a Backpack, a Bedroll, a Bell, a Bullseye Lantern, 3 Costumes, a Mirror, 8 flasks of Oil, 9 days of Rations, a Tinderbox and a Waterskin"]},
	"Explorer's Pack": {"2014": ["10 gp", 59, "a backpack, a bedroll, a mess kit, a tinderbox, 10 torches, 10 days of rations, a waterskin and 50 feet of hempen rope"],
		"2024": ["10 gp", 55, "a Backpack, a Bedroll, 2 flasks of Oil, 10 days of Rations, Rope, a Tinderbox, 10 Torches and a Waterskin"]},
	"Priest's Pack": {"2014": ["19 gp", 24, "a backpack, a blanket, 10 candles, a tinderbox, an alms box, 2 blocks of incense, a censer, vestments, 2 days of rations and a waterskin"],
		"2024": ["33 gp", 29, "a Backpack, a Blanket, Holy Water, a Lamp, 7 days of Rations, a Robe and a Tinderbox"]},
	"Scholar's Pack": {"2014": ["40 gp", 12, "a backpack, a book of lore, a bottle of ink, an ink pen, 10 sheets of parchment, a little bag of sand and a small knife"],
		"2024": ["40 gp", 22, "a Backpack, a Book, Ink, an Ink Pen, a Lamp, 10 flasks of Oil, 10 sheets of Parchment and a Tinderbox"]},
}

# The same things as rows of Gear, by the names above (a third number: the weight, for one the rules give no row).
# The container first; the rest go in it (core/play.gd add_pack).
const PACK_ITEMS := {
	"Burglar's Pack": {"2014": [["Backpack", 1], ["Ball Bearings (bag of 1,000)", 1], ["String (10 feet)", 1], ["Bell", 1], ["Candle", 5], ["Crowbar", 1], ["Hammer", 1], ["Piton", 10],
			["Lantern, hooded", 1], ["Oil (flask)", 2], ["Rations (1 day)", 5], ["Tinderbox", 1], ["Waterskin", 1], ["Rope, hempen (50 feet)", 1]],
		"2024": [["Backpack", 1], ["Ball Bearings (bag of 1,000)", 1], ["Bell", 1], ["Candle", 10], ["Crowbar", 1], ["Lantern, hooded", 1], ["Oil (flask)", 7], ["Rations (1 day)", 5],
			["Rope", 1], ["Tinderbox", 1], ["Waterskin", 1]]},
	"Diplomat's Pack": {"2014": [["Chest", 1], ["Case, map or scroll", 2], ["Clothes, fine", 1], ["Ink (1 ounce bottle)", 1], ["Ink Pen", 1], ["Lamp", 1], ["Oil (flask)", 2],
			["Paper (one sheet)", 5], ["Perfume (vial)", 1], ["Sealing Wax", 1], ["Soap", 1]],
		"2024": [["Chest", 1], ["Clothes, fine", 1], ["Ink (1 ounce bottle)", 1], ["Ink Pen", 5], ["Lamp", 1], ["Case, map or scroll", 2], ["Oil (flask)", 4], ["Paper (one sheet)", 5],
			["Parchment (one sheet)", 5], ["Perfume (vial)", 1], ["Tinderbox", 1]]},
	"Dungeoneer's Pack": {"2014": [["Backpack", 1], ["Crowbar", 1], ["Hammer", 1], ["Piton", 10], ["Torch", 10], ["Tinderbox", 1], ["Rations (1 day)", 10], ["Waterskin", 1],
			["Rope, hempen (50 feet)", 1]],
		"2024": [["Backpack", 1], ["Caltrops (bag of 20)", 1], ["Crowbar", 1], ["Oil (flask)", 2], ["Rations (1 day)", 10], ["Rope", 1], ["Tinderbox", 1], ["Torch", 10], ["Waterskin", 1]]},
	"Entertainer's Pack": {"2014": [["Backpack", 1], ["Bedroll", 1], ["Clothes, costume", 2], ["Candle", 5], ["Rations (1 day)", 5], ["Waterskin", 1], ["Disguise Kit", 1]],
		"2024": [["Backpack", 1], ["Bedroll", 1], ["Bell", 1], ["Lantern, bullseye", 1], ["Clothes, costume", 3], ["Mirror, steel", 1], ["Oil (flask)", 8], ["Rations (1 day)", 9],
			["Tinderbox", 1], ["Waterskin", 1]]},
	"Explorer's Pack": {"2014": [["Backpack", 1], ["Bedroll", 1], ["Mess Kit", 1], ["Tinderbox", 1], ["Torch", 10], ["Rations (1 day)", 10], ["Waterskin", 1], ["Rope, hempen (50 feet)", 1]],
		"2024": [["Backpack", 1], ["Bedroll", 1], ["Oil (flask)", 2], ["Rations (1 day)", 10], ["Rope", 1], ["Tinderbox", 1], ["Torch", 10], ["Waterskin", 1]]},
	"Priest's Pack": {"2014": [["Backpack", 1], ["Blanket", 1], ["Candle", 10], ["Tinderbox", 1], ["Alms Box", 1, 1], ["Block of Incense", 2, 0.5], ["Censer", 1, 1], ["Vestments", 1, 3],
			["Rations (1 day)", 2], ["Waterskin", 1]],
		"2024": [["Backpack", 1], ["Blanket", 1], ["Holy Water (flask)", 1], ["Lamp", 1], ["Rations (1 day)", 7], ["Robes", 1], ["Tinderbox", 1]]},
	"Scholar's Pack": {"2014": [["Backpack", 1], ["Book", 1], ["Ink (1 ounce bottle)", 1], ["Ink Pen", 1], ["Parchment (one sheet)", 10], ["Little Bag of Sand", 1, 1], ["Small Knife", 1, 1]],
		"2024": [["Backpack", 1], ["Book", 1], ["Ink (1 ounce bottle)", 1], ["Ink Pen", 1], ["Lamp", 1], ["Oil (flask)", 10], ["Parchment (one sheet)", 10], ["Tinderbox", 1]]},
}

# The pack an item is ("Explorer's Pack"), "" for anything else, or a bag of that name with things in it already.
static func pack_of(it: Dictionary) -> String:
	var n := str(it.get("name", "")).strip_edges().replace("’", "'").to_lower()
	for pk in PACK_ITEMS:
		if pk.to_lower() == n and it.get("isContainer", false) != true:
			return pk
	return ""

# What's in that pack, as entries with their quantity, the container first; by its own text's year when it has it
# (a 2024 sheet at a 2014 table keeps its own). Whatever else its text says (a player's notes) is the container's.
static func pack_items(it: Dictionary, year := "2014") -> Array:
	var pk := pack_of(it)
	if pk == "":
		return []
	var text: String = it.description if it.get("description") is String else ""
	for y in ["2014", "2024"]:
		var own := "Has %s." % PACKS[pk][y][2]
		if text.contains(own):
			year = y
			text = text.replace(own, "").strip_edges()
	var out: Array = PACK_ITEMS[pk][year].map(func(x):
		var e := find(x[0], year) if x.size() < 3 else {"name": x[0], "weight": float(x[2]), "type": "Gear"}
		e["quantity"] = int(x[1])
		return e)
	out[0]["description"] = text
	return out

# Magic items' weights the SRD doesn't give (D&D Beyond's), and a container's contents weight
# (0: what's inside doesn't count): name -> [lb, contents weight (-1: not a container)].
const MAGIC_LB := {
	"Bag of Holding": [15, 0.0], "Handy Haversack": [5, 0.0], "Potion of Healing": [0.5, -1.0],
	"Potion of Greater Healing": [0.5, -1.0], "Potion of Superior Healing": [0.5, -1.0], "Potion of Supreme Healing": [0.5, -1.0],
	"Potion of Climbing": [0.5, -1.0], "Cloak of Protection": [1, -1.0], "Cloak of Elvenkind": [1, -1.0], "Boots of Elvenkind": [1, -1.0],
	"Bracers of Defense": [1, -1.0], "Gauntlets of Ogre Power": [1, -1.0], "Amulet of Health": [1, -1.0],
	"Wand of Magic Missiles": [1, -1.0], "Wand of Web": [1, -1.0], "Wand of Secrets": [1, -1.0], "Rope of Climbing": [3, -1.0],
	"Immovable Rod": [2, -1.0], "Driftglobe": [1, -1.0], "Portable Hole": [0, 0.0],
}

# What an item changes on the sheet comes with it (srd_magic_items.json's "mods": +1 weapons and
# armour, the belts' scores); what its text says beyond that is core/item_rules.gd's, worked out
# when the sheet is (so items added before a rule was written get it too).

# Where Open5e's list is wrong or short (checked against the SRD's text): 2014's "Ioun Stone
# (Absorption)" has Fortitude's text and +2 CON (the real Absorption was missing); 2024's Winged
# Boots have 4 charges; 2024's Periapt of Health heals once a dawn.
const IOUN_ABSORPTION := "Absorption (Very Rare). While this pale lavender ellipsoid orbits your head, you can use your reaction to cancel a spell of 4th level or lower cast by a creature you can see and targeting only you. Once the stone has canceled 20 levels of spells, it burns out and turns dull gray, losing its magic. If you are targeted by a spell whose level is higher than the number of spell levels the stone has left, the stone can't cancel it."
# What Open5e has wrong against the books (section 13, 2026-12-25). Rarities (2024's armour is a step rarer than
# its shields: "Rare (+1), Very Rare (+2), or Legendary (+3)"); no attunement in the book; the weapons an item
# may be; and texts: the 2014 scroll read with "an action", the 2024 one page 99's, a card and a fly's hit points.
const RARITY_FIX := {"2014": {"Ioun Stone (Agility)": "very rare", "Staff of Swarming Insects": "rare", "Staff of the Python": "uncommon"}, "2024": {"Potion of Healing": "common"}}
const ARMOR_2024 := {"+1": "rare", "+2": "very rare", "+3": "legendary"}
const NO_ATTUNE := ["Figurine of Wondrous Power (Ebony Fly)", "Horn of Valhalla (silver)"]
const ANY_SWORD := ["Flame Tongue", "Frost Brand", "Holy Avenger", "Luck Blade", "Nine Lives Stealer", "Dragon Slayer", "Giant Slayer", "Sword of Life Stealing", "Sword of Wounding", "Defender", "Dancing Sword"]
const SCROLL_2014 := "A spell scroll bears the words of a single spell, written in a mystical cipher. If the spell is on your class's spell list, you can read the scroll and cast its spell without providing any material components. Otherwise, the scroll is unintelligible. Casting the spell by reading the scroll requires the spell's normal casting time. Once the spell is cast, the words on the scroll fade, and it crumbles to dust. If the casting is interrupted, the scroll is not lost."
const SCROLL_2024 := "A Spell Scroll bears the words of a single spell, written in a mystical cipher. If the spell is on your spell list, you can read the scroll and cast its spell without Material components. Otherwise, the scroll is unintelligible. Casting the spell by reading the scroll requires the spell's normal casting time. Once the spell is cast, the scroll crumbles to dust. If the casting is interrupted, the scroll isn't lost.\n\nIf the spell is on your spell list but of a higher level than you can normally cast, you make an ability check using your spellcasting ability to determine whether you cast the spell. The DC equals 10 plus the spell's level. On a failed check, the spell disappears from the scroll with no other effect.\n\nThe level of the spell on the scroll determines the spell's saving throw DC and attack bonus, as well as the scroll's rarity, as shown in the following table.\n\nSpell Level · Rarity · Save DC · Attack Bonus\nCantrip · Common · 13 · +5\n1 · Common · 13 · +5\n2 · Uncommon · 13 · +5\n3 · Uncommon · 15 · +7\n4 · Rare · 15 · +7\n5 · Rare · 17 · +9\n6 · Very Rare · 17 · +9\n7 · Very Rare · 18 · +10\n8 · Very Rare · 18 · +10\n9 · Legendary · 19 · +11\n\nCopying a Scroll into a Spellbook. A Wizard spell on a Spell Scroll can be copied into a spellbook. When a spell is copied in this way, the copier must succeed on an Intelligence (Arcana) check with a DC equal to 10 plus the spell's level. On a successful check, the spell is copied. Whether the check succeeds or fails, the Spell Scroll is destroyed."
const DONJON := "Donjon. You disappear and become entombed in a state of suspended animation in an extradimensional sphere. Everything you're wearing and carrying disappears with you except for Artifacts, which stay behind in the space you occupied when you disappeared. You remain imprisoned until you are found and removed from the sphere. You can't be located by any Divination magic, but a Wish spell can reveal the location of your prison. You draw no more cards."

# In the books, not in Open5e's list (section 13 of the SRD, 2026-12-25): each year's own text (words).
const BERSERKER_AXE := "You gain a +1 bonus to attack and damage rolls made with this magic weapon. In addition, while you are attuned to this weapon, your hit point maximum increases by 1 for each level you have attained.\n\nCurse. This axe is cursed, and becoming attuned to it extends the curse to you. As long as you remain cursed, you are unwilling to part with the axe, keeping it within reach at all times. You also have disadvantage on attack rolls with weapons other than this one, unless no foe is within 60 feet of you that you can see or hear.\n\nWhenever a hostile creature damages you while the axe is in your possession, you must succeed on a DC 15 Wisdom saving throw or go berserk. While berserk, you must use your action each round to attack the creature nearest to you with the axe. If you can make extra attacks as part of the Attack action, you use those extra attacks, moving to attack the next nearest creature after you fell your current target. If you have multiple possible targets, you attack one at random. You are berserk until you start your turn with no creatures within 60 feet of you that you can see or hear."
const ENERGY_BOW := "You gain a +1 bonus to attack rolls and damage rolls made with this magic weapon, which has no string. Each time you pull your arm back in a firing motion, a magical arrow made of golden energy appears nocked and ready to fire. An arrow produced by this weapon deals Force damage instead of Piercing damage on a hit, and it disappears after it hits or misses its target. Until it disappears, the arrow emits Bright Light in a 20-foot radius and Dim Light for an additional 20 feet.\n\nThis weapon has the following additional properties.\n\nArrow of Restraint. Whenever you use this weapon to make a ranged attack against a creature, you can try to restrain the target instead of dealing damage to it. If the arrow hits, the target must succeed on a DC 15 Strength saving throw or have the Restrained condition for 1 minute. As an action, a creature Restrained by an arrow can make a DC 20 Strength (Athletics) check to try to break the restraint, ending the effect on itself on a successful check.\n\nArrow of Transport. As a Magic action, you can fire one energy arrow from this weapon at a target you can see within 60 feet of yourself. The target can be either a willing Medium or smaller creature or an object that isn't being worn or carried, provided the object is small enough to fit inside a 5-foot Cube. The arrow teleports the target to an unoccupied space you can see within 10 feet of you.\n\nEnergy Ladder. As a Magic action, you can loose a flurry of energy arrows from this weapon at a wall up to 60 feet away from yourself. The arrows become glowing rungs that stick out of the wall, forming a magical ladder up to 60 feet long on the wall. This ladder lasts for 1 minute before disappearing."
const MISSING := {
	"2014": [
		{"name": "Berserker Axe (Battleaxe)", "type": "Weapon", "rarity": "rare", "attune": true, "base": "Battleaxe", "mods": [["bonus", "magic", 1]], "words": BERSERKER_AXE},
		{"name": "Berserker Axe (Greataxe)", "type": "Weapon", "rarity": "rare", "attune": true, "base": "Greataxe", "mods": [["bonus", "magic", 1]], "words": BERSERKER_AXE},
		{"name": "Berserker Axe (Handaxe)", "type": "Weapon", "rarity": "rare", "attune": true, "base": "Handaxe", "mods": [["bonus", "magic", 1]], "words": BERSERKER_AXE},
	],
	"2024": [
		{"name": "Bead of Nourishment", "type": "Wondrous Item", "rarity": "common", "words": "This flavorless, gelatinous bead dissolves on your tongue and provides as much nourishment as 1 day of Rations."},
		{"name": "Cloak of Invisibility", "type": "Wondrous Item", "rarity": "legendary", "attune": true, "weight": 1, "charges": 3, "reset": "regains 1d3 expended charges daily at dawn", "words": "This cloak has 3 charges and regains 1d3 expended charges daily at dawn. While wearing the cloak, you can take a Magic action to pull its hood over your head and expend 1 charge to give yourself the Invisible condition for 1 hour. The effect ends early if you pull the hood down (no action required) or cease wearing the cloak."},
		{"name": "Elixir of Health", "type": "Potion", "rarity": "rare", "weight": 0.5, "words": "When you drink this potion, you are cured of all magical contagions. In addition, the following conditions end on you: Blinded, Deafened, Paralyzed, and Poisoned.\n\nThe clear, red liquid has tiny bubbles of light in it."},
		{"name": "Energy Bow (Longbow)", "type": "Weapon", "rarity": "very rare", "attune": true, "base": "Longbow", "mods": [["bonus", "magic", 1]], "words": ENERGY_BOW},
		{"name": "Energy Bow (Shortbow)", "type": "Weapon", "rarity": "very rare", "attune": true, "base": "Shortbow", "mods": [["bonus", "magic", 1]], "words": ENERGY_BOW},
		{"name": "Gloves of Thievery", "type": "Wondrous Item", "rarity": "uncommon", "weight": 1, "words": "These gloves are imperceptible while worn. While wearing them, you gain a +5 bonus to Dexterity (Sleight of Hand) checks."},
		{"name": "Hat of Many Spells", "type": "Wondrous Item", "rarity": "very rare", "attune": "Requires Attunement by a Wizard", "weight": 1, "words": "This pointed hat has the following properties.\n\nSpellcasting Focus. While holding the hat, you can use it as a Spellcasting Focus for your Wizard spells. Any spell you cast using the hat gains a special Somatic component: you must reach into the hat and \"pull\" the spell out of it.\n\nUnknown Spell. While holding the hat, you can try to cast a level 1+ spell you don't know. The spell must be on the Wizard spell list, it must be of a level you can cast, and it can't have Material components costing more than 1,000 GP. Once you decide on the spell, you must expend a spell slot of the spell's level. Then, to determine whether you cast the spell, make an Intelligence (Arcana) check (DC 10 plus the spell's level). On a successful check, you cast the spell using its normal casting time, and you can't use this property again until you finish a Short or Long Rest. On a failed check, you fail to cast the spell and a random effect occurs instead, determined by rolling on the following table. Any spell you cast from the hat uses your spell save DC and spell attack bonus.\n\n1d100 · Effect\n01–50 · You cast a random spell determined by rolling 1d10: on a 1, Enlarge/Reduce (enlarge effect); on a 2, Enlarge/Reduce (reduce effect); on a 3, Faerie Fire; on a 4, Fireball; on a 5, Gust of Wind; on a 6, Invisibility (cast on yourself); on a 7, Lightning Bolt; on an 8, Phantasmal Force; on a 9, Polymorph; on a 10, Stinking Cloud.\n51–55 · You have the Stunned condition until the end of your next turn, believing something awesome just happened.\n56–60 · A harmless swarm of butterflies fills a 10-foot Cube within 30 feet of yourself. The swarm disperses after 1 minute.\n61–65 · You pull a nonmagical object out of the hat. Roll 1d4 to determine the object: on a 1, a vial of Acid; on a 2, a flask of Alchemist's Fire; on a 3, a Crowbar; on a 4, a lit Torch.\n66–70 · You suffer a bout of \"magic sickness\" and have the Poisoned condition for 1 hour.\n71–75 · You have the Petrified condition until the end of your next turn.\n76–80 · You pull a nonmagical object out of the hat. Roll 1d4 to determine the object: on a 1, a Dagger; on a 2, a Rope with a Grappling Hook tied to one end; on a 3, a bag of Caltrops; on a 4, a gem worth 50 GP.\n81–85 · A creature appears in an unoccupied space as close to you as possible. The creature isn't under your control and acts as it normally would, and it disappears after 1 hour or when it drops to 0 Hit Points. Roll 1d4 to determine the creature: on a 1, a Camel; on a 2, a Constrictor Snake; on a 3, an Elephant; on a 4, a Mule.\n86–90 · A Hostile Swarm of Bats flies out of the hat, occupies your space, and attacks you.\n91–95 · A vertical, 10-foot-diameter, two-way portal to another plane of existence opens in an unoccupied space within 30 feet of you and remains open until the end of your next turn. The GM determines where it leads.\n96–00 · You pull a magic item out of the hat. Roll 1d6 to determine the item's rarity: on a 1–3, Common; on a 4–5, Uncommon; on a 6, Rare. The GM chooses the item, which disappears after 1 hour if it's not consumed or destroyed before then."},
		{"name": "Potion of Invulnerability", "type": "Potion", "rarity": "rare", "weight": 0.5, "words": "For 1 minute after you drink this potion, you have Resistance to all damage.\n\nThis potion's syrupy liquid looks like liquefied iron."},
		{"name": "Potion of Longevity", "type": "Potion", "rarity": "very rare", "weight": 0.5, "words": "When you drink this potion, your physical age is reduced by 1d6 + 6 years, to a minimum of 13 years. Each time you subsequently drink a Potion of Longevity, there is 10 percent cumulative chance that you instead age by 1d6 + 6 years.\n\nSuspended in this amber liquid is a tiny heart that, against all reason, is still beating. These ingredients vanish when the potion is opened."},
		{"name": "Potion of Vitality", "type": "Potion", "rarity": "very rare", "weight": 0.5, "words": "When you drink this potion, it removes any Exhaustion levels you have and ends the Poisoned condition on you. For the next 24 hours, you regain the maximum number of Hit Points for any Hit Point Die you spend.\n\nThis potion's crimson liquid regularly pulses with dull light, calling to mind a heartbeat."},
		{"name": "Quarterstaff of the Acrobat", "type": "Weapon", "rarity": "very rare", "attune": true, "base": "Quarterstaff", "mods": [["bonus", "magic", 2]], "words": "You have a +2 bonus to attack rolls and damage rolls made with this magic weapon.\n\nWhile holding this weapon, you can cause it to emit green Dim Light out to 10 feet, either as a Bonus Action or after you roll Initiative, or you can extinguish the light as a Bonus Action.\n\nWhile holding this weapon, you can take a Bonus Action to alter its form, turning it into a 6-inch rod (for ease of storage) or a 10-foot pole, or reverting it a Quarterstaff; the weapon will elongate only as far as the surrounding space allows.\n\nIn certain forms, the weapon has the following additional properties.\n\nAcrobatic Assist (Quarterstaff and 10-Foot Pole Forms Only). While holding this weapon, you have Advantage on Dexterity (Acrobatics) checks.\n\nAttack Deflection (Quarterstaff Form Only). When you are hit by an attack while holding the weapon, you can take a Reaction to twirl the weapon around you, gaining a +5 bonus to your Armor Class against the triggering attack, potentially causing the attack to miss you. You can't use this property again until you finish a Short or Long Rest.\n\nRanged Weapon (Quarterstaff Form Only). This weapon has the Thrown property with a normal range of 30 feet and a long range of 120 feet. Immediately after you make a ranged attack with the weapon, it flies back to your hand."},
		{"name": "Rod of Resurrection", "type": "Rod", "rarity": "legendary", "attune": true, "weight": 2, "charges": 5, "reset": "regains 1 expended charge daily at dawn", "words": "The rod has 5 charges. While you hold it, you can cast one of the following spells from it: Heal (expends 1 charge) or Resurrection (expends 5 charges).\n\nThe rod regains 1 expended charge daily at dawn. If you expend the last charge, roll 1d20. On a 1, the rod disappears in a harmless burst of radiance."},
		{"name": "Sending Stones", "type": "Wondrous Item", "rarity": "uncommon", "weight": 1, "words": "Sending Stones come in pairs, with each stone carved to match the other so the pairing is easily recognized. While you touch one stone, you can cast Sending from it. The target is the bearer of the other stone. If no creature bears the other stone, you know that fact as soon as you use the stone, and you don't cast the spell.\n\nOnce Sending is cast using either stone, the stones can't be used again until the next dawn. If one of the stones in a pair is destroyed, the other one becomes nonmagical."},
		{"name": "Sentinel Shield", "type": "Armor", "rarity": "uncommon", "base": "Shield", "words": "While holding this Shield, you have Advantage on Initiative rolls and Wisdom (Perception) checks. The Shield is emblazoned with a symbol of an eye."},
		{"name": "Shield of the Cavalier", "type": "Armor", "rarity": "very rare", "attune": true, "base": "Shield", "mods": [["bonus", "armor-class", 2]], "words": "While holding this Shield, you have a +2 bonus to Armor Class. This bonus is in addition to the Shield's normal bonus to AC.\n\nThe Shield has the following additional properties that you can use while holding it.\n\nForceful Bash. When you take the Attack action, you can make one of the attack rolls using the Shield against a target within 5 feet of yourself. Apply your Proficiency Bonus and Strength modifier to the attack roll. On a hit, the Shield deals Force damage to the target equal to 2d6 + 2 plus your Strength modifier, and if the target is a creature, you can push it up to 10 feet directly away from yourself. If the creature is your size or smaller, you can also knock it down, giving it the Prone condition.\n\nProtective Field. As a Reaction, when you or an ally you can see within 5 feet of you is targeted by an attack or makes a saving throw against an area of effect, you can use the Shield to create an immobile 5-foot Emanation originating from you. When the Emanation appears, any creatures or objects not fully contained within it are pushed into the nearest unoccupied spaces outside it. The attack or area of effect that triggered the Reaction has no effect on creatures and objects inside the Emanation, which lasts as long as you maintain Concentration, up to 1 minute. Nothing can pass into or out of the Emanation. A creature or object inside the Emanation can't be damaged by attacks or effects originating from outside, nor can a creature inside the Emanation damage anything outside it. Once this property is used, it can't be used again until the next dawn."},
		{"name": "Thunderous Greatclub", "type": "Weapon", "rarity": "very rare", "attune": true, "base": "Greatclub", "mods": [["set", "strength-score", 20]], "words": "While you are attuned to this magic weapon, your Strength is 20 unless your Strength is already equal to or greater than that score. The weapon deals an extra 1d8 Thunder damage to any creature it hits and an extra 3d8 Thunder damage to objects it hits that aren't being worn or carried.\n\nThe weapon has the following additional properties.\n\nClap of Thunder. As a Magic action, you can strike the weapon against a hard surface to create a loud clap of thunder audible out to 300 feet. You also create a 30-foot Cone of thunderous energy. Each creature in the Cone must succeed on a DC 15 Strength saving throw or have the Prone condition. Nonmagical objects in the Cone that aren't being worn or carried take 3d8 Thunder damage.\n\nEarthquake. As a Magic action, you can strike the weapon against the ground to create an intense seismic disturbance in a 50-foot-radius circle centered on the point of impact. Structures in contact with the ground in that area take 50 Bludgeoning damage, and each creature on the ground in that area must succeed on a DC 20 Dexterity saving throw or have the Prone condition. If that creature is also concentrating, it must succeed on a DC 20 Constitution saving throw, or its Concentration is broken. In addition, you can cause a 30-foot-deep, 10-foot-wide fissure to open up on the ground anywhere in the area. Any creature on a spot where the fissure opens must make a DC 20 Dexterity saving throw, falling into the fissure on a failed save or moving with the fissure's edge on a successful one. Any structure on a spot where the fissure opens collapses into the fissure. Once you use this property, it can't be used again until the next dawn."},
	],
}
# 2024's Ioun Stones, one of each: what they all say, then [the stone, rarity, its own words].
const IOUN_2024 := "Roughly marble sized, Ioun Stones are named after Ioun, a god of knowledge and prophecy revered on some worlds. Many types of Ioun Stones exist, each type a distinct combination of shape and color.\n\nWhen you take a Magic action to toss an Ioun Stone into the air, the stone orbits your head at a distance of 1d3 feet, conferring its benefit to you while doing so. You can have up to three Ioun Stones orbiting your head at the same time.\n\nEach Ioun Stone orbiting your head is considered to be an object you are wearing. The orbiting stone avoids contact with other creatures and objects, adjusting its orbit to avoid collisions and thwarting all attempts by other creatures to attack or snatch it.\n\nAs a Utilize action, you can seize and stow any number of Ioun Stones orbiting your head. If your Attunement to an Ioun Stone ends while it's orbiting your head, the stone falls as though you had dropped it.\n\n"
const IOUNS_2024 := [
	["Absorption", "very rare", "While this pale lavender ellipsoid orbits your head, you can take a Reaction to cancel a spell of level 4 or lower cast by a creature you can see. A canceled spell has no effect, and any resources used to cast it are wasted. Once the stone has canceled 20 levels of spells, it burns out, turns dull gray, and loses its magic."],
	["Agility", "very rare", "Your Dexterity increases by 2, to a maximum of 20, while this deep-red sphere orbits your head."],
	["Awareness", "rare", "While this dark-blue rhomboid orbits your head, you have Advantage on Initiative rolls and Wisdom (Perception) checks."],
	["Fortitude", "very rare", "Your Constitution increases by 2, to a maximum of 20, while this pink rhomboid orbits your head."],
	["Greater Absorption", "legendary", "While this marbled lavender and green ellipsoid orbits your head, you can take a Reaction to cancel a spell of level 8 or lower cast by a creature you can see. A canceled spell has no effect, and any resources used to cast it are wasted. Once the stone has canceled 20 levels of spells, it burns out, turns dull gray, and loses its magic."],
	["Insight", "very rare", "Your Wisdom increases by 2, to a maximum of 20, while this incandescent blue sphere orbits your head."],
	["Intellect", "very rare", "Your Intelligence increases by 2, to a maximum of 20, while this marbled scarlet and blue sphere orbits your head."],
	["Leadership", "very rare", "Your Charisma increases by 2, to a maximum of 20, while this marbled pink and green sphere orbits your head."],
	["Mastery", "legendary", "Your Proficiency Bonus increases by 1 while this pale green prism orbits your head."],
	["Protection", "rare", "You gain a +1 bonus to Armor Class while this dusty-rose prism orbits your head."],
	["Regeneration", "legendary", "You regain 15 Hit Points at the end of each hour this pearly white spindle orbits your head if you have at least 1 Hit Point."],
	["Reserve", "rare", "This vibrant purple prism stores spells cast into it, holding them until you use them. The stone can store up to 4 levels of spells at a time. When found, it contains 1d4 levels of stored spells chosen by the GM.\n\nAny creature can cast a spell of level 1 through 4 into the stone by touching it as the spell is cast. The spell has no effect, other than to be stored in the stone. If the stone can't hold the spell, the spell is expended without effect. The level of the slot used to cast the spell determines how much space it uses.\n\nWhile this stone orbits your head, you can cast any spell stored in it. The spell uses the slot level, spell save DC, spell attack bonus, and spellcasting ability of the original caster but is otherwise treated as if you cast the spell. The spell cast from the stone is no longer stored in it, freeing up space."],
	["Strength", "very rare", "Your Strength increases by 2, to a maximum of 20, while this pale blue rhomboid orbits your head."],
	["Sustenance", "rare", "You don't need to eat or drink while this clear spindle orbits your head."],
]
const IOUN_MODS := {"Agility": "dexterity-score", "Fortitude": "constitution-score", "Insight": "wisdom-score", "Intellect": "intelligence-score",
	"Leadership": "charisma-score", "Strength": "strength-score"}

# _gone: what it takes off the list, for loot an older app or a DM saved under that name (find).
static var _gone := {}  # year: [the entries]
static func _fixed(list: Array, year: String, texts: Dictionary) -> Array:
	var out := []
	_gone[year] = []
	var more: Array = MISSING[year]
	if year == "2024":
		more = more + IOUNS_2024.map(func(x): return {"name": "Ioun Stone (%s)" % x[0], "type": "Wondrous Item", "rarity": x[1], "attune": true, "weight": 1,
			"mods": [["bonus", IOUN_MODS[x[0]], 2]] if IOUN_MODS.has(x[0]) else ([["bonus", "armor-class", 1]] if x[0] == "Protection" else []),
			"words": IOUN_2024 + "%s (%s). %s" % [x[0], str(x[1]).capitalize(), x[2]]})
	for m0 in list + more:
		var m: Dictionary = m0.duplicate()
		var n := str(m.get("name", ""))
		if year == "2014" and n == "Ioun Stone (Absorption)" and str(texts.get(str(m.get("text", "")), "")).contains("Fortitude ("):
			m["name"] = "Ioun Stone (Fortitude)"
			var ab: Dictionary = m.duplicate()
			ab["name"] = "Ioun Stone (Absorption)"
			ab.erase("mods")
			ab["text"] = "ioun-absorption"
			out.append(ab)
		elif year == "2024" and n == "Winged Boots" and not m.has("charges"):
			m["charges"] = 4
			m["reset"] = "regains 1d4 expended charges daily at dawn"
		elif year == "2024" and n == "Periapt of Health" and not m.has("charges"):
			m["charges"] = 1
			m["reset"] = "can't be used again until the next dawn"
		# The item sweep, 2026-12-17 (each against the item's own text): magic ammunition is used up
		# (2024's was typed Weapon: no "Use one"); these need attunement; the Rod of Alertness's +1 is
		# only inside its aura, 10 minutes once a dawn, not while you carry it.
		if year == "2024" and m.get("type") == "Weapon" and n.begins_with("Ammunition"):
			m["type"] = "Ammunition"
		if ATTUNE_FIX.get(year, []).has(n):
			m["attune"] = true
		if year == "2024" and (n.begins_with("Holy Avenger") or n.begins_with("Wand of the War Mage")):  # Open5e's say only that they need it
			m["attune"] = "Requires Attunement by a %s" % ("Paladin" if n.begins_with("Holy") else "Spellcaster")
		if n == "Rod of Alertness":
			m.erase("mods")
		if year == "2014" and n == "Potion of Fire Giant Strength":
			m["type"] = "Potion"
		# A review, 2026-12-22: Open5e types 2014's Mithral Armor (Half Plate) a Weapon; these have
		# charges their text gives ("They have 3 charges", "starts with 36 charges", "can be used ten times").
		if n.begins_with("Mithral Armor"):
			m["type"] = "Armor"
		if not m.has("charges"):
			var ch_fix: Array = CHARGES_FIX.get(year + "|" + n, CHARGES_FIX.get(n, []))
			if ch_fix.size():
				m["charges"] = ch_fix[0]
				if ch_fix[1] != "":
					m["reset"] = ch_fix[1]
		# "can also be used as a magic quarterstaff" (2014, these two); 2024: "Unless its description notes otherwise, a
		# staff can be used as a nonmagical Quarterstaff". The rod: "a magic mace that grants a +3 bonus" (both).
		if not m.has("base") and (n in ["Staff of Charming", "Staff of Withering"] or (year == "2024" and m.get("type") == "Staff")):
			m["base"] = "Quarterstaff"
		elif n == "Rod of Lordly Might":
			m["base"] = "Mace"
			m["mods"] = [["bonus", "magic", 3]]
		if RARITY_FIX[year].has(n):
			m["rarity"] = RARITY_FIX[year][n]
		if year == "2014":
			if NO_ATTUNE.has(n):
				m.erase("attune")
			# "any sword": the Scimitar too; "any sword that deals slashing damage": not the Shortsword.
			if n in ["Sword of Sharpness (Shortsword)", "Vorpal Sword (Shortsword)"]:
				_gone[year].append(m)
				continue
			if n.ends_with(" (Shortsword)") and n.trim_suffix(" (Shortsword)") in ANY_SWORD:
				out.append(m.merged({"name": n.replace("Shortsword", "Scimitar"), "base": "Scimitar"}, true))
			if n.begins_with("Spell Scroll"):
				var t := str(texts.get(str(m.get("text", "")), ""))
				m["words"] = SCROLL_2014 + t.substr(maxi(0, t.find("\n\n"))).replace(" Once the spell is cast, the words on the scroll fade, and the scroll itself crumbles to dust.", "")
		else:
			if m.get("base") == "Dart":  # (Open5e has 1 lb: a Dart weighs a quarter)
				m["weight"] = 0.25
			if m.get("type") == "Armor" and ARMOR_2024.has(n.right(2)) and not n.begins_with("Shield"):
				m["rarity"] = ARMOR_2024[n.right(2)]
			# "Any melee weapon": no bow, sling, blowgun, firearm or Dart.
			if (n.begins_with("Defender (") or n.begins_with("Flame Tongue ")) and WEAPONS.any(func(w): return w[0] == m.get("base") and w[2] == "ranged"):
				_gone[year].append(m)
				continue
			if n == "Dragon Slayer":  # "any simple or martial" weapon, +1 to hit and damage: a row for each, as the others
				for w in WEAPONS:
					if not w[0] in ONLY_2014 and w[1] != "improvised":
						out.append(m.merged({"name": "Dragon Slayer (%s)" % w[0], "base": w[0], "mods": [["bonus", "magic", 1]]}, true))
				_gone[year].append(m)
				continue
			if n == "Horn of Valhalla":  # "Rare (Silver or Brass), Very Rare (Bronze), or Legendary (Iron)": a row for each, as 2014's
				for h in [["Silver", "rare"], ["Brass", "rare"], ["Bronze", "very rare"], ["Iron", "legendary"]]:
					out.append(m.merged({"name": "%s (%s)" % [n, h[0]], "rarity": h[1]}, true))
				_gone[year].append(m)
				continue
			if n == "Spell Scroll":
				m["words"] = SCROLL_2024
			elif n == "Mysterious Deck":
				m["words"] = str(texts.get(str(m.get("text", "")), "")).replace("\n\nEuryale. ", "\n\n%s\n\nEuryale. " % DONJON)
			elif n.ends_with("(Ebony Fly)"):
				m["words"] = str(texts.get(str(m.get("text", "")), "")).replace("HP 15 (3d10 + 3)", "HP 19 (3d10 + 3)")
			elif n.ends_with("(Obsidian Stead)"):
				m["name"] = n.replace("Stead", "Steed")
		out.append(m)
		# SRD 5.2 has the stronger healing potions only in Potions of Healing's table (Open5e's
		# srd-2024 "Potions of Healing"), so a 2024 character given one from loot got the common one.
		if year == "2024" and n == "Potion of Healing":
			texts["potions-of-healing-2024"] = HEALING_2024
			for v in [["Greater", "uncommon"], ["Superior", "rare"], ["Supreme", "very rare"]]:
				out.append({"name": "Potion of Healing (%s)" % v[0], "type": "Potion", "rarity": v[1], "weight": 0.5, "text": "potions-of-healing-2024"})
	return out

const HEALING_2024 := "You regain Hit Points when you drink this potion. The number of Hit Points depends on the potion's rarity, as shown in the table below.\n\nWhatever its potency, the potion's red liquid glimmers when agitated.\n\nPotions of Healing (table)\n\nPotion · HP Regained · Rarity\nPotion of Healing · 2d4 + 2 · Common\nPotion of Healing (greater) · 4d4 + 4 · Uncommon\nPotion of Healing (superior) · 8d4 + 8 · Rare\nPotion of Healing (supreme) · 10d4 + 20 · Very Rare"

const ATTUNE_FIX := {"2014": ["Hammer of Thunderbolts"], "2024": ["Armor of Resistance (Hide Armor)",
	"Armor of Resistance (Ring Mail)", "Armor of Resistance (Splint)", "Armor of Vulnerability (Padded Armor)"]}

# Charges Open5e leaves out, by the item's text: "year|name" (or the name, both years) -> [charges,
# how they come back ("" : they don't)]. Each year's own text: 2024's Cube of Force is 10 and 1d6.
const CHARGES_FIX := {
	"Pipes of Haunting": [3, "regain 1d3 expended charges daily at dawn"],
	"Pipes of the Sewers": [3, "regain 1d3 expended charges daily at dawn"],
	"2014|Cube of Force": [36, "regains 1d20 expended charges daily at dawn"],
	"2024|Cube of Force": [10, "regains 1d6 expended charges daily at dawn"],
	"Chime of Opening": [10, ""],  # "can be used ten times. After the tenth time, it cracks"
}

const MAGIC_FILE := "res://data/srd_magic_items.json"
static var _magic := {}  # the file, read once
static var _lists := {}  # "2014"/"2024" -> every entry, built once

static func _magic_data() -> Dictionary:
	if _magic.is_empty():
		var f := FileAccess.open(MAGIC_FILE, FileAccess.READ)
		var d = JSON.parse_string(f.get_as_text()) if f != null else null
		_magic = d if d is Dictionary else {"2014": [], "2024": [], "texts": {}}
	return _magic

# Every entry as the fields Play.add_item takes, plus "line" (the suggestion's second line), for a
# character playing by `year`'s rules ("2014" or "2024"). Kept and shared: copy an entry before
# changing it (find() and search() give copies).
static func all(year := "2014") -> Array:
	year = "2024" if year == "2024" else "2014"
	if _lists.has(year):
		return _lists[year]
	var out := []
	var bases := {}
	for w0 in WEAPONS:
		var w: Array = WEAPONS_2024.get(w0[0], w0) if year == "2024" else w0
		var d := "%s %s" % [w[3], str(w[4]).to_lower()] if w[3] != "" else "no damage"
		if w[8] != "":
			d += " (%s two-handed)" % w[8]
		if w[0] in (ONLY_2024 if year == "2014" else ONLY_2014):
			continue
		if year == "2024" and MASTERY.has(w[0]):
			d += " · mastery " + str(MASTERY[w[0]])
		var e := {"name": w[0], "weight": float(w[5]), "type": "Weapon", "line": "%s weapon · %s · %s lb · %s" % [w[1], d, _lb(w[5]), w[6]],
			"weapon": {"category": w[1], "attack": w[2], "baseType": w[0], "damage": w[3] if w[3] != "" else null, "damageType": w[4] if w[4] != "" else null, "properties": w[7],
				"range": w[9] if w[9] > 0 else null, "longRange": w[10] if w[10] > 0 else null, "versatile": w[8] if w[8] != "" else null}}
		out.append(e)
		bases[w[0]] = e
	for a in ARMOR:
		var ac: String = ("+%d AC" % a[2]) if a[1] == "shield" else ("AC %d" % a[2])
		var e := {"name": a[0], "weight": float(a[3]), "type": "Armor", "line": "%s · %s · %s lb · %s" % ["shield" if a[1] == "shield" else a[1] + " armor", ac, _lb(a[3]), a[4]],
			"armor": {"type": a[1], "ac": a[2], "strength": a[5], "stealthDisadvantage": a[6]}}
		out.append(e)
		bases[a[0]] = e
	for g in GEAR.filter(func(x): return not x[0] in (ONLY_2024 if year == "2014" else ONLY_2014)) + (GEAR_2024 if year == "2024" else []):
		var box: bool = str(g[3]).begins_with("holds")
		var bits := ["%s lb" % _lb(g[1]), g[2]]
		if g[3] != "":
			bits.insert(0, g[3])
		out.append({"name": g[0], "weight": float(g[1]), "type": "Gear", "line": " · ".join(bits), "isContainer": box, "contentsWeight": 1.0})
		if g[0] == "Healer's Kit":  # its ten uses, counted; no rest brings them back
			out[-1].merge({"charges": KIT_USES, "reset": "other"})
	for pz in POISONS if year == "2014" else POISONS_2024:
		out.append({"name": pz[0], "weight": 0.0, "type": "Poison", "line": "poison (%s) · %s" % [pz[2], pz[1]],
			"description": str(pz[3]) + ("\n\n" + str(POISON_HOW_2024[pz[2]]) if year == "2024" else "")})
	for pk in PACKS:
		var row: Array = PACKS[pk].get(year, PACKS[pk]["2014"])
		out.append({"name": pk, "weight": float(row[1]), "type": "Gear", "line": "equipment pack · %s lb · %s" % [_lb(row[1]), row[0]],
			"description": "Has %s." % row[2]})
	var md := _magic_data()
	if not md.get("texts", {}).has("ioun-absorption"):
		var ioun := ""
		for m in md.get("2014", []):
			if str(m.get("name", "")) == "Ioun Stone (Agility)":
				ioun = str(md.texts.get(str(m.get("text", "")), "")).split("Agility (")[0]
		md.texts["ioun-absorption"] = ioun + IOUN_ABSORPTION
	for m in _fixed(md.get(year, []), year, md.get("texts", {})):  # only the character's own year (the user, 2026-12-12)
		if str(m.get("name", "")) != "":
			out.append(_magic_entry(m, year, md.get("texts", {}), bases))
	_gone[year] = _gone[year].map(func(m): return _magic_entry(m, year, md.get("texts", {}), bases))
	_lists[year] = out
	return out

# One magic item of srd_magic_items.json as an entry: from its base weapon or armour (a +1
# Longsword attacks like a longsword), its text as the item's description.
static func _magic_entry(m: Dictionary, y: String, texts: Dictionary, bases: Dictionary) -> Dictionary:
	var name := str(m.name)
	var kind := str(m.get("type", "Wondrous Item"))
	var att = m.get("attune", false)
	var needs: bool = att is String or att == true  # true, or who may: "by a wizard"
	var rarity := str(m.get("rarity", ""))
	var base: Dictionary = bases.get(str(m.get("base", "")), {})
	var wt := float(m.get("weight", 0))
	var lb: Array = MAGIC_LB.get(name, [])
	if wt <= 0.0 and lb.size():
		wt = float(lb[0])
	if wt <= 0.0 and not base.is_empty():
		wt = float(base.weight)
	var it := {"name": name, "weight": wt, "type": kind, "magic": true, "rarity": rarity, "requiresAttunement": needs,
		"description": str(m.get("words", texts.get(str(m.get("text", "")), ""))), "rules": y}
	var by := ""
	if att is String and str(att) != "":  # "by a druid" (core/attune.gd)
		by = str(att).to_lower().trim_prefix("requires ").trim_prefix("attunement ")
		it["attuneBy"] = by
	for k in ["weapon", "armor"]:
		if base.has(k):
			it[k] = base[k].duplicate(true)
	if name.begins_with("Mithral") and it.get("armor") is Dictionary:  # no Strength need, no Stealth disadvantage
		it.armor["strength"] = 0
		it.armor["stealthDisadvantage"] = false
	var n := int(m.get("charges", 0))
	if n > 0:
		it["charges"] = n
		it["resetText"] = str(m.get("reset", ""))
		it["reset"] = "dawn" if str(m.get("reset", "")) != "" else "other"
	var mods := []
	for b in m.get("mods", []):
		mods.append({"type": b[0], "subType": b[1], "value": b[2], "requiresAttunement": needs, "ability": null, "dice": null,
			"restriction": null, "source": name, "from": name})
	if mods.size():
		it["modifiers"] = mods
	if lb.size() and float(lb[1]) >= 0.0:
		it["isContainer"] = true
		it["contentsWeight"] = float(lb[1])
	var bits := [("%s %s" % [rarity, kind.to_lower()]).strip_edges()]
	if not base.is_empty():  # what it's made from: "1d8 slashing", "AC 16"
		bits.append(str(base.line).split(" · ")[1])
	if needs:
		bits.append("attunement" + (" " + by if by != "" else ""))
	if n > 0:
		bits.append("%d charges" % n)
	if wt > 0.0:
		bits.append("%s lb" % _lb(wt))
	it["line"] = " · ".join(bits)
	return it

static func _lb(x) -> String:
	var f := float(x)
	return str(int(f)) if f == floorf(f) else str(f)

# The entry named `name` (any case), a copy, or {}.
static func find(name: String, year := "2014") -> Dictionary:
	var n := name.strip_edges().to_lower()
	for e in all(year):
		if str(e.name).to_lower() == n:
			return e.duplicate(true)
	# Under a name the list had before (section 13): an old loot row, still with its text and numbers.
	if n.ends_with("(obsidian stead)"):
		return find(n.replace("stead", "steed"), year)
	for e in _gone.get(year, []):
		if str(e.name).to_lower() == n:
			return e.duplicate(true)
	# The other year's rope, from the DM's loot or an older app: this year's numbers under its own name.
	if (n.begins_with("rope, ") and year == "2024") or (n == "rope" and year == "2014"):
		return find("Rope" if year == "2024" else "Rope, hempen (50 feet)", year).merged({"name": name}, true)
	return {}

# What one of these sells for, in cp: half its price, a gem or another valuable ("Pearl (100 gp)") all of it (SRD 5.1
# page 62, 5.2.1 page 89). 0 for none: a magic item, ammunition (kept by the piece, priced by the bundle), one the
# rules have no price for. The one magic item in both years' gear table is the Potion of Healing, 50 gp.
static func sells_for(it: Dictionary, year := "2014") -> int:
	var n := str(it.get("name", ""))
	if n.to_lower() == "potion of healing":
		return 2500
	var m := RegEx.create_from_string("([\\d,]+) (pp|gp|ep|sp|cp)$").search(str(find(n, year).get("line", ""))) if not it.get("magic", false) else null
	if m == null or ["arrow", "crossbow bolt", "sling bullet", "firearm bullet", "blowgun needle"].any(func(a): return n.to_lower().begins_with(a)):
		return 0
	var cp := m.get_string(1).replace(",", "").to_int() * int({"pp": 1000, "gp": 100, "ep": 50, "sp": 10, "cp": 1}[m.get_string(2)])
	return cp if RegEx.create_from_string("\\([\\d,]+ gp\\)$").search(n) != null else cp / 2

# About what a magic item is worth, in gp: 2024's table by rarity (SRD 5.2 page 206), half of it for one that's used
# up, and a weapon's or an armor's own price on top. A scroll is worth twice what scribing it costs (page 103). 0 for
# none: 2014 (its free rules have no such table), an artifact ("priceless"), a rarity nobody said, a thing with a price.
const BY_RARITY := {"common": 100, "uncommon": 400, "rare": 4000, "very rare": 40000, "legendary": 200000}
const SCRIBE := [15, 25, 100, 150, 1000, 1500, 10000, 12500, 15000, 50000]  # by the spell's level

# Its rarity, in lower case; 2024's Potion of Giant Strength goes by its giant ("Rarity Varies").
const GIANT_RARITY := {"hill": "uncommon", "frost": "rare", "stone": "rare", "fire": "rare", "cloud": "very rare", "storm": "legendary"}

static func rarity_of(it: Dictionary, year := "2014") -> String:
	var n := str(it.get("name", "")).to_lower()
	var out := str(U.orv(it.get("rarity"), "")).to_lower()
	if out == "" and n.begins_with("potion of giant strength"):
		return str(GIANT_RARITY.get(n.get_slice("(", 1).trim_suffix(")").strip_edges(), "varies"))
	return out if out != "" else str(U.orv(find(str(it.get("name", "")), year).get("rarity"), "")).to_lower()

static func is_ammo(it: Dictionary) -> bool:
	var n := str(it.get("name", "")).to_lower()
	return str(U.orv(it.get("type"), "")).to_lower() == "ammunition" or n.begins_with("ammunition") \
		or ["arrow", "crossbow bolt", "sling bullet", "firearm bullet", "blowgun needle"].any(func(a): return n.begins_with(a) and not n.begins_with("arrow-") or n.contains("+") and n.contains(a) and not n.contains("arrow-"))

static func worth(it: Dictionary, year := "2014") -> int:
	var n := str(it.get("name", ""))
	if year != "2024":
		return 0
	if n.strip_edges().begins_with("Spell Scroll"):
		var IS = load("res://core/item_spells.gd")
		var sp: String = IS.scroll_spell(n, year)
		return 2 * int(SCRIBE[clampi(int(IS.SrdSpells.find(sp, year).get("level", 0)), 0, 9)]) if sp != "" else 0
	var row := find(n, year)
	var gp := int(BY_RARITY.get(rarity_of(it, year), 0))
	if gp == 0:
		return 0
	if is_ammo(it):  # by the piece: "Ten pieces of this ammunition are equivalent in value to a potion of the same rarity"
		return gp / 20
	if is_consumable(it):
		return gp / 2
	var own := ""  # "+1 Armor (Plate Armor)": the armor in its name; a weapon says what it is
	if it.get("weapon") is Dictionary:
		own = str(U.orv(it.weapon.get("baseType"), ""))
	elif it.get("armor") is Dictionary or str(row.get("type", "")) == "Armor":
		for w in [n, str(row.get("base", ""))]:  # "Adamantine Armor (Plate)"; an Armor of Invulnerability's is its base
			for a in ARMOR:
				if (own == "" or w == n) and w.to_lower().contains(str(a[0]).to_lower().trim_suffix(" armor")) and str(a[0]).trim_suffix(" Armor").length() > own.trim_suffix(" Armor").length():
					own = str(a[0])
	return gp + (2 * sells_for({"name": own}, year) / 100 if own != "" else 0)

# "4,000"
static func thousands(n: int) -> String:
	return RegEx.create_from_string("(\\d)(?=(\\d{3})+$)").sub(str(n), "$1,", true)

# The app's own name for what a DM typed, or "": "long sword" is Longsword, "potions of healing" Potion
# of Healing, "acid" Acid (vial). Spaces, case, hyphens and a plural s don't count (the user, 2026-12-14:
# three of five typed loot rows had no picture and would have come with no stats). The year's own
# names first: "Flame Tongue Longsword" is itself in 2024 and Flame Tongue (Longsword) in 2014
# (Antigravity, batch 8: a 2024 player was given the 2014 name, which has no stats in 2024).
static var _keys := {}  # year: {key: name}

static func known(typed: String, year := "2014") -> String:
	year = "2024" if year == "2024" else "2014"
	var k := _key(typed)
	if k.length() < 2:
		return ""
	if not _keys.has(year):
		_keys[year] = _keys_of(year)
	var keys: Dictionary = _keys[year]
	for c in [k, k.trim_suffix("s"), k.trim_suffix("es")]:
		if keys.has(c):
			return keys[c]
	var of := k.find("sof")  # "potionsofhealing": the plural before "of"
	if of > 0 and keys.has(k.substr(0, of) + k.substr(of + 1)):
		return keys[k.substr(0, of) + k.substr(of + 1)]
	return ""

# The year's names, then the other year's, each by its key. "Acid (vial)" is "acid" too, but only
# when it's the one name before "(": "belt of giant strength" is one of six, so it isn't made the
# first of them (Antigravity, batch 8), and "1d4 arrows" are arrows, not 1d4 bundles of 20.
static func _keys_of(year: String) -> Dictionary:
	var out := {}
	for y in [year, "2024" if year == "2014" else "2014"]:
		var before := {}  # "acid": the names starting "Acid ("
		for e in all(y):
			var nm := str(e.name)
			if not out.has(_key(nm)):
				out[_key(nm)] = nm
			var cut := nm.find("(")
			if cut > 0:
				var lk := _key(nm.substr(0, cut))
				if not before.has(lk):
					before[lk] = []
				if not (nm in before[lk]):
					before[lk].append(nm)
		for lk in before:
			var only: String = before[lk][0]
			if before[lk].size() == 1 and not out.has(lk) and not only.substr(only.find("(") + 1).trim_suffix(")").is_valid_int():
				out[lk] = only
	return out

static func _key(s: String) -> String:
	var out := ""
	for ch in s.to_lower().replace("armour", "armor"):  # the app's words say armour; the rules' names, Armor
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "+":
			out += ch
	return out

# Up to `limit` entries matching the text (copies): names starting with it first, then containing
# it, then having every word of it ("+1 longsword" finds "Longsword, +1").
static func search(q: String, limit := 4, year := "2014") -> Array:
	var needle := q.strip_edges().to_lower()
	if needle.length() < 2:
		return []
	var words := needle.replace(",", " ").split(" ", false)
	var first := []
	var mid := []
	var rest := []
	for e in all(year):
		var n := str(e.name).to_lower()
		if n.begins_with(needle):
			first.append(e)
		elif n.contains(needle):
			mid.append(e)
		elif words.size() > 1:
			var every := true
			for w in words:
				if not n.contains(w):
					every = false
					break
			if every:
				rest.append(e)
	var plus := RegEx.create_from_string(", \\+\\d$")
	var rank := func(e: Dictionary) -> int:  # the plain one, its +1/+2/+3, then "Defender (Longsword)" by how common
		var n := str(e.name).to_lower()
		if n == needle:
			return -1
		if plus.search(n) != null:
			return 50
		var b := str((e.get("weapon", {}) as Dictionary).get("baseType", "")) if e.get("weapon") is Dictionary else ""
		if n.contains("("):
			return COMMON.find(b) if b in COMMON else 60
		return 99
	var out := []
	for grp in [first, mid, rest]:  # by rank, else in the list's order (sort_custom alone isn't stable)
		var keyed := []
		for i in grp.size():
			keyed.append([rank.call(grp[i]) * 10000 + i, grp[i]])
		keyed.sort_custom(func(a, b): return a[0] < b[0])
		out += keyed.map(func(k): return k[1])
	return out.slice(0, limit).map(func(e): return e.duplicate(true))

# What using an item rolls (SRD 5.1). kind: "heal" (hit points regained), "damage", or "harm" (damage to you).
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
	"periapt of health": {"kind": "heal", "roll": "2d4+2", "charged": true},  # 2024's: once a dawn
	"acid (vial)": {"kind": "damage", "roll": "2d6", "type": "acid", "note": "ranged attack, 20 ft"},
	"alchemist's fire (flask)": {"kind": "damage", "roll": "1d4", "type": "fire", "note": "at the start of each of its turns"},
	"holy water (flask)": {"kind": "damage", "roll": "2d6", "roll24": "2d8", "type": "radiant", "note": "fiends and undead"},
	"goodberry": {"kind": "heal", "roll": "1"},  # the spell's (ui/sheet.gd _cast)
	"potion of poison": {"kind": "harm", "roll": "3d6", "roll24": "4d6", "type": "poison", "note": "to you; and a DC 13 CON save or Poisoned, and 3d6 again at the start of each of your turns, 1d6 less for each save made at a turn's end",
		"note24": "to you; and a DC 13 CON save or Poisoned for 1 hour"},
	"restorative ointment": {"kind": "heal", "roll": "2d8+2", "cure": ["Poisoned", "a disease"]},  # 2014: "one dose … regains 2d8 + 2 hit points" (not a potion: by name)
}

# Things used up one at a time (the item pop-up shows "Use one").
const CONSUMABLE := ["potion", "scroll", "rations", "torch", "candle", "oil (flask)", "acid (vial)", "alchemist's fire", "holy water",
	"antitoxin", "poison", "arrows", "crossbow bolts", "sling bullets", "firearm bullets", "blowgun needles", "piton", "chalk", "paper", "parchment",
	"ink", "sealing wax", "soap", "caltrops", "ball bearings",
	# Magic items used up by their text (a review, 2026-12-22): "enough of it for one use", "1d6 + 4
	# pinches", "single-use", "1d6 + 1 ounces", "1d4 pots", "the bead … is destroyed", the tube's contents.
	"dust of disappearance", "dust of dryness", "dust of sneezing and choking", "feather token", "universal solvent",
	"sovereign glue", "marvelous pigments", "bead of force", "bead of nourishment"]

# The roll for using item `it`, or {}: from USES by name, else a potion's text ("regain 2d4 + 2 hit
# points"). Only a potion's: 2014's Ring of Regeneration ("you regain 1d6 hit points every 10 minutes")
# got a Drink button and was used up (a review, 2026-12-22). Another item heals by its text too when the
# free rules don't have it (a homebrew salve; the user's ok, 2026-12-22) and it's one dose, not something
# worn or that goes on healing: _dose.
# year: the character's, for the one whose dice 2024 changed (Holy Water).
static func use_of(it: Dictionary, year := "2014") -> Dictionary:
	var n := str(it.get("name", "")).to_lower()
	if USES.has(n):
		if USES[n].get("charged", false) and not (it.get("charges") is Dictionary):
			return {}  # 2014's Periapt of Health heals nothing
		return USES[n] if year != "2024" or not USES[n].has("roll24") else USES[n].merged({"roll": USES[n].roll24, "note": USES[n].get("note24", USES[n].get("note"))}, true)
	if not is_potion(it) and not _dose(it):
		return {}
	var m := RegEx.create_from_string("regains?\\s+(\\d+d\\d+(?:\\s*\\+\\s*\\d+)?)\\s+hit points").search(str(it.get("description", "")))
	if m != null:
		return {"kind": "heal", "roll": m.get_string(1).replace(" ", "")}
	return {}

static func is_potion(it: Dictionary) -> bool:
	return str(it.get("type", "")).to_lower() == "potion" or str(it.get("name", "")).to_lower().contains("potion")

# An item of the player's own that heals once a use: not worn, wielded or attuned to, nothing in its words
# that heals again and again ("every 10 minutes", "at the start of each of your turns", "each day"), and no
# free rules item, whose healing is known by name (USES).
static func _dose(it: Dictionary) -> bool:
	var text := str(it.get("description", "")).to_lower()
	if not text.contains("hit points") or it.get("weapon") is Dictionary or it.get("armor") is Dictionary or it.get("requiresAttunement", false) == true:
		return false
	if RegEx.create_from_string("\\b((every|each|per) (\\d+|of (your|its|their)|turn|round|minute|hour|day|dawn|morning|night|time|other|short|long)|whenever|daily|at dawn|at the (start|end) of|while (you|wearing|holding))\\b").search(text) != null:
		return false
	var n := str(it.get("name", ""))
	return find(n, "2014").is_empty() and find(n, "2024").is_empty()

static func is_consumable(it: Dictionary) -> bool:
	if not use_of(it).is_empty() and not (it.get("charges") is Dictionary):
		return true
	var n := str(it.get("name", "")).to_lower()
	var ty := str(it.get("type", "")).to_lower()
	if ty in ["potion", "scroll", "ammunition", "poison"]:
		return true
	for c in CONSUMABLE:
		if n.begins_with(c) or (n.contains(" " + c) and not n.contains("against " + c)):  # not the Periapt of Proof against Poison
			return true
	return false
