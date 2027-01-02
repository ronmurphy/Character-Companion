# Claude Duet's list of 2027-01-02, the maker's part: Expertise whose skill has gone (M8), a human's skill and feat after a
# change of species (M9), a warlock's Mystic Arcanum (M10), a Land druid's land picked again (M11), and a 2014 Archdruid's
# druid spells without words (M6).
#   godot --headless --path app -s res://tests/duet02_maker_check.gd
extends SceneTree

const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rules := preload("res://core/engine.gd")
const SpellList := preload("res://core/spell_list.gd")
const SpeciesOp := preload("res://core/species_op.gd")
const Effects := preload("res://core/effects.gd")
const Hide := preload("res://core/hide.gd")
const Reactions := preload("res://core/reactions.gd")
const U := preload("res://core/util.gd")

const DUETS := 49
var fails := 0
var ran := 0

func ok(what: String, cond: bool, got = null) -> void:
	ran += 1
	if not cond:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_expertise()
	_swapped()
	_human()
	_arcanum()
	_land()
	_archdruid()
	if ran != DUETS:
		print("FAIL %d checks ran, not %d: one crashed on the way (or DUETS is old)" % [ran, DUETS])
		fails += 1
	print("duet02_maker: %d failed" % fails)
	quit(1 if fails else 0)

