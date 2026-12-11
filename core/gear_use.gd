# Adventuring gear that does something in a fight without being a weapon (the user, 2026-12-11:
# "some items don't count as combat but have use, example, bag of ball bearings or caltrops"; my pick
# A in mockups/shots/app/use-object-options.jpg, which they took): the turn strip's "Use an object ›"
# lists what's in the pack, each with the free rules' effect in short (SRD 5.1 for 2014, SRD 5.2 for
# 2024, CC-BY-4.0; checked against Open5e's srd-2014 and srd-2024 texts).
#   kind area: laid down (no roll; the DM rolls the creature's save when it walks in), not used up.
#   kind throw: thrown at a creature (2014 a ranged attack, improvised; 2024 in place of one attack,
#     a DEX save against 8 + DEX + proficiency), one used up.
#   kind kit: a Healer's Kit use; kind drink: Antitoxin, one used up.
const U := preload("res://core/util.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")

const GEAR := [
	{"key": "ball bearings", "name": "Ball Bearings", "kind": "area", "btn": "Spill",
		"2014": "Spilled on a 10-ft square: a creature moving across it makes a DEX save, DC 10, or falls Prone (none at half speed).",
		"2024": "Spilled on a 10-ft square within 10 ft: a creature entering it the first time on a turn makes a DEX save, DC 10, or falls Prone."},
	{"key": "caltrops", "name": "Caltrops", "kind": "area", "btn": "Scatter",
		"2014": "Scattered on a 5-ft square: a creature entering it makes a DEX save, DC 15, or stops, takes 1 piercing, and walks 10 ft slower until it regains a hit point (none at half speed).",
		"2024": "Scattered on a 5-ft square within 5 ft: a creature entering it the first time on a turn makes a DEX save, DC 15, or takes 1 piercing and its Speed is 0 until the start of its next turn."},
	{"key": "hunting trap", "name": "Hunting Trap", "kind": "area", "btn": "Set",
		"2014": "Set: a creature stepping on it makes a DEX save, DC 13, or takes 1d4 piercing and stops, held by the chain until a DC 13 STR check frees it (1 piercing on each failed try).",
		"2024": "Set: a creature stepping on it makes a DEX save, DC 13, or takes 1d4 piercing and its Speed is 0 until the start of its next turn; then held by the chain until a DC 13 STR (Athletics) check frees it."},
	{"key": "acid", "name": "Acid", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "2d6 Acid",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; on a hit, 2d6 acid.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 2d6 acid."},
	{"key": "alchemist's fire", "name": "Alchemist's Fire", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "1d4 Fire",
		"2014": "Thrown 20 ft: a ranged attack, as an improvised weapon; on a hit, 1d4 fire at the start of each of its turns until it puts it out (its action, a DC 10 DEX check).",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 1d4 fire and it starts Burning."},
	{"key": "holy water", "name": "Holy Water", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "2d6 Radiant", "dmg24": "2d8 Radiant",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; a fiend or undead takes 2d6 radiant.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or 2d8 radiant if it's a fiend or undead."},
	{"key": "oil", "name": "Oil", "kind": "throw", "btn": "Throw ›", "ft": 20, "dmg": "",
		"2014": "Thrown 20 ft (or splashed within 5 ft): a ranged attack, as an improvised weapon; on a hit it's covered in oil, 5 more fire if fire hits it within a minute. Or poured on a 5-ft square and lit: 5 fire to anything entering or ending its turn there, for 2 rounds.",
		"2024": "In place of one attack, thrown 20 ft: a DEX save, DC %d, or covered in oil, 5 more fire if fire hits it within a minute. Or poured on a 5-ft square and lit: 5 fire to anything entering or ending its turn there, for 2 rounds."},
	{"key": "net", "name": "Net", "kind": "throw", "btn": "Throw ›", "ft": 15, "dmg": "",
		"2014": "Thrown 15 ft: a ranged attack; a Large or smaller creature hit is Restrained until a DC 10 STR check frees it (or 5 slashing to the net, AC 10). One attack with it a turn.",
		"2024": "In place of one attack, thrown 15 ft: a DEX save, DC %d, or Restrained (Huge or larger: no effect) until a DC 10 STR (Athletics) check frees it."},
	{"key": "healer's kit", "name": "Healer's Kit", "kind": "kit", "btn": "Stabilize",
		"2014": "One of its 10 uses: stabilize a creature at 0 hit points, no Medicine check.",
		"2024": "One of its 10 uses: stabilize an Unconscious creature at 0 hit points, no Medicine check."},
	{"key": "antitoxin", "name": "Antitoxin", "kind": "drink", "btn": "Drink",
		"2014": "Drunk: advantage on saving throws against poison for 1 hour.",
		"2024": "Drunk (a bonus action): advantage on saving throws to avoid or end Poisoned for 1 hour."},
]

# The gear of this list in the pack: [{gear, id, name (the item's), qty, text, dc}], in GEAR's order.
static func options(ch: Dictionary) -> Array:
	var ed := Edition.of(ch)
	var c: Dictionary = Rules.compute(ch)
	var dc := 8 + int(c.abilities.dex.mod) + int(c.get("profBonus", 2))
	var out := []
	for g in GEAR:
		for it in U.ag(ch, "items"):
			var n := str(it.get("name", "")).strip_edges().to_lower()
			if not n.begins_with(str(g.key)) or n.begins_with("oil of") or int(U.num(it.get("quantity", 1))) <= 0:
				continue
			var text := str(g[ed])
			out.append({"gear": g, "id": str(it.get("id", "")), "name": str(it.get("name", "")), "qty": int(U.num(it.get("quantity", 1))),
				"text": text % dc if text.contains("%d") else text, "dc": dc})
			break
	return out

# A 2014 throw as an attack row for the sheet's own attack roll (ui/sheet.gd rail_attack): DEX, no
# proficiency (an improvised weapon), or the sheet's Net row when it has one.
static func attack_of(ch: Dictionary, e: Dictionary) -> Dictionary:
	var c: Dictionary = Rules.compute(ch)
	var hit := int(c.abilities.dex.mod)
	for a in c.get("attacks", []):
		if str(e.gear.key) == "net" and str(a.get("name", "")).to_lower() == "net":
			hit = int(a.toHit)
	return {"name": str(e.gear.name), "kind": "weapon", "toHit": hit, "damage": str(e.gear.dmg), "notes": "Range (%d)" % int(e.gear.ft)}
