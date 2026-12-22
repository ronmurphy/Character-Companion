# The wizard changes a made character's species (core/species_op.gd, core/maker.gd change_species): from
# every free species to every other gives the same character as making it that way; a book's (made up
# here, no book's words) with its traits as fill-ins; levels up and back; the wizard's near misses, and
# what it's told after a note. The user's own case, 2026-12-22: it wrote a note and said it was done.
# Through tests/all.sh (species_op): it needs its own settings and chats.
extends SceneTree
const U := preload("res://core/util.gd")
const Maker := preload("res://core/maker.gd")
const Rules := preload("res://core/engine.gd")
const LevelUp := preload("res://core/level_up.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Tools := preload("res://core/agent_tools.gd")
const FillIn := preload("res://core/fill_in.gd")

var fails := 0

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

const URL := "https://example.org/lineage:brindlefolk"
const PAGE := "Brindlefolk. Nothing scares you for long, since you roll twice against anything that would frighten you. Your quick paws make you trained in one of several sneaky skills. You may shout something rude and distract a foe near you, as often as your proficiency bonus, until you sleep."

func book(extra := {}) -> Dictionary:
	var o := {"op": "species", "name": "Brindlefolk", "source_url": URL, "size": "Small", "speed": 25, "spells": [{"name": "Light"}, {"name": "Sleep", "level": 3}], "traits": [
		{"name": "Darkvision", "text": "You see 60 feet in the dark.", "modifiers": [{"type": "sense", "subType": "darkvision", "value": 60}]},
		{"name": "Steady Heart", "text": "Advantage on saves against being frightened.", "modifiers": [{"type": "advantage", "subType": "saving-throws", "restriction": "against being frightened"}]},
		{"name": "Quick Paws", "text": "You're trained in Sleight of Hand.", "modifiers": [{"type": "proficiency", "subType": "sleight-of-hand"}]},
		{"name": "Rude Shout", "text": "One foe within 60 feet is thrown off by an insult.", "activation": "bonus action", "uses": {"max": "prof", "reset": "long"}}]}
	o.merge(extra, true)
	return o

# What a species shows on the sheet, and what must stay.
func look(ch: Dictionary) -> Dictionary:
	var s := Rules.compute(ch)
	var sorted := func(a: Array) -> Array:
		a.sort()
		return a
	return {"species": ch.identity.species, "hp": s.hitPoints.max, "ac": s.armorClass.total, "speeds": s.speeds.map(func(x): return [x.type, int(x.value)]), "init": s.initiative.total,
		"scores": Rules.ABILS.map(func(a): return s.abilities[a].score), "senses": s.senses.map(func(x): return [x.name, int(x.value)]), "resists": sorted.call(s.defenses.resistances.duplicate()),
		"features": sorted.call(ch.features.map(func(f): return "%s|%s" % [f.name, f.source])), "uses": sorted.call(ch.resources.map(func(r): return "%s %d" % [r.name, int(r.max)])),
		"ready": sorted.call(ch.spells.filter(func(x): return x.alwaysPrepared).map(func(x): return "%s|%s" % [x.name, x.uses != null])),
		"tongues": s.proficiencies.languages.size(), "weapons": sorted.call(s.proficiencies.weapons.duplicate())}

func _initialize() -> void:
	# --- every free species to every other: as if made that way ---
	var n := 0
	for y in ["2014", "2024"]:
		var kinds := Maker.species(y).map(func(s): return str(s.name))
		for w in [["Sorcerer", 1], ["Cleric", 3], ["Fighter", 5], ["Warlock", 5]]:
			var straight := {}
			for k in kinds:
				straight[k] = look(Maker.make({"year": y, "class": w[0], "level": w[1], "species": k}))
			for a in kinds:
				for b in kinds:
					if a == b:
						continue
					var ch: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": w[0], "level": w[1], "species": a})))
					Maker.change_species(ch, {"species": b})
					n += 1
					var got := look(ch)
					if w[1] >= 4:  # the level 4 improvement stays where it was put for the first species
						got.scores = got.scores.reduce(func(x, z): return x + z)
						straight[b].scores = straight[b].scores.reduce(func(x, z): return x + z) if straight[b].scores is Array else straight[b].scores
						got.erase("hp")
					for k in got:
						ok("%s %s %d, %s → %s: %s" % [y, w[0], w[1], a, b, k], str(got[k]) == str(straight[b][k]), [got[k], straight[b][k]])
	ok("576 changes tried", n == 576, n)

	# --- the user's case: a 2024 tiefling sorcerer becomes a book's species ---
	var ch: Dictionary = JSON.parse_string(JSON.stringify(Maker.make({"year": "2024", "class": "Sorcerer", "species": "Tiefling", "lineage": "Chthonic", "background": "Sage", "size": "Small", "name": "Tam", "id": "made-tam-1"})))
	ch.state.damage = 3
	var before := Rules.compute(ch)
	var desk = AgentDesk.new()
	desk.ch = ch
	desk.pages[URL] = PAGE
	var r: Dictionary = desk.propose([{"op": "change_race", "race": "Brindlefolk"}], "")
	ok("a book's name alone: it's told to read the page and send the traits", not r.ok and r.error == "need_traits" and str(r.why).contains("traits"), r)
	r = desk.propose([book({"source_url": "https://example.org/other"})], "")
	ok("a page it never read: not taken", not r.ok and r.error == "source_not_read", r)
	r = desk.propose([book({"traits": [{"name": "Steady Heart", "text": "Nothing scares you for long, since you roll twice against anything that would frighten you."}]})], "")
	ok("the page's own words: not taken, and it says which trait", not r.ok and r.error == "copied" and str(r.why).contains("Steady Heart"), r)
	ok("nothing changed yet", ch.identity.species == "Chthonic Tiefling")
	r = desk.propose([book()], "")
	ok("asked", r.ok, r)
	print("  the card: ", "\n            ".join(r.get("lines", [])))
	var words := "\n".join(r.get("lines", []))
	for w in ["Species Chthonic Tiefling → Brindlefolk", "Comes off: ", "Fiendish Legacy", "Chill Touch", "necrotic resistance", "Goes on: ", "Rude Shout", "Sleight of Hand proficiency", "Speed walk 30 → walk 25"]:
		ok("the card says: " + w, words.contains(w), words)
	ok("…Darkvision, which both have, isn't in it", not words.contains("Darkvision"), words)
	desk.answer(r.id, false)
	ok("No: still a tiefling", ch.identity.species == "Chthonic Tiefling" and ch.spells.any(func(x): return x.name == "Chill Touch"))
	r = desk.propose([book()], "")
	ok("Yes: applied", desk.answer(r.id, true) == "applied")
	ch = desk.ch
	var s := Rules.compute(ch)
	var names: Array = ch.features.map(func(f): return f.name)
	ok("the race changed, on the sheet itself", ch.identity.species == "Brindlefolk" and ch.identity.size == "Small", ch.identity)
	ok("the old one's things are gone", not "Fiendish Legacy" in names and not "Otherworldly Presence" in names and s.defenses.resistances.is_empty() and not ch.spells.any(func(x): return x.name in ["Chill Touch", "Thaumaturgy"]), names)
	ok("the new one's are on", ["Darkvision", "Steady Heart", "Quick Paws", "Rude Shout"].all(func(x): return x in names) and names.count("Darkvision") == 1, names)
	ok("Sleight of Hand +3 (DEX and proficiency)", s.skills.any(func(x): return x.id == "sleight-of-hand" and x.prof == 1), s.skills.filter(func(x): return x.id == "sleight-of-hand"))
	ok("Rude Shout: 2 a long rest", ch.resources.any(func(x): return x.name == "Rude Shout" and int(x.max) == 2), ch.resources.map(func(x): return [x.name, x.max]))
	ok("Light from the race, Sleep not yet", ch.spells.any(func(x): return x.name == "Light" and x.alwaysPrepared) and not ch.spells.any(func(x): return x.name == "Sleep" and x.source == "Brindlefolk"))
	ok("Magic Initiate, the class, gear, scores and wounds stay", "Magic Initiate (Wizard)" in names and "Innate Sorcery" in names and s.hitPoints.current == before.hitPoints.current
		and Rules.ABILS.all(func(a): return s.abilities[a].score == before.abilities[a].score) and s.proficiencies.languages == before.proficiencies.languages, [s.hitPoints, s.proficiencies.languages, before.proficiencies.languages])
	# Up to 3 and back: the book's spell comes, and goes.
	ch = JSON.parse_string(JSON.stringify(ch))
	for i in 2:
		var p := LevelUp.plan(ch, 0)
		LevelUp.apply(ch, 0, {"die": 4, "how": "avg", "text": ""}.merged({"sub": str(p.choose_sub[0].name)} if p.choose_sub.size() else {}))
	ok("level 3: Sleep, once a long rest", ch.spells.any(func(x): return x.name == "Sleep" and x.source == "Brindlefolk" and x.uses is Dictionary), ch.spells.map(func(x): return [x.name, x.source]))
	Maker.change_species(ch, {"species": "Dwarf"})
	ok("a dwarf at 3: nothing of the book's left", not JSON.stringify([ch.features, ch.spells, ch.modifiers, ch.resources, ch.identity]).contains("Brindlefolk") and not ch.features.any(func(f): return f.name == "Rude Shout") and ch.identity.species == "Dwarf", ch.identity.species)
	LevelUp.undo(ch, 0)
	ok("…and back at 2", int(ch.classes[0].level) == 2 and ch.identity.species == "Dwarf")

	# --- the wizard's near misses (as the free one wrote them) ---
	var x: Dictionary = AgentDesk.understood({"op": "fill_in", "type": "feature", "name": "Quick Paws"})
	ok("type for kind", x.kind == "feature", x)
	x = AgentDesk.understood({"op": "fill_in", "type": "skill", "name": "Quick Paws"})
	ok("an unknown type: a feature", x.kind == "feature", x)
	x = AgentDesk.understood({"op": "set_race", "race": "Dwarf"})
	ok("set_race", x.op == "species" and x.name == "Dwarf", x)
	x = AgentDesk.understood({"op": "note", "text": "hello"})
	ok("a note is left alone", x == {"op": "note", "text": "hello"}, x)
	# After a note alone it's told that the sheet didn't change.
	r = desk.propose([{"op": "note", "page": "My notes", "text": "Now a Brindlefolk."}], "")
	desk.answer(r.id, true)
	var said := JSON.stringify(Tools.outcome(desk, r.id))
	ok("a note: told only the Notes changed", said.contains("applied") and said.contains("ONLY words on the Notes tab"), said)
	# D&D Beyond's: its species is changed there.
	desk.ch = desk.ch.duplicate(true)
	desk.ch.erase("made")
	desk.ch.meta.source = "dndbeyond"
	r = desk.propose([{"op": "species", "name": "Dwarf"}], "")
	ok("a D&D Beyond character: change it there, then Refresh", not r.ok and str(r.why).contains("Refresh"), r)
	ok("the wizard is told how: the change, the guide", Tools.OPS_HELP.contains("species {name}") and FillIn.guide(ch).contains("## species op"))
	print("species_op: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
