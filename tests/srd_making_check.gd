# SRD section 1, making a character (docs/srd/01-making-a-character.md): the rules that no other check
# has, with the books' own examples as the numbers. SRD 5.1 pages 56 to 60, 76 and 78; SRD 5.2 pages 19
# to 27 and 186. Multiclassing's training, slots and 13s are in tests/multiclass_check.gd.
#   godot --headless --path app -s res://tests/srd_making_check.gd
extends SceneTree

const LevelUp := preload("res://core/level_up.gd")
const Maker := preload("res://core/maker.gd")
const Multi := preload("res://core/multiclass.gd")
const Rules := preload("res://core/engine.gd")
const Rewards := preload("res://core/rewards.gd")
const SpellList := preload("res://core/spell_list.gd")
const Play := preload("res://core/play.gd")
const Items := preload("res://core/srd_items.gd")
const U := preload("res://core/util.gd")

const STR := "strength"
var fails := 0

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _scores(s: int, d: int, c: int, i: int, w: int, ch: int) -> Dictionary:
	return {"str": s, "dex": d, "con": c, "int": i, "wis": w, "cha": ch}

# The classes one level after another, each hit die as `die` says (0: the average).
func _path(y: String, path: Array, scores: Dictionary, die := 0) -> Dictionary:
	var ch := Maker.make({"year": y, "class": path[0], "species": "Human", "scores": scores, "level": 1})
	for cn in path.slice(1):
		var ci := Multi.names(ch).find(cn)
		var p := LevelUp.plan(ch if ci >= 0 else Multi.joined(ch, cn), ci if ci >= 0 else ch.classes.size())
		var c := {"die": die if die > 0 else LevelUp.average(int(p.die)), "how": "avg", "text": ""}
		if p.choose_sub.size():
			c["sub"] = str(p.choose_sub[0].name)
		if ci < 0:
			c["join"] = cn
		LevelUp.apply(ch, ci, c)
	return ch

func _times(cn: String, n: int) -> Array:
	var out := []
	out.resize(n)
	out.fill(cn)
	return out

# A sheet by hand: a class, its level and the scores, no more.
func _plain(y: String, cn: String, lv: int, scores: Dictionary) -> Dictionary:
	var ab := {}
	for a in scores:
		ab[a] = {"base": scores[a]}
	return {"meta": {"rules": y, "rulesSet": true}, "identity": {"name": "P"}, "classes": [{"name": cn, "level": lv, "hitDie": 8}], "hp": {"base": 30}, "state": {}, "features": [],
		"spells": [], "abilities": ab, "modifiers": [], "items": [], "resources": []}

func _worn(name: String, y: String) -> Dictionary:
	var it: Dictionary = Items.find(name, y).duplicate(true)
	it.merge({"id": "w", "equipped": true, "attuned": true, "quantity": 1}, true)
	return it

func _passive(ch: Dictionary, id := "perception") -> int:
	return int(Rules.compute(ch).passives.filter(func(p): return p.id == id)[0].total)

func _slots(ch: Dictionary) -> Array:
	return ch.spellSlots.standard.map(func(x): return int(x.max))

