# Another class at a level-up (core/multiclass.gd, core/level_up.gd, core/maker.gd; SRD 5.1 and 5.2,
# "Multiclassing"): the 13s it asks for, the training a class that isn't your first gives, the slots of
# two casting classes, what isn't gained twice, taking it back, an imported character and its Refresh,
# and the window through taps. The rules' own examples are the numbers.
#   godot --headless --path app -s res://tests/multiclass_check.gd
extends SceneTree

const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
const Rules := preload("res://core/engine.gd")
const SpellList := preload("res://core/spell_list.gd")
const Refresh := preload("res://core/refresh.gd")
const Play := preload("res://core/play.gd")
const Fight := preload("res://core/fight.gd")
const U := preload("res://core/util.gd")

var fails := 0
var n_checks := 0

func ok(what: String, cond: bool, got = null) -> void:
	n_checks += 1
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

const GOOD := {"str": 14, "dex": 14, "con": 14, "int": 14, "wis": 14, "cha": 14}

# A character through the levels: ["Paladin", "Paladin", "Monk"], the average hit points each.
func _path(y: String, path: Array, scores := GOOD, more := {}) -> Dictionary:
	var ch := Maker.make({"year": y, "class": path[0], "species": "Human", "scores": scores, "level": 1}.merged(more))
	for cn in path.slice(1):
		_up(ch, cn)
	return ch

func _up(ch: Dictionary, cn: String, more := {}) -> Dictionary:
	var ci := Multi.names(ch).find(cn)
	var p := LevelUp.plan(ch if ci >= 0 else Multi.joined(ch, cn), ci if ci >= 0 else ch.classes.size())
	var c := {"die": LevelUp.average(int(p.die)), "how": "avg", "text": ""}
	if p.choose_sub.size():
		c["sub"] = str(p.choose_sub[0].name)
	if ci < 0:
		c["join"] = cn
	return LevelUp.apply(ch, ci, c.merged(more, true))

func _times(cn: String, n: int) -> Array:
	var out := []
	for i in n:
		out.append(cn)
	return out

func _slots(ch: Dictionary) -> Array:
	return ch.spellSlots.standard.map(func(x): return int(x.max))

func _uses(ch: Dictionary) -> Dictionary:
	var out := {}
	for r in ch.resources:
		out[str(r.name)] = int(U.num(r.max))
	return out

func _prof(ch: Dictionary) -> Array:
	return ch.modifiers.filter(func(m): return m.type == "proficiency").map(func(m): return m.subType)

