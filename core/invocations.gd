# The warlock's Eldritch Invocations (and 2014's Pact Boons), beside their words in data/srd_origins.json:
# what each one asks for before it can be learned, and what the app runs of it. Text work and data only:
# core/maker.gd asks which ones, and puts them on. SRD 5.1 and 5.2.1 (CC-BY-4.0).
extends RefCounted

# "Prerequisite: Level 5+ Warlock, Pact of the Blade Invocation", "Prerequisite: 15th level, Pact of the
# Chain feature", "Prerequisite: eldritch blast cantrip" (the first line of its words) → {level (in the
# class), after: [names it needs], cantrip: "" | "damage" | "attack" | "Eldritch Blast"}.
static func needs(text: String) -> Dictionary:
	var out := {"level": 0, "after": [], "cantrip": ""}
	if not text.begins_with("Prerequisite: "):
		return out
	for p in text.get_slice("\n", 0).trim_prefix("Prerequisite: ").split(", "):
		var lv := RegEx.create_from_string("^(?:Level (\\d+)\\+|(\\d+)th level)").search(p)
		if lv:
			out.level = (lv.get_string(1) + lv.get_string(2)).to_int()
		elif p.begins_with("eldritch blast"):
			out.cantrip = "Eldritch Blast"
		elif p.begins_with("a Warlock Cantrip"):
			out.cantrip = "attack" if p.contains("Attack Roll") else "damage"
		else:
			out.after.append(p.trim_suffix(" feature").trim_suffix(" Invocation"))
	return out

# The ones for one of your cantrips, 2024: chosen when you learn it, and learned again for another.
const FOR_A_CANTRIP := {"Agonizing Blast": "for_agonizing", "Eldritch Spear": "for_spear", "Repelling Blast": "for_repelling"}

static func again(year: String, id: String) -> bool:  # "Repeatable."
	return year == "2024" and (FOR_A_CANTRIP.has(id) or id == "Lessons of the First Ones")

# A spell it brings: [its name, how, more]. how: "will" (at will, no slot), "slot" (with a warlock slot, once
# a long rest), "once" (without a slot, once a long rest), "known" (as any spell of yours). more: self (on
# yourself only), say (what's different from the spell's own words), time (its casting time).
const _BOTH := {
	"Armor of Shadows": {"spell": ["Mage Armor", "will", {"self": true}]},
	"Ascendant Step": {"spell": ["Levitate", "will", {"self": true}]},
	"Mask of Many Faces": {"spell": ["Disguise Self", "will", {}]},
	"Master of Myriad Forms": {"spell": ["Alter Self", "will", {}]},
	"Misty Visions": {"spell": ["Silent Image", "will", {}]},
	"Otherworldly Leap": {"spell": ["Jump", "will", {"self": true}]},
	"Visions of Distant Realms": {"spell": ["Arcane Eye", "will", {}]},
	"Whispers of the Grave": {"spell": ["Speak with Dead", "will", {}]},
	"Devil's Sight": {"mods": [{"type": "set-base", "subType": "darkvision", "value": 120}]}}
const _ONLY := {
	"2014": {
		"Beast Speech": {"spell": ["Speak with Animals", "will", {}]},
		"Beguiling Influence": {"mods": [{"type": "proficiency", "subType": "deception"}, {"type": "proficiency", "subType": "persuasion"}]},
		"Bewitching Whispers": {"spell": ["Compulsion", "slot", {}]},
		"Chains of Carceri": {"spell": ["Hold Monster", "will", {"say": "on a celestial, a fiend or an elemental; the same creature again only after a long rest"}]},
		"Dreadful Word": {"spell": ["Confusion", "slot", {}]},
		"Eldritch Sight": {"spell": ["Detect Magic", "will", {}]},
		"Fiendish Vigor": {"spell": ["False Life", "will", {"self": true}]},
		"Minions of Chaos": {"spell": ["Conjure Elemental", "slot", {}]},
		"Mire the Mind": {"spell": ["Slow", "slot", {}]},
		"Sculptor of Flesh": {"spell": ["Polymorph", "slot", {}]},
		"Sign of Ill Omen": {"spell": ["Bestow Curse", "slot", {}]},
		"Thief of Five Fates": {"spell": ["Bane", "slot", {}]},
		"Pact of the Chain": {"spell": ["Find Familiar", "known", {"say": "as a ritual too; the familiar may be an imp, a pseudodragon, a quasit or a sprite"}]}},
	"2024": {
		"Eldritch Mind": {"mods": [{"type": "advantage", "subType": "constitution-saving-throws", "restriction": "to maintain Concentration"}]},
		"Fiendish Vigor": {"spell": ["False Life", "will", {"self": true, "say": "no roll: the die counts as its highest number"}]},
		"Gift of the Depths": {"spell": ["Water Breathing", "once", {}], "mods": [{"type": "set", "subType": "innate-speed-swimming", "value": "walk"}]},
		"Gift of the Protectors": {"uses": {"name": "Gift of the Protectors", "max": 1, "reset": "long", "activation": "special"}},
		"One with Shadows": {"spell": ["Invisibility", "will", {"self": true, "say": "while you're in dim light or darkness"}]},
		"Pact of the Chain": {"spell": ["Find Familiar", "will", {"time": "1 action", "say": "the familiar may be one of the pact's special forms"}]},
		"Witch Sight": {"mods": [{"type": "set-base", "subType": "truesight", "value": 30}]}}}

# What the app runs of one: {spell, mods, uses}, {} when it's its words only. of: the cantrip it's for.
static func brings(year: String, id: String, of := "") -> Dictionary:
	var slug := of.to_lower().replace(" ", "-")
	match id:
		"Agonizing Blast":
			return {"mods": [{"type": slug, "subType": "bonus-damage", "ability": "cha"}]}
		"Eldritch Spear":  # 2014: 300 feet instead of 120; 2024: 30 feet more for each warlock level
			return {"mods": [{"type": slug, "subType": "bonus-range", "value": 30, "per": "Warlock"} if year == "2024" else {"type": slug, "subType": "bonus-range", "value": 180}]}
	return _ONLY.get(year, {}).get(id, _BOTH.get(id, {}))

# How a spell of its is cast, for the start of the spell's words.
static func how(s: Array) -> String:
	var out: String = {"will": "at will, without a slot", "slot": "with a warlock slot, once a long rest", "once": "once a long rest, without a slot", "known": "ready, and not one of the spells you know"}[s[1]]
	if s[2].get("self", false):
		out += ", on yourself"
	return out + (("; " if s[2].has("say") else "") + str(s[2].get("say", ""))) + "."