func _make(y: String, cn: String, lv := 1, more := {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(Maker.make({"year": y, "class": cn, "level": lv, "id": "d2"}.merged(more))))

func _rows(ch: Dictionary, type: String) -> Array:
	return ch.modifiers.filter(func(m): return m.type == type).map(func(m): return str(m.subType))

func _skills(ch: Dictionary) -> Array:
	return Rules.SKILLS.map(func(s): return s[0]).filter(func(s): return s in _rows(ch, "proficiency"))

func _skill(ch: Dictionary, id: String) -> Dictionary:
	return Rules.compute(ch).skills.filter(func(s): return s.id == id)[0]

# ---------- M8: "choose two of your skill proficiencies" ----------

func _expertise() -> void:
	for y in ["2014", "2024"]:
		var elf := _make(y, "Rogue", 1, {"species": "Elf", "background": "Acolyte", "skills": ["stealth", "acrobatics", "athletics", "deception"], "picks": {"expertise": ["perception", "stealth"]}})
		ok(y + " an elf rogue doubles Perception, known from Keen Senses", "perception" in _rows(elf, "expertise") and not "perception" in elf.made.skills, _rows(elf, "expertise"))
		var was: Dictionary = elf.duplicate(true)
		Maker.change_species(elf, {"species": "Halfling"})
		var now := _rows(elf, "expertise")
		ok(y + " …a halfling now: two still, both on skills they're trained in", now.size() == 2 and now.all(func(s): return s in _skills(elf)) and "stealth" in now and now[0] != now[1], [now, _skills(elf)])
		var p := _skill(elf, "perception")
		ok(y + " …and Perception is the plain score", U.num(p.prof) == 0 and int(p.total) == int(Rules.compute(elf).abilities.wis.mod), p)
		ok(y + " …said before the player's Yes", SpeciesOp.lines(was, elf).any(func(l): return str(l).begins_with("Expertise: Perception → ")), SpeciesOp.lines(was, elf))
		# One made before this: the row is still there with nothing under it.
		var old := was.duplicate(true)
		old.modifiers = old.modifiers.filter(func(m): return not (m.type == "proficiency" and m.subType == "perception"))
		ok(y + " …an older sheet with the row alone isn't doubled", U.num(_skill(old, "perception").prof) == 0, _skill(old, "perception"))
		for m in old.modifiers:
			if m.type == "expertise" and m.subType == "perception":
				m.source = "Rogue"  # as D&D Beyond sends one
		ok(y + " …D&D Beyond's own word stays", U.num(_skill(old, "perception").prof) == 2, _skill(old, "perception"))
	# A wizard's stays one of a wizard's six.
	var w := _make("2024", "Wizard", 2, {"species": "Human", "background": "Soldier", "skills": ["arcana", "history"], "free_skills": ["nature"], "picks": {}})
	for m in w.modifiers:
		if m.type == "expertise":
			m.subType = "nature"
	Maker.change_species(w, {"species": "Orc"})
	ok("2024 a wizard's Scholar moves to another of its six", _rows(w, "expertise").size() == 1 and _rows(w, "expertise")[0] in ["arcana", "history"], _rows(w, "expertise"))

func _swapped() -> void:
	var ch := Maker.make({"year": "2014", "class": "Warlock", "species": "Human", "background": "Acolyte", "id": "d2s", "skills": ["arcana", "history"]})
	Maker.level(ch, {"class": "Warlock", "picks": {"invocations": ["Beguiling Influence", "Agonizing Blast"]}})
	Maker.level(ch, {"class": "Rogue", "picks": {"expertise": ["deception", "arcana"]}})
	ok("a warlock and rogue doubles Deception, known from Beguiling Influence", "deception" in _rows(ch, "expertise") and "deception" in _skills(ch), [_rows(ch, "expertise"), _skills(ch)])
	var was := JSON.stringify(ch.modifiers)
	var ups := LevelUp.apply(ch, 0, {"die": 4, "how": "avg", "swap": {"gone": "Beguiling Influence", "new": "Devil's Sight"}})
	var now := _rows(ch, "expertise")
	ok("…given up for another: still two, on skills they have", ups.has("swap") and not "deception" in _skills(ch) and now.size() == 2 and now.all(func(s): return s in _skills(ch)), [now, _skills(ch)])
	ok("…said as the level comes", U.ag(ups, "moved").size() == 1 and Maker.moved_text(ups.moved).begins_with("Expertise: Deception → "), ups.get("moved"))
	ch = JSON.parse_string(JSON.stringify(ch))
	LevelUp.undo(ch, 0)
	var sorted := func(t: String) -> Array:
		var a: Array = JSON.parse_string(t).map(func(m): return "%s %s %s" % [m.type, m.subType, m.source])
		a.sort()
		return a
	ok("…and the level taken back: as it was", sorted.call(JSON.stringify(ch.modifiers)) == sorted.call(was), _rows(ch, "expertise"))

# ---------- M9: "one skill of your choice", "an Origin feat of your choice" ----------

func _human() -> void:
	var bard := _make("2024", "Bard", 3, {"species": "Elf"})
	Maker.change_species(bard, {"species": "Human"})
	var made := _make("2024", "Bard", 3, {"species": "Human"})
	ok("2024 a Lore bard 3 turned human: as many skills as one made so (12)", _skills(bard).size() == 12 and _skills(made).size() == 12, [_skills(bard).size(), _skills(made).size()])
	var bad := []
	for cn in Maker.classes("2024"):
		for lv in [1, 3]:
			for to in ["Human", "Elf"]:
				var a := _make("2024", cn, lv, {"species": "Orc"})
				Maker.change_species(a, {"species": to})
				var b := _make("2024", cn, lv, {"species": to})
				var all := func(x: Dictionary) -> int: return Maker._trained(x, {}).size()
				if all.call(a) != all.call(b):
					bad.append([cn, lv, to, all.call(a), all.call(b)])
				Maker.change_species(a, {"species": "Orc"})
				if all.call(a) != all.call(_make("2024", cn, lv, {"species": "Orc"})):
					bad.append([cn, lv, to, "and back"])
	ok("2024 every class at 1 and 3, turned human or elf and back: the same number of trainings", bad.is_empty(), bad)
	var c := _make("2024", "Fighter", 4, {"species": "Orc"})
	var r := SpeciesOp.build(c, {"op": "species", "name": "Human"}, {})
	ok("2024 a Human by the wizard: it must ask for the feat", not r.ok and r.error == "need_feat" and str(r.why).contains("Alert") and str(r.why).contains("Magic Initiate (Wizard)"), r)
	r = SpeciesOp.build(c, {"op": "species", "name": "Human", "feat": "alert", "skills": ["Animal Handling"]}, {})
	ok("…the one they picked", r.ok and r.to.feat == "Alert", r)
	if r.ok:
		SpeciesOp.put(c, r)
	ok("…goes on, with their skill and no Skilled", c.features.any(func(f): return f.name == "Alert") and not c.features.any(func(f): return f.name == "Skilled") and c.made.free_skills == ["animal-handling"], c.made.free_skills)
	ok("…another species asks for nothing", SpeciesOp.build(c, {"op": "species", "name": "Dwarf"}, {}).ok)
	ok("2014's human has no feat to ask for", SpeciesOp.build(_make("2014", "Fighter", 1, {"species": "Elf"}), {"op": "species", "name": "Human"}, {}).ok)

# ---------- M10: "Choose one 6th-level spell" ----------

func _arcanum() -> void:
	for y in ["2014", "2024"]:
		var ch := _make(y, "Warlock", 11)
		var c := SpellList.caster(ch, "Warlock", Rules.compute(ch))
		ok(y + " a warlock 11 made here has their one", c.arcana == {6: 1} and SpellList.arcana_text(c.arcana) == "" and SpellList.open(ch, Rules.compute(ch)).is_empty(), [c.arcana, SpellList.open(ch, Rules.compute(ch))])
		var i: int = range(ch.spells.size()).filter(func(k): return int(ch.spells[k].level) == 6)[0]
		SpellList.remove(ch, i)
		var o := SpellList.open(ch, Rules.compute(ch))
		ok(y + " …without it: one waits, said on the Spells tab", o.size() == 1 and o[0].arcana == [6] and SpellList.open_text(o[0]) == "1 Mystic Arcanum spell (level 6)", o)
		ok(y + " …and the note comes back when another waits", SpellList.open_key(ch, Rules.compute(ch)) == "Warlock:0:0:a6", SpellList.open_key(ch, Rules.compute(ch)))
		var n: int = ch.spells.size()
		Maker.fill_spells(ch)
		ok(y + " …the app leaves it to them", ch.spells.size() == n)
		ch.spells.append({"name": "Eyebite", "level": 6, "source": "Magic Initiate"})
		ch.spells.append({"name": "Eyebite", "level": 6, "source": "Warlock", "item": {"id": "x"}})
		ok(y + " …a feat's or an item's isn't one", SpellList.open(ch, Rules.compute(ch))[0].arcana == [6])
		for s in ["Circle of Death", "True Seeing"]:
			ok(y + " …%s goes on, never refused" % s, SpellList.add(ch, "Warlock", s).ok)
		c = SpellList.caster(ch, "Warlock", Rules.compute(ch))
		ok(y + " …two at level 6: said", SpellList.arcana_text(c.arcana) == "2 arcana of level 6: the rules give one" and SpellList.open(ch, Rules.compute(ch)).is_empty(), SpellList.arcana_text(c.arcana))
	# One from D&D Beyond, 10 to 11.
	var imp := {"name": "W", "meta": {"rules": "2014"}, "identity": {}, "classes": [{"name": "Warlock", "level": 13, "hitDie": 8}], "spells": []}
	ok("an imported warlock 13: two wait, each level by itself", SpellList.arcana_text(SpellList.casters(imp)[0].arcana) == "2 Mystic Arcanum spells (levels 6 and 7) to pick", SpellList.casters(imp)[0].arcana)
	# …with both picked there: D&D Beyond's come named after their feature (core/import_ddb.gd; the review, 2027-01-02).
	for l in [[6, "Circle of Death", "6th"], [7, "Finger of Death", "7th"]]:
		imp.spells.append({"name": l[1], "level": l[0], "source": "Mystic Arcanum (%s level)" % l[2], "prepared": true})
	ok("…both picked on D&D Beyond: nothing waits", SpellList.casters(imp)[0].arcana == {6: 1, 7: 1} and SpellList.arcana_text(SpellList.casters(imp)[0].arcana) == "", SpellList.casters(imp)[0].arcana)

# ---------- M11 ----------

func _land() -> void:
	var ch := _make("2024", "Druid", 2)
	Maker.level(ch, {"class": "Druid", "sub": "Circle of the Land", "picks": {"land": ["Temperate"]}})
	Maker.change_land(ch, "Arid")
	LevelUp.undo(ch, 0)
	ok("2024 a Land druid back at 2: no land chosen", not U.dg(ch, "state").has("land"), ch.get("state"))
	Maker.level(ch, {"class": "Druid", "sub": "Circle of the Land", "picks": {"land": ["Polar"]}})
	var ready: Array = ch.spells.filter(func(s): return s.alwaysPrepared).map(func(s): return s.name)
	ok("…and Polar at 3: Polar's spells", Maker.land(ch) == "Polar" and "Ray of Frost" in ready and not "Burning Hands" in ready, [Maker.land(ch), ready])

# ---------- M6: "you can ignore the verbal and somatic components of your druid spells" ----------

func _archdruid() -> void:
	var say := func(y: String, lv: int, source := "Druid") -> Array:
		var ch := _make(y, "Druid", lv)
		ch.spells.append({"name": "Zap", "level": 1, "source": source, "components": "V, S"})
		ch.get_or_add("state", {})["hushed"] = true
		return [Effects.no_casting(ch, "Zap") == "", Hide.voiced(ch.spells[-1], ch)]
	ok("2014 druid 20 in a Silence: a druid spell goes, and no word gives them away", say.call("2014", 20) == [true, false], say.call("2014", 20))
	ok("…not at 19", say.call("2014", 19) == [false, true], say.call("2014", 19))
	ok("…not another class's spell", say.call("2014", 20, "Wizard") == [false, true], say.call("2014", 20, "Wizard"))
	ok("…not 2024's", say.call("2024", 20) == [false, true], say.call("2024", 20))
	ok("a monster's spell, with no sheet: as written", Hide.voiced({"name": "Zap", "source": "Druid", "components": "V"}))