func _initialize() -> void:
	# --- the 13s (the rules' own example: a barbarian who takes druid needs STR 13 and WIS 13)
	for y in ["2014", "2024"]:
		ok(y + ": the same 12 classes in every table", Multi.NEEDS.keys().all(func(n): return Multi.GAINS[y].has(n) and LevelUp.data(y).classes.has(n)) and Multi.NEEDS.size() == 12)
	ok("barbarian → druid with STR 15, WIS 13", Multi.why_not({"str": 15, "wis": 13}, ["Barbarian"], "Druid").is_empty())
	ok("…not with WIS 12", Multi.why_not({"str": 15, "wis": 12}, ["Barbarian"], "Druid") == ["Druid needs WIS 13 (yours is 12)"], Multi.why_not({"str": 15, "wis": 12}, ["Barbarian"], "Druid"))
	ok("…nor with STR 12: the class you have counts too", Multi.why_not({"str": 12, "wis": 15}, ["Barbarian"], "Druid") == ["Barbarian needs STR 13 (yours is 12)"])
	ok("fighter: STR or DEX", Multi.short_of({"str": 8, "dex": 13}, "Fighter").is_empty() and Multi.needs_text("Fighter") == "STR or DEX 13", Multi.needs_text("Fighter"))
	ok("monk: DEX and WIS both", Multi.short_of({"dex": 13, "wis": 12}, "Monk").size() == 1 and Multi.needs_text("Monk") == "DEX 13 and WIS 13", Multi.needs_text("Monk"))
	var ch := Maker.make({"class": "Paladin", "species": "Human", "scores": {"str": 14, "dex": 14, "con": 13, "int": 8, "wis": 13, "cha": 14}})
	var off := Multi.offers(ch)
	ok("a paladin's 11 others, those the scores allow first, the wizard last", off.size() == 11 and off[-1].name == "Wizard" and off[0].why.is_empty() and not off.any(func(o): return o.name == "Paladin"), off.map(func(o): return o.name))

	# --- the character's own scores only (the user's pick, 2026-12-23): not what's worn, drunk or a beast's
	for y in ["2014", "2024"]:
		var dr := {"meta": {"rules": y}, "identity": {"name": "D"}, "classes": [{"name": "Druid", "level": 5, "hitDie": 8}], "hp": {"base": 30}, "state": {}, "features": [], "spells": [],
			"abilities": {"str": {"base": 8}, "dex": {"base": 12}, "con": {"base": 12}, "int": {"base": 10}, "wis": {"base": 15}, "cha": {"base": 10}}, "modifiers": [], "items": []}
		var why := func(cn: String) -> Array: return Multi.why_not(Multi.scores_of(dr), Multi.names(dr), cn)
		ok(y + ": STR 8, no Barbarian", why.call("Barbarian") == ["Barbarian needs STR 13 (yours is 8)"], why.call("Barbarian"))
		dr.state["shape"] = {"key": "brown-bear", "name": "Brown Bear", "rules": y}
		var off8 := ["Barbarian needs STR 13 (yours is 8: items and Wild Shape don't count)"]
		ok(y + ": nor as a brown bear", int(load("res://core/engine.gd").compute(dr).abilities.str.score) >= 17 and why.call("Barbarian") == off8, why.call("Barbarian"))
		ok(y + ": …and it isn't among those offered", Multi.offers(dr).any(func(o): return o.name == "Barbarian" and o.why == off8), Multi.offers(dr))
		dr.state.erase("shape")
		var glove: Dictionary = load("res://core/srd_items.gd").find("Gauntlets of Ogre Power", y)
		glove.merge({"id": "g", "equipped": true, "attuned": true, "quantity": 1}, true)
		if (glove.get("modifiers", []) as Array).is_empty():
			glove["modifiers"] = [{"type": "set", "subType": "strength-score", "value": 19}]
		dr["items"] = [glove]
		ok(y + ": nor with Gauntlets of Ogre Power on", int(load("res://core/engine.gd").compute(dr).abilities.str.score) == 19 and why.call("Barbarian") == off8, [load("res://core/engine.gd").compute(dr).abilities.str, why.call("Barbarian")])
		dr["items"] = []
		# A cat's STR 3 takes nothing away from a STR 14 druid either.
		dr.abilities.str.base = 14
		dr.state["shape"] = {"key": "cat", "name": "Cat", "rules": y}
		ok(y + ": STR 14 as a cat (STR 3): still allowed", int(load("res://core/engine.gd").compute(dr).abilities.str.score) == 3 and why.call("Barbarian").is_empty(), why.call("Barbarian"))
		dr.state.erase("shape")
		# What does count: a species', background's or feat's increase, a level-up's, and D&D Beyond's own fields.
		dr.abilities.str.base = 11
		dr["modifiers"] = [{"type": "bonus", "subType": "strength-score", "value": 2, "source": "Species"}]
		ok(y + ": STR 11 and 2 from a species, background or feat: allowed", why.call("Barbarian").is_empty(), why.call("Barbarian"))
		dr["modifiers"] = []
		dr.abilities.str["bonus"] = 2
		ok(y + ": …or a level-up's", why.call("Barbarian").is_empty(), why.call("Barbarian"))
		dr.abilities.str = {"base": 8, "override": 14}
		ok(y + ": …or a score typed over it", why.call("Barbarian").is_empty(), why.call("Barbarian"))

	# --- the first level of another class: what it trains you in
	for w in [["2014", "Barbarian", "Rogue", ["thieves-tools"], ["dexterity-saving-throws", "intelligence-saving-throws", "rapier"]],
			["2014", "Wizard", "Fighter", ["light-armor", "medium-armor", "shields", "simple-weapons", "martial-weapons"], ["heavy-armor", "strength-saving-throws"]],
			["2024", "Wizard", "Fighter", ["light-armor", "medium-armor", "shields", "martial-weapons"], ["heavy-armor", "constitution-saving-throws"]],
			["2024", "Wizard", "Druid", ["light-armor", "shields"], ["herbalism-kit"]],
			["2014", "Wizard", "Druid", ["light-armor", "medium-armor", "shields"], ["herbalism-kit"]],
			["2024", "Wizard", "Monk", [], ["dexterity-saving-throws", "shortsword"]],
			["2014", "Wizard", "Monk", ["simple-weapons", "shortsword"], ["dexterity-saving-throws"]],
			["2014", "Fighter", "Wizard", [], ["intelligence-saving-throws"]]]:
		ch = _path(w[0], [w[1]])
		var had := _prof(ch)
		_up(ch, w[2])
		var got := _prof(ch)
		ok("%s %s / %s: trained in %s" % [w[0], w[1], w[2], w[3]], w[3].all(func(x): return x in got) and w[4].all(func(x): return x in had or not x in got), got.slice(had.size()))
	ch = _path("2014", ["Fighter"])
	var before: int = Rules.compute(ch).skills.filter(func(s): return s.prof >= 1).size()
	_up(ch, "Rogue", {"skill": "sleight-of-hand"})
	ok("a rogue's one skill: the one picked", Rules.compute(ch).skills.filter(func(s): return s.prof >= 1).size() == before + 1 and "sleight-of-hand" in _prof(ch), _prof(ch))
	ch = _path("2024", ["Fighter"])
	_up(ch, "Bard", {"skill": "arcana", "tool": "drum"})
	ok("a bard's skill and instrument, one each", "arcana" in _prof(ch) and "drum" in _prof(ch) and not "lute" in _prof(ch), _prof(ch))
	ch = _path("2024", ["Fighter"])
	_up(ch, "Ranger", {"skill": "arcana"})
	ok("a ranger's skill is from the ranger's list: Arcana isn't", not "arcana" in _prof(ch) and ch.levelUps[-1].skill != "", ch.levelUps[-1].get("skill"))

	# --- hit points, hit dice, proficiency bonus
	ch = _path("2014", ["Paladin", "Paladin", "Monk"])
	var s := Rules.compute(ch)
	ok("Paladin 2 / Monk 1: 10 + 6 + 5, CON (15) +2 each: 27", int(s.hitPoints.max) == 27, s.hitPoints)
	ok("…two d10 and one d8", Play.hit_dice(ch) == [{"die": 10, "left": 2, "total": 2}, {"die": 8, "left": 1, "total": 1}], Play.hit_dice(ch))
	ok("…level 3, +2; at 5 levels +3", s.level == 3 and s.profBonus == 2 and Rules.compute(_path("2014", ["Fighter", "Fighter", "Fighter", "Rogue", "Rogue"])).profBonus == 3)
	ok("…Martial Arts' d4 and Unarmored Defense, Lay on Hands 10", Rules.martial_arts_die(ch) == 4 and Multi.has_unarmored(ch) and _uses(ch).get("Lay on Hands") == 10, _uses(ch))

	# --- spell slots: the rules' own examples
	ch = _path("2014", _times("Ranger", 4) + _times("Wizard", 3))
	ok("2014 ranger 4 / wizard 3 (SRD 5.1's example): 4, 3, 2", _slots(ch) == [4, 3, 2], _slots(ch))
	var cs := SpellList.casters(ch, Rules.compute(ch))
	ok("…three ranger spells known, a spellbook of ten, three wizard cantrips", int(cs[0].spells[1]) == 3 and int(cs[1].spells[1]) == 10 and int(cs[1].cantrips[1]) == 3, cs)
	ok("…no ranger spells above 1st, wizard ones up to 2nd", int(cs[0].max_level) == 1 and int(cs[1].max_level) == 2, cs)
	ch = _path("2024", _times("Ranger", 4) + _times("Sorcerer", 3))
	ok("2024 ranger 4 / sorcerer 3 (SRD 5.2's example): 4, 3, 2", _slots(ch) == [4, 3, 2], _slots(ch))
	cs = SpellList.casters(ch, Rules.compute(ch))
	ok("…five ranger spells, six sorcerer ones and four cantrips", int(cs[0].spells[1]) == 5 and int(cs[1].spells[1]) == 6 and int(cs[1].cantrips[1]) == 4, cs)
	ch = _path("2014", _times("Paladin", 5) + ["Ranger"])
	ok("2014 paladin 5 / ranger 1: the ranger has no Spellcasting yet, so the paladin's own table: 4, 2", _slots(ch) == [4, 2], _slots(ch))
	_up(ch, "Ranger")
	ok("…ranger 2: half of each, 2 + 1: 4, 2", _slots(ch) == [4, 2], _slots(ch))
	ch = _path("2014", _times("Paladin", 5) + ["Fighter"])
	ok("paladin 5 / fighter 1: one casting class, its own table", _slots(ch) == [4, 2], _slots(ch))
	ch = _path("2024", ["Paladin", "Sorcerer"])
	ok("2024 paladin 1 / sorcerer 1: half rounded up, level 2: 3 slots", _slots(ch) == [3], _slots(ch))
	ch = _path("2014", ["Warlock", "Warlock", "Sorcerer"])
	ok("warlock 2 / sorcerer 1: pact slots apart", int(ch.spellSlots.pact.max) == 2 and _slots(ch) == [2], ch.spellSlots)
	ch = _path("2014", ["Fighter", "Wizard"])
	ok("fighter 1 / wizard 1: two slots, INT for its spells", _slots(ch) == [2] and ch.classes[1].spellcasting.ability == "int", [ch.spellSlots, ch.classes[1]])
	Maker.fill_spells(ch)
	ok("…and its places can be filled", SpellList.open(ch, Rules.compute(ch)).is_empty() and ch.spells.filter(func(x): return x.source == "Wizard").size() == 9, ch.spells.map(func(x): return x.name))

	# --- what isn't gained twice
	ch = _path("2014", ["Barbarian", "Monk"])
	var ua := func(c): return c.modifiers.filter(func(m): return m.subType == "unarmored-armor-class").size()
	ok("2014: Unarmored Defense once only: the barbarian's", ua.call(ch) == 1 and ch.features.filter(func(f): return f.name == "Unarmored Defense").size() == 1, ch.features.map(func(f): return f.name))
	ch = _path("2024", ["Barbarian", "Monk"], {"str": 13, "dex": 14, "con": 14, "int": 8, "wis": 18, "cha": 8})
	s = Rules.compute(ch)
	ok("2024: both, the better one counts", ua.call(ch) == 2 and int(s.armorClass.total) == 10 + int(s.abilities.dex.mod) + int(s.abilities.wis.mod), s.armorClass)
	ch = _path("2014", _times("Fighter", 5) + _times("Paladin", 5))
	ok("Extra Attack from two classes: two attacks", Fight.turn_kit(ch, Rules.compute(ch)).attacks == 2, Fight.turn_kit(ch, Rules.compute(ch)))
	var st: Array = ch.features.filter(func(f): return f.source == "Fighting Style").map(func(f): return f.name)
	ok("two Fighting Styles, not the same one", st.size() == 2 and st[0] != st[1], st)
	ch = _path("2014", _times("Cleric", 6) + _times("Paladin", 4))
	ok("2014 cleric 6 / paladin 4 (SRD 5.1's example): Channel Divinity twice", _uses(ch).get("Channel Divinity") == 2 and _uses(ch).size() == _uses(ch).keys().filter(func(k): return not k.begins_with("Channel Divinity (")).size(), _uses(ch))
	ch = _path("2014", _times("Paladin", 3) + _times("Cleric", 6))
	ok("…the other way round too", _uses(ch).get("Channel Divinity") == 2, _uses(ch))
	ch = _path("2024", _times("Cleric", 2) + _times("Paladin", 11))
	ok("2024: each class's Channel Divinity its own: the cleric's 2, the paladin's 3 at 11", _uses(ch).get("Channel Divinity") == 2 and _uses(ch).get("Channel Divinity (Paladin)") == 3, _uses(ch))
	for r in ch.resources:
		r["used"] = 2 if str(r.name).begins_with("Channel") else 0
	Play.short_rest(ch)
	ok("…one of each back on a short rest", ch.resources.filter(func(r): return str(r.name).begins_with("Channel")).all(func(r): return int(r.used) == 1), ch.resources)
	# A draconic sorcerer's hit point a level: a SORCERER level.
	ch = _path("2014", ["Sorcerer", "Fighter", "Fighter"])
	ok("sorcerer 1 / fighter 2: Draconic Resilience gives 1, not 3", int(Rules.compute(ch).hitPoints.max) == 6 + 6 + 6 + 3 * 2 + 1, Rules.compute(ch).hitPoints)
	var preview := LevelUp.max_after(Multi.joined(_path("2014", ["Fighter"]), "Sorcerer"), 1, 4, Maker.class_mods("2014", "Sorcerer", "Draconic", 1))
	ok("…and the window's line counts it: 4 + 2 + 1", int(preview[2]) == 7, preview)

	# --- a class by its own level
	ch = _path("2014", _times("Fighter", 3) + _times("Rogue", 3))
	ok("fighter 3 / rogue 3: Sneak Attack 2d6, both subclasses", Play.sneak_dice(ch) == 2 and ch.classes[0].subclass == "Champion" and ch.classes[1].subclass == "Thief", [Play.sneak_dice(ch), ch.classes])
	ok("the 2014 paladin's styles: no Archery; the ranger's: no Great Weapon", not Maker.styles_for("2014", "Paladin").has("Archery") and Maker.styles_for("2014", "Paladin").has("Protection") and not Maker.styles_for("2014", "Ranger").has("Great Weapon Fighting")
		and Maker.styles_for("2014", "Fighter").size() == 6, [Maker.styles_for("2014", "Paladin").keys(), Maker.styles_for("2014", "Fighter").keys()])

	# --- taking it back: every step, to where it was
	for y in ["2014", "2024"]:
		ch = Maker.make({"year": y, "class": "Paladin", "species": "Human", "scores": GOOD})
		var steps := []
		for cn in ["Paladin", "Monk", "Cleric", "Cleric", "Paladin", "Monk", "Warlock"]:
			steps.append(_picture(ch))
			_up(ch, cn)
		ok(y + ": four classes, level 8", ch.classes.size() == 4 and Rules.compute(ch).level == 8, ch.classes.map(func(c): return [c.name, c.level]))
		ok(y + ": an older level can't be taken back first", not LevelUp.undo(ch, 0) and ch.classes[0].level == 3)
		for i in range(steps.size() - 1, -1, -1):
			var r := LevelUp.newest(ch)
			var done := LevelUp.undo(ch, Multi.names(ch).find(str(r["class"])))
			ok("%s: back to level %d, as it was" % [y, i + 1], done and _picture(ch) == steps[i], [_picture(ch), steps[i]])
	# Every pair of classes, both years: made, played by the engine, every place filled, and back.
	var pairs := 0
	for y in ["2014", "2024"]:
		for a in Multi.NEEDS:
			for b in Multi.NEEDS:
				if a == b:
					continue
				ch = _path(y, [a, b, b, b])
				Maker.fill_spells(ch)
				s = Rules.compute(ch)
				var bad: bool = ch.classes.size() != 2 or s.level != 4 or SpellList.open(ch, s).size() > 0 or ch.classes[1].level != 3
				var seen := {}
				for x in ch.spells:
					bad = bad or seen.has(x.name)
					seen[x.name] = true
				for i in 3:
					bad = bad or not LevelUp.undo(ch, 1)
				bad = bad or ch.classes.size() != 1 or ch.levelUps.size() != 0
				if bad:
					ok("%s %s 1 / %s 3" % [y, a, b], false, [ch.classes, SpellList.open(ch, s)])
				pairs += 1
	ok("264 pairs of classes", pairs == 264, pairs)
	# Another species on a character of two classes: a class's own spells keep their level-ups.
	ch = _path("2024", ["Fighter", "Ranger", "Ranger"])
	Maker.change_species(ch, {"species": "Elf"})
	var hm: Array = ch.spells.filter(func(x): return x.name == "Hunter's Mark")
	ok("an elf now: the ranger's Hunter's Mark once, from the ranger's first level", hm.size() == 1 and str(hm[0].get("levelUp", "")) == str(ch.levelUps[0].id), hm)

	# --- an imported character (D&D Beyond's) takes a class here, and a Refresh keeps it
	var ddb := func(): return {"id": "f", "meta": {"rules": "2014", "source": "dndbeyond", "sourceId": 1}, "identity": {"name": "Bran", "xp": 2700},
		"classes": [{"name": "Fighter", "subclass": "Champion", "level": 3, "hitDie": 10, "hitDiceUsed": 0, "starting": true, "spellcasting": null}],
		"abilities": _abil([16, 14, 14, 8, 14, 10]), "modifiers": [], "hp": {"base": 22, "bonus": 0, "override": null}, "items": [],
		"features": [{"name": "Second Wind", "source": "Fighter"}], "spells": [], "resources": [], "spellSlots": {"pact": null, "standard": []}, "state": {"damage": 0}}
	var f: Dictionary = ddb.call()
	_up(f, "Monk")
	ok("imported: Monk 1 with its armor, die and hit points (28 + 5 + 2)", f.classes[1].name == "Monk" and Multi.has_unarmored(f) and Rules.martial_arts_die(f) == 4 and int(Rules.compute(f).hitPoints.max) == 35, [f.classes, Rules.compute(f).hitPoints.max])
	_up(f, "Monk")
	ok("…Monk 2: its Ki", _uses(f).get("Ki Points") == 2, _uses(f))
	var m := Refresh.merge(f, ddb.call())
	ok("a Refresh without it: both monk levels done again", m.classes.size() == 2 and int(m.classes[1].level) == 2 and _uses(m).get("Ki Points") == 2 and int(Rules.compute(m).hitPoints.max) == int(Rules.compute(f).hitPoints.max), [m.classes, _uses(m)])
	var caught: Dictionary = ddb.call()
	caught.classes.append({"name": "Monk", "subclass": null, "level": 2, "hitDie": 8, "hitDiceUsed": 0, "starting": false, "spellcasting": null})
	m = Refresh.merge(f, caught)
	ok("…with it on D&D Beyond: theirs, ours dropped", m.classes.size() == 2 and m.levelUps.is_empty() and not Multi.has_unarmored(m), [m.classes, m.levelUps])
	var fw: Dictionary = ddb.call()
	_up(fw, "Wizard")
	ok("imported: Wizard 1 can cast", _slots(fw) == [2] and Rules.compute(fw).casting.size() == 1 and int(Rules.compute(fw).casting[0].dc) == 9, [fw.spellSlots, Rules.compute(fw).casting])
	m = Refresh.merge(fw, ddb.call())
	ok("…after a Refresh too", _slots(m) == [2] and Rules.compute(m).casting.size() == 1, [m.spellSlots, m.classes])
	# An Eldritch Knight (its own table isn't in the free rules) and a wizard: the multiclass table.
	var ek: Dictionary = ddb.call()
	ek.classes[0].merge({"subclass": "Eldritch Knight", "spellcasting": {"ability": "int", "pact": false, "slotRow": [], "multiclassDivisor": 3, "multiclassRoundUp": false}}, true)
	ek.spellSlots.standard = [{"level": 1, "max": 2, "used": 1}]
	_up(ek, "Wizard")
	ok("Eldritch Knight 3 / wizard 1: level 2 on the table: 3, the one spent stays spent", _slots(ek) == [3] and int(ek.spellSlots.standard[0].used) == 1, ek.spellSlots)
	# Not twice, not a class the free rules don't have, not past 20.
	ok("a class you have, or one we don't know: not taken", LevelUp.apply(ek, 0, {"join": "Wizard"}).is_empty() and LevelUp.apply(ek, 0, {"join": "Artificer"}).is_empty() and ek.classes.size() == 2)
	ch = Maker.make({"class": "Fighter", "level": 20})
	ok("level 20: no other class, and nothing left behind", LevelUp.apply(ch, 0, {"join": "Rogue"}).is_empty() and ch.classes.size() == 1, ch.classes)
	_ui.call_deferred()

