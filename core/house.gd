# The house rules in words: what each does, and what the free rules say instead (core/table_net.gd
# HOUSE_SRD keeps their values). For the House rules window (ui/house_rules.gd), the table menu's line,
# and the DM's wizard (core/dm_do.gd house_rule, core/dm_tools.gd).
extends RefCounted

# k: the rule; srd: the free rules' way; ways: the table's own, [value, its chip, what it does].
const RULES := [
	{"k": "mon_init", "name": "Enemies' initiative", "srd": "One roll for each kind of enemy: all the goblins go together",
		"ways": [["all", "All together", "One roll for every enemy, with the average of their bonuses. A named NPC still rolls their own"],
			["each", "Each its own", "Every enemy rolls its own, so they're spread through the turn order"]]},
	{"k": "init", "name": "The party goes first", "srd": "Everyone rolls for initiative",
		"ways": [["order", "On", "The players go first, in the party's order. Then the enemies, by their rolls"]]},
	{"k": "potion", "name": "Potions as a bonus action", "srd": "2014: a potion takes the Action. 2024: the bonus action",
		"ways": [["bonus", "On", "The first potion a turn is the bonus action. Another takes the Action"]]},
	{"k": "ammo", "name": "Endless ammunition", "srd": "Each shot takes one: the enemies' on their cards, the players' from their Gear. Half come back after the fight",
		"ways": [["off", "On", "Nobody's arrows, bolts or bullets are counted"]]},
	{"k": "max_hp", "name": "Max hit points at level-up", "srd": "A new level's hit points are rolled, or the average",
		"ways": [["on", "On", "Players may take the most their hit die can give, instead of a roll or the average"]]},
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

# The rules this table plays its own way, by name ("Enemies' initiative: all together").
static func on_now(net) -> Array:
	var out := []
	for r in RULES:
		var w := way(r, net.house_rule(str(r.k)))
		if w.size():
			out.append(str(r.name) + (": " + str(w[1]).to_lower() if r.ways.size() > 1 else ""))
	return out

static func line(net) -> String:
	if net.house_rule("use") == "off":
		return "Off: the game runs by the free rules"
	var l := on_now(net)
	return "None: the game runs by the free rules" if l.is_empty() else ", ".join(l)
