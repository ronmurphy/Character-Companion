# The house rules in words: what each does, and what the free rules say instead (core/table_net.gd
# HOUSE_SRD keeps their values). For the House rules window (ui/house_rules.gd), the table menu's line,
# and the DM's wizard (core/dm_do.gd house_rule, core/dm_tools.gd).
extends RefCounted

# k: the rule; srd: the free rules' way; ways: the table's own, [value, its chip, what it does].
const RULES := [
	{"k": "mon_init", "name": "Enemies' initiative", "srd": "One roll for each kind of enemy: all the goblins go together",
		"ways": [["all", "One d20 for all", "One d20 for every enemy, and each kind adds its own bonus. A named NPC still rolls their own"],
			["each", "Each its own", "Every enemy rolls its own, so they're spread through the turn order"]]},
	{"k": "init", "name": "The party goes first", "srd": "Everyone rolls for initiative",
		"ways": [["order", "On", "The players go first, in the party's order. Then the enemies, by their rolls"]]},
	{"k": "potion", "name": "Potions as a bonus action", "srd": "2014: a potion takes the Action. 2024: the bonus action",
		"ways": [["bonus", "On", "The first potion a turn is the bonus action. Another takes the Action"]]},
	{"k": "ammo", "name": "Endless ammunition", "srd": "Each shot takes one: the enemies' on their cards, the players' from their Gear. Half come back after the fight",
		"ways": [["off", "On", "Nobody's arrows, bolts or bullets are counted"]]},
	{"k": "weight", "name": "Carrying weight", "srd": "Everyone carries up to 15 × their Strength in pounds, coins too. Over that, their speed is 5 feet",
		"ways": [["off", "Not counted", "Nobody's load slows them down"],
			["own", "Each sheet's own", "By the setting on each player's sheet, as D&D Beyond had it"]]},
	{"k": "materials", "name": "Spell materials", "srd": "What has a cost, like Revivify's 300 gp diamond, must be in the caster's Gear, and is used up if the spell says so. A Component Pouch or a focus does for the rest",
		"ways": [["off", "Not needed", "Nobody needs anything to cast a spell"],
			["costly", "Costly ones only", "Only what has a cost, like Revivify's 300 gp diamond, must be in the caster's Gear. Nobody needs a pouch or a focus"]]},
	{"k": "attune", "name": "Worn counts as attuned", "srd": "A magic item that needs attunement does nothing until its owner attunes to it: a short rest each, three items at most",
		"ways": [["on", "On", "What a player wears or holds is attuned by itself, with no limit of three. It ends when they take it off"]]},
	{"k": "max_hp", "name": "Max hit points at level-up", "srd": "A new level's hit points are rolled, or the average",
		"ways": [["on", "On", "Players may take the most their hit die can give, instead of a roll or the average"]]},
	{"k": "hurt", "name": "How hurt they look", "srd": "Only the DM knows how hurt an enemy is",
		"ways": [["on", "On", "The History tells everyone: Bloodied at half their hit points or fewer, Barely standing at a tenth or fewer, or with one left. Never an enemy's numbers"]]},
	{"k": "look", "name": "Everyone looks one way", "srd": "Nobody faces a way: the DM says who notices whom",
		"ways": [["on", "On", "Outside a fight, players and enemies see only what's in front of them (120°). Walking turns them, or their arrow. Behind a player the map is grey, with no monsters. The DM sees where each enemy looks, and is asked when it could see a player"]]},
]

static func way(r: Dictionary, v: String) -> Array:
	for w in r.ways:
		if str(w[0]) == v:
			return w
	return []

# What a rule does now: the table's own way, or the free rules'.
static func does(net, r: Dictionary) -> String:
	var w := way(r, net.house_rule(str(r.k)))
	return str(w[2]) if w.size() else str(r.srd)

# The rules this table plays its own way, by name ("Enemies' initiative: one d20 for all").
static func on_now(net) -> Array:
	var out := []
	for r in RULES:
		var w := way(r, net.house_rule(str(r.k)))
		if w.size():
			out.append(str(r.name) + (": " + str(w[1]).to_lower() if r.ways.size() > 1 else ""))
	return out

# For the DM's screen at home: how many are on.
static func short(net) -> String:
	if net.house_rule("use") == "off":
		return "off: the game runs by the free rules"
	var n := on_now(net).size()
	return "%d of %d on, the rest by the free rules" % [n, RULES.size()] if n else "none on: the game runs by the free rules"

static func line(net) -> String:
	if net.house_rule("use") == "off":
		return "Off: the game runs by the free rules"
	var l := on_now(net)
	return "None: the game runs by the free rules" if l.is_empty() else ", ".join(l)