func _abil(a: Array) -> Dictionary:
	var out := {}
	for i in 6:
		out[Rules.ABILS[i]] = {"base": a[i], "bonus": 0, "override": null}
	return out

# What a character is, to compare: the classes, hit points, slots, uses, features, bonuses and spells.
func _picture(ch: Dictionary) -> Array:
	var s := Rules.compute(ch)
	return [ch.classes.map(func(c): return [c.name, int(c.level), c.subclass, c.spellcasting]), s.hitPoints.max, s.armorClass.total, _slots(ch), ch.spellSlots.pact,
		ch.resources.map(func(r): return [r.name, int(r.max), r.reset]), ch.features.map(func(f): return [f.name, f.source]), ch.modifiers.size(), ch.spells.map(func(x): return [x.name, x.get("alwaysPrepared", false)])]

# ---------- the window, through taps ----------

func _tap(c: Control) -> void:
	if c == null:
		return
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)

func _win() -> Node:
	return root.find_child("LevelUpWindow", true, false)

func _labels() -> Array:
	return _win().find_children("*", "Label", true, false).filter(func(x): return x.is_visible_in_tree()).map(func(x): return str(x.text)) if _win() != null else []

func _find(n: String) -> Control:
	return _win().find_child(n, true, false) if _win() != null else null

