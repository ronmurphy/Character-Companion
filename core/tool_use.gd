extends RefCounted
# What each tool does in 2024 (SRD 5.2, pages 93 and 94): the ability its checks use, what the Utilize action does with
# it and the DC of each, and what it makes. 2014 has no such list ("the DM might ask for" any ability, SRD 5.1 page 78).
# The sheet's card for a tool (ui/sheet.gd _tool_card, from Training on the Skills tab) reads it.

const Rules := preload("res://core/engine.gd")
const Maker := preload("res://core/maker.gd")

# id: [ability, [[what, DC]…], what it makes]. An instrument's and a gaming set's go by their kind.
const ALL := {
	"alchemists-supplies": ["int", [["Identify a substance", 15], ["Start a fire", 15]], "Acid, Alchemist's Fire, Component Pouch, Oil, Paper, Perfume"],
	"brewers-supplies": ["int", [["Detect a poisoned drink", 15], ["Identify alcohol", 10]], "Antitoxin"],
	"calligraphers-supplies": ["dex", [["Write with flourishes that guard against forgery", 15]], "Ink, Spell Scroll"],
	"carpenters-tools": ["str", [["Seal or pry open a door or container", 20]], "Club, Greatclub, Quarterstaff, Barrel, Chest, Ladder, Pole, Portable Ram, Torch"],
	"cartographers-tools": ["wis", [["Draft a map of a small area", 15]], "Map"],
	"cobblers-tools": ["dex", [["Footwear that gives advantage on its wearer's next Acrobatics check", 10]], "Climber's Kit"],
	"cooks-utensils": ["wis", [["Improve food's flavor", 10], ["Detect spoiled or poisoned food", 15]], "Rations"],
	"glassblowers-tools": ["int", [["What a glass object held in the past 24 hours", 15]], "Glass Bottle, Magnifying Glass, Spyglass, Vial"],
	"jewelers-tools": ["int", [["A gem's value", 15]], "Arcane Focus, Holy Symbol"],
	"leatherworkers-tools": ["dex", [["Add a design to a leather item", 10]], "Sling, Whip, Hide, Leather and Studded Leather Armor, Backpack, Crossbow Bolt Case, Map or Scroll Case, Parchment, Pouch, Quiver, Waterskin"],
	"masons-tools": ["str", [["Chisel a symbol or a hole in stone", 10]], "Block and Tackle"],
	"painters-supplies": ["wis", [["Paint something you've seen, so it's recognized", 10]], "Druidic Focus, Holy Symbol"],
	"potters-tools": ["int", [["What a ceramic object held in the past 24 hours", 15]], "Jug, Lamp"],
	"smiths-tools": ["str", [["Pry open a door or container", 20]], "Any melee weapon (not a Club, Greatclub, Quarterstaff or Whip), medium armor (not Hide), heavy armor, Ball Bearings, Bucket, Caltrops, Chain, Crowbar, Firearm Bullets, Grappling Hook, Iron Pot, Iron Spikes, Sling Bullets"],
	"tinkers-tools": ["dex", [["A Tiny item of scrap, which falls apart in 1 minute", 20]], "Musket, Pistol, Bell, Bullseye Lantern, Flask, Hooded Lantern, Hunting Trap, Lock, Manacles, Mirror, Shovel, Signal Whistle, Tinderbox"],
	"weavers-tools": ["dex", [["Mend a tear in clothing", 10], ["Sew a Tiny design", 10]], "Padded Armor, Basket, Bedroll, Blanket, Fine Clothes, Net, Robe, Rope, Sack, String, Tent, Traveler's Clothes"],
	"woodcarvers-tools": ["dex", [["Carve a pattern in wood", 10]], "Club, Greatclub, Quarterstaff, ranged weapons (not a Pistol, Musket or Sling), Arcane Focus, Arrows, Bolts, Druidic Focus, Ink Pen, Needles"],
	"disguise-kit": ["cha", [["Apply makeup", 10]], "Costume"],
	"forgery-kit": ["dex", [["Mimic 10 words or fewer of someone's handwriting", 15], ["Copy a wax seal", 20]], ""],
	"herbalism-kit": ["int", [["Identify a plant", 10]], "Antitoxin, Candle, Healer's Kit, Potion of Healing"],
	"navigators-tools": ["wis", [["Plot a course", 10], ["Find where you are by the stars", 15]], ""],
	"poisoners-kit": ["int", [["Detect a poisoned object", 10]], "Basic Poison"],
	"thieves-tools": ["dex", [["Pick a lock", 15], ["Disarm a trap", 15]], ""],
	"gaming-set": ["wis", [["Tell whether someone is cheating", 10], ["Win the game", 20]], ""],
	"musical-instrument": ["cha", [["Play a known tune", 10], ["Improvise a song", 15]], ""],
}

# Its id by the name a sheet has it under ("Thieves' Tools", "Thieves Tools", "Lute"); "" for one the rules don't name.
static func id_of(name: String) -> String:
	var bare := RegEx.create_from_string("[^a-z]")
	var key := bare.sub(name.to_lower(), "", true)
	for id in Maker.tools() + ["gaming-set", "musical-instrument"]:
		if bare.sub(str(id), "", true) == key or bare.sub(Rules.tool_name(str(id)).to_lower(), "", true) == key:
			return "gaming-set" if id in Maker.GAMES else ("musical-instrument" if id in Maker.KINDS["musical-instrument"] else str(id))
	return ""

# {ab, does: [[what, DC]…], makes}, {} for one that isn't in the list.
static func of(name: String) -> Dictionary:
	var one: Array = ALL.get(id_of(name), [])
	return {} if one.is_empty() else {"ab": one[0], "does": one[1], "makes": one[2]}