func _initialize() -> void:
	_tables()
	_hit_points()
	_raising()
	_passives()
	_together()
	print("srd_making_check: %s" % ("all pass" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)

# --- the tables, written here from the books' pages
func _tables() -> void:
	var xp := [0, 300, 900, 2700, 6500, 14000, 23000, 34000, 48000, 64000, 85000, 100000, 120000, 140000, 165000, 195000, 225000, 265000, 305000, 355000]
	ok("the XP for each level (both years)", Rewards.XP_AT == xp)
	ok("a level is reached at its XP, not one before", range(1, 20).all(func(i): return Rewards.level_for(xp[i]) == i + 1 and Rewards.level_for(xp[i] - 1) == i))
	ok("the proficiency bonus by level: +2 to +6", range(1, 21).all(func(lv): return U.prof_bonus(lv) == 2 + (lv - 1) / 4))
	ok("the modifiers, a score of 1 (−5) to 30 (+10)", U.mod_of(1) == -5 and U.mod_of(3) == -4 and U.mod_of(9) == -1 and U.mod_of(10) == 0 and U.mod_of(15) == 2 and U.mod_of(20) == 5 and U.mod_of(30) == 10)
	ok("27 points: what each score costs", Maker.COST == {8: 0, 9: 1, 10: 2, 11: 3, 12: 4, 13: 5, 14: 7, 15: 9})
	var arr := {"Barbarian": [15, 13, 14, 10, 12, 8], "Bard": [8, 14, 12, 13, 10, 15], "Cleric": [14, 8, 13, 10, 15, 12], "Druid": [8, 12, 14, 13, 15, 10], "Fighter": [15, 14, 13, 8, 10, 12],
		"Monk": [12, 15, 13, 10, 14, 8], "Paladin": [15, 10, 13, 8, 12, 14], "Ranger": [12, 15, 13, 8, 14, 10], "Rogue": [12, 15, 13, 14, 10, 8], "Sorcerer": [10, 13, 14, 8, 12, 15],
		"Warlock": [8, 14, 13, 12, 10, 15], "Wizard": [8, 12, 13, 15, 14, 10]}
	var dice := {"Barbarian": 12, "Fighter": 10, "Paladin": 10, "Ranger": 10, "Sorcerer": 6, "Wizard": 6}
	for y in ["2014", "2024"]:
		var cl := Maker.classes(y)
		ok(y + ": the standard array where each class puts it", arr.keys().all(func(cn): return Rules.ABILS.map(func(a): return int(cl[cn].scores[a])) == arr[cn]))
		ok(y + ": each class's hit die, and its average rounded up", arr.keys().all(func(cn): return int(LevelUp.data(y).classes[cn].die) == int(dice.get(cn, 8))) and [6, 8, 10, 12].map(LevelUp.average) == [4, 5, 6, 7])
		# "You begin with the minimum amount of XP required to reach your starting level": level 10, 64,000.
		ok(y + ": made at level 10: 64,000 XP", int(Maker.make({"year": y, "class": "Fighter", "level": 10}).identity.xp) == 64000)
	var two: Array = Maker.LANGUAGES["2024"]
	ok("2024 speaks Common and two of the nine others", Maker.fill({"year": "2024", "class": "Rogue"}).languages.size() == 3 and two.size() == 9 and "common-sign-language" in two, two)

# --- hit points a level
func _hit_points() -> void:
	# "add the total (minimum of 1) to your Hit Point maximum" (SRD 5.2 page 23): a 1 on the d6 with CON 7.
	var frail := _scores(8, 14, 7, 15, 12, 10)
	for y in ["2014", "2024"]:
		var ch := _plain(y, "Wizard", 3, frail)
		ch.classes[0].hitDie = 6
		var was := int(Rules.compute(ch).hitPoints.max)
		var least := 1 if y == "2024" else -1
		ok(y + ": a 1 on the die with CON −2 gives %d" % least, LevelUp.max_after(ch, 0, 1) == [was, was + least, least], LevelUp.max_after(ch, 0, 1))
		ok(y + ": …a 5 gives 3", LevelUp.max_after(ch, 0, 5)[2] == 3, LevelUp.max_after(ch, 0, 5))
		LevelUp.apply(ch, 0, {"die": 1, "how": "roll", "text": "", "up": {"intelligence": 2}})
		ok(y + ": …and the level gives what it said", int(Rules.compute(ch).hitPoints.max) == was + least and int(ch.levelUps[-1].hp_add) == least, [was, Rules.compute(ch).hitPoints.max, ch.levelUps[-1].hp_add])
		LevelUp.undo(ch, 0)
		ok(y + ": …and − takes the same back", int(Rules.compute(ch).hitPoints.max) == was, [was, Rules.compute(ch).hitPoints.max])
	# Both books' example: level 8, CON 17 → 18. The maximum goes up by 8, besides the level's own.
	for y in ["2014", "2024"]:
		var f := _plain(y, "Fighter", 7, _scores(16, 12, 17, 10, 10, 10))
		var was := int(Rules.compute(f).hitPoints.max)
		LevelUp.apply(f, 0, {"die": 6, "how": "avg", "text": "", "up": {"constitution": 1, "strength": 1}})
		ok(y + ": level 8 with CON 17 → 18: the level's 6 + 3, and 8 more", int(Rules.compute(f).hitPoints.max) == was + 9 + 8 and int(f.levelUps[-1].hp_add) == 17, [was, Rules.compute(f).hitPoints.max, f.levelUps[-1].hp_add])
	# The CON a level's hit points go by isn't a Wild Shape bear's.
	var dr := _plain("2014", "Druid", 5, _scores(8, 12, 12, 10, 16, 10))
	dr.state["shape"] = {"key": "brown-bear", "name": "Brown Bear", "rules": "2014"}
	var bear := Rules.compute(dr)
	ok("as a brown bear, a level's CON is the druid's own", int(bear.abilities.con.mod) == 3 and int(bear.hitPoints.con) == 1, [bear.abilities.con.mod, bear.hitPoints.con])

# --- raising a score: the character's own, 20 at most
func _raising() -> void:
	for y in ["2014", "2024"]:
		var f := _plain(y, "Fighter", 3, _scores(16, 12, 14, 10, 10, 10))
		f["items"] = [_worn("Gauntlets of Ogre Power", y)]
		if int(Rules.compute(f).abilities.str.score) != 19:
			f["items"][0]["modifiers"] = [{"type": "set", "subType": "strength-score", "value": 19}]
		ok(y + ": Gauntlets of Ogre Power show STR 19", int(Rules.compute(f).abilities.str.score) == 19)
		var up := Maker.choice_of(f, LevelUp.plan(f, 0), {"up": {"str": 2}})
		ok(y + ": …and STR 16 still goes up by 2 (to 18)", int(U.dg(up, "up").get(STR, 0)) == 2, up)
		ok(y + ": …the app's own pick too", Maker.improve(f, Maker.classes(y)["Fighter"]).get(STR, 0) == 2, Maker.improve(f, Maker.classes(y)["Fighter"]))
		f.abilities.str.base = 19
		f["items"] = []
		up = Maker.choice_of(f, LevelUp.plan(f, 0), {"up": {"str": 2}})
		ok(y + ": STR 19 goes to 20, no further", int(U.dg(up, "up").get(STR, 0)) == 1, up)

# --- passive scores
func _passives() -> void:
	# SRD 5.2 page 186: level 1, WIS 15, proficient: 14. With advantage on those checks: 19.
	for y in ["2014", "2024"]:
		var ch := _plain(y, "Ranger", 1, _scores(12, 14, 12, 10, 15, 10))
		ch.modifiers = [{"type": "proficiency", "subType": "perception"}]
		ok(y + ": WIS 15, trained in Perception: passive 14", _passive(ch) == 14, _passive(ch))
		ch.modifiers.append({"type": "advantage", "subType": "perception", "from": "A keen eye"})
		ok(y + ": …with advantage 19", _passive(ch) == 19, _passive(ch))
		ok(y + ": …the others as they were", _passive(ch, "insight") == 12 and _passive(ch, "investigation") == 10)
		ch.state["conditions"] = [{"name": "Poisoned"}]
		ok(y + ": …Poisoned as well: neither", _passive(ch) == 14, _passive(ch))
		ok(y + ": Poisoned alone: 5 less", _passive(ch, "insight") == 7, _passive(ch, "insight"))
		ch.state["conditions"] = [{"name": "Exhaustion", "level": 1}]
		ok(y + ": Exhaustion 1: %s" % ("5 less" if y == "2014" else "no disadvantage"), _passive(ch, "insight") == (7 if y == "2014" else 12), _passive(ch, "insight"))
		ch.state["conditions"] = []
		ch.modifiers[1]["restriction"] = "relying on sight"
		var p: Dictionary = Rules.compute(ch).passives[0]
		ok(y + ": an advantage only by sight is said, not counted", int(p.total) == 14 and p.parts.any(func(x): return str(x.label).contains("relying on sight")), p)
		ch.modifiers[1].erase("restriction")
		ch.modifiers.append({"type": "bonus", "subType": "passive-perception", "value": 5, "from": Rules.PDF_FROM, "source": Rules.PDF_FROM})
		ok(y + ": a PDF's own 5 isn't added twice", _passive(ch) == 19, _passive(ch))
	ok("the PDF's name is the reader's", Rules.PDF_FROM == load("res://core/import_pdf.gd").FROM)

# --- several classes together: the books' examples
func _together() -> void:
	var good := _scores(14, 14, 14, 16, 14, 14)
	for y in ["2014", "2024"]:
		# "if you are a cleric 6/fighter 1, you must gain enough XP to reach 8th level".
		var ch := _path(y, _times("Cleric", 6) + ["Fighter"], good)
		ch.identity["xp"] = 33999
		ok(y + ": Cleric 6 / Fighter 1 with 33,999 XP: not yet", LevelUp.due(ch) == 0, LevelUp.due(ch))
		ch.identity.xp = 34000
		ok(y + ": …34,000: level 8", LevelUp.due(ch) == 8, LevelUp.due(ch))
		# "if you are a paladin 5/cleric 5, you have five d10 Hit Dice and five d8".
		ch = _path(y, _times("Paladin", 5) + _times("Cleric", 5), good)
		var by := {}
		for c in ch.classes:
			by[Play.class_die(c)] = by.get(Play.class_die(c), 0) + int(c.level)
		ok(y + ": Paladin 5 / Cleric 5: five d10, five d8", by == {10: 5, 8: 5}, by)
		ok(y + ": Fighter 3 / Rogue 2: +3", int(Rules.compute(_path(y, _times("Fighter", 3) + _times("Rogue", 2), good)).profBonus) == 3)
		# One Armor Class at a time: a monk's 10 + DEX + WIS, not a draconic sorcerer's added to it.
		ch = _path(y, ["Monk", "Sorcerer", "Sorcerer", "Sorcerer"], _scores(10, 16, 12, 10, 16, 14))
		ch["items"] = []
		var s := Rules.compute(ch)
		var want := 10 + int(s.abilities.dex.mod) + maxi(int(s.abilities.wis.mod), maxi(3, int(s.abilities.cha.mod) if y == "2024" else 3))
		ok(y + ": Monk / Sorcerer: the better Armor Class, not both", int(s.armorClass.total) == want, [s.armorClass, want])
	# "the increase is based on your total character level, not your level in a particular class".
	for y in ["2014", "2024"]:
		for w in [[3, "1d10"], [4, "2d10"], [10, "3d10"]]:
			var fw := _path(y, _times("Fighter", w[0]) + ["Wizard"], good)
			Maker.fill_spells(fw)
			var bolt: Array = Rules.compute(fw).spells.filter(func(x): return x.name == "Fire Bolt")
			ok("%s: Fighter %d / Wizard 1: Fire Bolt is %s" % [y, w[0], w[1]], bolt.size() == 1 and str(bolt[0].computed.damage).contains(w[1]), bolt.map(func(x): return x.computed.damage))
	# 2014: Ranger 4 / Wizard 3: 4, 3, 2 slots; three ranger spells of level 1; three cantrips; six of the book's ten.
	var rw := _path("2014", _times("Ranger", 4) + _times("Wizard", 3), good)
	ok("2014 Ranger 4 / Wizard 3: slots 4, 3, 2", _slots(rw) == [4, 3, 2], _slots(rw))
	var srd: Dictionary = LevelUp.data("2014").classes
	ok("…three ranger spells, three wizard cantrips", int(srd["Ranger"].levels[4].get("known", 0)) == 3 and int(srd["Wizard"].levels[3].get("cantrips", 0)) == 3)
	# 2024: Ranger 4 / Sorcerer 3: the same slots; five ranger spells, six sorcerer's, four cantrips.
	var rs := _path("2024", _times("Ranger", 4) + _times("Sorcerer", 3), good)
	ok("2024 Ranger 4 / Sorcerer 3: slots 4, 3, 2", _slots(rs) == [4, 3, 2], _slots(rs))
	srd = LevelUp.data("2024").classes
	ok("…five ranger spells, six sorcerer's, four cantrips", [srd["Ranger"].levels[4].get("prepared", 0), srd["Sorcerer"].levels[3].get("prepared", 0), srd["Sorcerer"].levels[3].get("cantrips", 0)].map(func(x): return int(x)) == [5, 6, 4])
	# Half a paladin's or a ranger's levels: down in 2014, up in 2024 (5 + 2: level 4 or 5's slots).
	ok("2014 Paladin 5 / Cleric 2: 4, 3", _slots(_path("2014", _times("Paladin", 5) + _times("Cleric", 2), good)) == [4, 3])
	ok("2024 Paladin 5 / Cleric 2: 4, 3, 2", _slots(_path("2024", _times("Paladin", 5) + _times("Cleric", 2), good)) == [4, 3, 2])