func _press(n: String) -> void:
	ok("there's %s to tap" % n, _find(n) != null)
	_tap(_find(n))
	for i in 3:
		await process_frame

func _ui() -> void:
	var ch := Maker.make({"class": "Paladin", "species": "Human", "scores": {"str": 14, "dex": 14, "con": 13, "int": 8, "wis": 13, "cha": 14}, "level": 2})
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	for i in 4:
		await process_frame
	var W = load("res://ui/level_up.gd")
	W.open_level(sh, 0)
	await process_frame
	ok("the window: Paladin 2 → 3, or another class", "Paladin 2 → 3" in _labels() and _find("OtherClass") != null, _labels())
	await _press("OtherClass")
	ok("…the others, the wizard with what it asks for", _find("Join_Monk") != null and "Wizard · INT 13" in _labels() and _find("Join_Paladin") == null, _labels())
	await _press("LevelUpDo")
	ok("…nothing picked: nothing happens", _win() != null and ch.classes.size() == 1)
	await _press("Join_Wizard")
	ok("a wizard with INT 9: said, not blocked", _find("JoinWarning") != null and "INT 13 (yours is 9)" in _find("JoinWarning").text, _labels())
	await _press("Join_Rogue")
	ok("a rogue: Thieves' Tools, and a skill to pick", _labels().any(func(x): return "Thieves' Tools" in x) and _find("Train_stealth") != null and _find("JoinWarning") == null, _labels())
	await _press("Train_acrobatics")
	await _press("Join_Monk")
	ok("a monk: its first level's features, no saves", "NEW AT MONK 1" in _labels() and "Martial Arts" in _labels() and "Unarmored Defense" in _labels(), _labels())
	await _press("HpAvg")
	ok("…a d8: 5 + 2", _find("HpResult") != null and str(_find("HpResult").text).begins_with("The average, 5: 7 more"), _find("HpResult").text if _find("HpResult") else null)
	await _press("LevelUpDo")
	ok("Level up: Paladin 2 / Monk 1", _win() == null and ch.classes.map(func(c): return [c.name, int(c.level)]) == [["Paladin", 2], ["Monk", 1]], ch.classes)
	W.open_xp(sh)
	await process_frame
	await _press("LvMinus0")
	ok("− on the paladin: the monk first", _labels().any(func(x): return x.begins_with("Take back Monk 1 first")), _labels())
	await _press("LvMinus1")
	ok("− on the monk: and the class with it", _labels().any(func(x): return x.begins_with("Take back Monk 1, and the class with it?")), _labels())
	# A rolled die stands: another class and back isn't another roll.
	_win().queue_free()
	for i in 3:
		await process_frame
	W.open_level(sh, 0)
	await process_frame
	await _press("HpRoll")
	await create_timer(0.1).timeout
	var w = _win().get_meta("w")
	var rolled := int(w.st.die)
	w._switch(1, false, "")
	ok("a monk's d8 isn't the paladin's d10", str(w.st.how) == "" and int(w.st.die) == 0, w.st.how)
	w._switch(0, false, "")
	ok("…and back: the paladin's roll still stands", rolled > 0 and int(w.st.die) == rolled and str(w.st.how) == "roll", [rolled, w.st.die, w.st.how])
	print("%d checks, %d failed" % [n_checks, fails])
	quit(1 if fails > 0 or n_checks < 80 else 0)
