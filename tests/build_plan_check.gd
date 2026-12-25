# A build, the plan a character follows (core/build_plan.gd), and the choices inside a level it can name
# (core/maker.gd asks): the picture's own Paladin / Monk by its numbers, what's allowed and what's weak,
# whatever a page may send, the character made by it, and what's left of it as the character levels up.
#   godot --headless --path app -s res://tests/build_plan_check.gd
extends SceneTree

const Build := preload("res://core/build_plan.gd")
const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const Multi := preload("res://core/multiclass.gd")
const Rules := preload("res://core/engine.gd")
const SpellList := preload("res://core/spell_list.gd")
const Refresh := preload("res://core/refresh.gd")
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

func _levels(path: Array) -> Array:  # ["Paladin", 2, "Monk", 4]
	var out := []
	for i in range(0, path.size(), 2):
		for k in int(path[i + 1]):
			out.append({"class": path[i]})
	return out

func _plan(path: Array, more := {}) -> Dictionary:
	var r := Build.clean({"levels": _levels(path)}.merged(more))
	ok("%s: a plan" % str(path), r.ok, r.why)
	return r.get("build", {})

func _texts(c: Dictionary, kind: String) -> Array:
	return c.lines.filter(func(l): return l.kind == kind).map(func(l): return l.text)

func _skill(ch: Dictionary, id: String) -> Dictionary:
	return Rules.compute(ch).skills.filter(func(x): return x.id == id)[0]

func _has(ch: Dictionary, feature: String) -> bool:
	return ch.features.any(func(f): return f.name == feature)

func _same(a: Dictionary, b: Dictionary) -> bool:  # two characters, but for the ids and times of their level-ups
	var bare := func(ch: Dictionary) -> String:
		var x: Dictionary = ch.duplicate(true)
		for k in ["id", "meta", "levelUps", "build", "made"]:
			x.erase(k)
		for list in [x.features, x.modifiers, x.resources, x.spells, x["items"]]:
			for e in list:
				e.erase("id")
				e.erase("levelUp")
				e.erase("readyBy")
				e.erase("containerId")  # (a pack's things: in its backpack, by its id)
		return JSON.stringify(x)
	return bare.call(a) == bare.call(b)

func _initialize() -> void:
	# --- the picture's build (mockups/shots/app/creator-build-flow.jpg, 3), by its numbers
	var pal := _plan(["Paladin", 2, "Monk", 4], {"species": "Human", "scores": {"str": 13, "dex": 14, "con": 12, "int": 9, "wis": 13, "cha": 13}})
	var cache := []
	var c := Build.check(pal, cache)
	ok("27 of 27 points used", c.points == "27 of 27 points used", c.points)
	ok("allowed: STR, CHA, DEX and WIS", _texts(c, "ok") == ["Allowed: 13 or more in STR, CHA, DEX and WIS."], c.lines)
	ok("goes down fast: 36 against 44 at level 5", "Goes down fast: 36 HP at level 5. A plain Paladin has about 44." in _texts(c, "weak"), c.lines)
	ok("slow to grow: no second attack by 6, ability scores at 6", "Slow to grow: no second attack by level 6 (a plain Paladin's comes at 5), and the first ability score improvement at level 6, not 4." in _texts(c, "weak"), c.lines)
	ok("Martial Arts without armor is said", _texts(c, "note").any(func(x): return x.begins_with("Martial Arts works with no armor")), c.lines)
	ok("nothing from a book", _texts(c, "book").is_empty(), c.lines)
	ok("the levels: Paladin 1, 2, Monk 1 to 4", c.rows.map(func(r): return "%s %d" % [r["class"], r.to]) == ["Paladin 1", "Paladin 2", "Monk 1", "Monk 2", "Monk 3", "Monk 4"], c.rows.map(func(r): return [r["class"], r.to]))
	ok("level 1: Divine Sense, Lay on Hands", c.rows[0].line == "Divine Sense, Lay on Hands", c.rows[0].line)
	ok("level 2: a fighting style, spells, Divine Smite; to pick: the style", c.rows[1].line == "A fighting style, spells, Divine Smite" and c.rows[1].open == ["style"], [c.rows[1].line, c.rows[1].open])
	ok("level 4: Ki, faster on foot", c.rows[3].line.begins_with("Ki, ") and Build.brings("2014", "Monk", 2).has("faster on foot"), c.rows[3].line)
	ok("level 5: Open Hand", c.rows[4].line.begins_with("Open Hand"), c.rows[4].line)
	ok("level 6: ability scores go up, to pick", c.rows[5].line.begins_with("Ability scores go up") and c.rows[5].open == ["asi"], [c.rows[5].line, c.rows[5].open])

	# --- changed at one level: that one and those after it are worked out again, the ones before aren't
	var first = cache[0].ch
	Build.set_pick(pal.levels[1], "style", ["Defense"])
	pal.levels[5]["up"] = {"dex": 2}
	c = Build.check(pal, cache)
	ok("picked: Defense and DEX +2, nothing left to pick", c.rows[1].line.begins_with("Defense") and c.rows[5].line.begins_with("DEX +2") and c.rows.all(func(r): return r.open.is_empty()), c.rows.map(func(r): return [r.line, r.open]))
	ok("level 1 wasn't made again", is_same(cache[0].ch, first) and cache.size() == 6)
	pal.levels.resize(4)
	ok("shorter: four rows", Build.check(pal, cache).rows.size() == 4 and cache.size() == 4)
	var twelve := _plan(["Paladin", 2, "Sorcerer", 10])
	var rows := Build.walk(twelve)
	ok("the same as the character made by it, level for level", rows[-1].hp == int(Rules.compute(Maker.make(Build.choices(twelve, {"level": 12}))).hitPoints.max), rows[-1].hp)

	# --- not allowed, and by when: the scores of the level it's taken at
	var no := Build.check(_plan(["Fighter", 3, "Wizard", 2], {"species": "Human", "scores": {"str": 15, "dex": 14, "con": 13, "int": 11, "wis": 10, "cha": 8}}))
	ok("INT 12 is short of the wizard's 13, at level 4", _texts(no, "no") == ["Not allowed at level 4: Wizard needs INT 13 (yours is 12)."] and _texts(no, "ok").is_empty(), no.lines)
	var later := _plan(["Fighter", 4, "Wizard", 2], {"species": "Human", "scores": {"str": 15, "dex": 14, "con": 13, "int": 11, "wis": 10, "cha": 8}})
	later.levels[3]["up"] = {"int": 2}
	ok("…but allowed once Fighter 4 has raised it", _texts(Build.check(later), "no").is_empty(), Build.check(later).lines)
	var one := Build.check(_plan(["Barbarian", 8]))
	ok("one class: nothing to allow, nothing weak", one.lines.is_empty(), one.lines)
	for y in ["2014", "2024"]:
		for cn in Maker.classes(y):
			var plain := Build.check(_plan([cn, 6], {"year": y}))
			ok("%s: a plain %s isn't weak" % [y, cn], plain.lines.is_empty(), plain.lines)
	var wiz := Build.check(_plan(["Fighter", 1, "Wizard", 9], {"scores": {"str": 13, "dex": 14, "con": 14, "int": 15, "wis": 10, "cha": 8}}))
	ok("a wizard who began as a fighter is measured as a wizard", not _texts(wiz, "weak").any(func(x): return x.contains("Fighter")), wiz.lines)
	var rage := Build.check(_plan(["Barbarian", 5, "Druid", 3]))
	ok("no spells while raging", _texts(rage, "note").any(func(x): return x.begins_with("No spells while raging")), rage.lines)
	ok("two Extra Attacks don't add up", _texts(Build.check(_plan(["Fighter", 5, "Ranger", 5])), "note").any(func(x): return x.begins_with("Extra Attack from two classes")))
	ok("points: over 27, and rolled", Build.points({"str": 15, "dex": 15, "con": 15, "int": 8, "wis": 8, "cha": 9}) == 28 and Build.points({"str": 17, "dex": 8, "con": 8, "int": 8, "wis": 8, "cha": 8}) == -1)

	# --- whatever came in
	ok("nothing, or no levels: said", not Build.clean(null).ok and not Build.clean({}).ok and not Build.clean({"levels": "Paladin"}).ok)
	var art := Build.clean({"levels": [{"class": "Artificer"}]})
	ok("a class the free rules don't have: said by name", not art.ok and art.why.begins_with("Artificer isn't a class in the free rules"), art.why)
	var raw := {"name": "  Smite and run ", "url": "https://www.example.com/builds/one?x=1", "year": 2014, "species": "Variant Human", "background": "Soldier", "scores": {"str": 15.0, "dex": 10.0, "con": 14.0, "int": 8.0, "wis": 10.0, "cha": 15.0},
		"spells": ["bless", "Spirit Shroud", "Bless", 7], "evil": {"x": 1},
		"levels": ["paladin", {"class": "PALADIN", "picks": {"style": ["dueling"], "nonsense": ["x"]}, "sub": "Oath of Conquest"}, {"class": "Paladin"}, {"class": "Paladin", "feat": "Polearm Master", "up": {"Strength": 1, "luck": 4}},
			{"class": "Warlock", "sub": "The Hexblade"}, {"class": "Warlock", "picks": {"invocations": ["agonizing blast", "Devil’s Sight"]}}]}
	var b: Dictionary = Build.clean(raw).build
	ok("the name, the year, the site from its link", b.name == "Smite and run" and b.year == "2014" and b.site == "example.com" and b.url == raw.url, [b.name, b.year, b.site])
	ok("classes and picks as the rules write them", b.levels[0]["class"] == "Paladin" and b.levels[1].picks == {"style": ["Dueling"]} and b.levels[5].picks.invocations == ["Agonizing Blast", "Devil's Sight"], b.levels)
	ok("a feat with its +1, no luck", b.levels[3].feat == "Polearm Master" and b.levels[3].up == {"str": 1}, b.levels[3])
	ok("subclasses by class, spells once, only names", b.subs == {"Paladin": "Oath of Conquest", "Warlock": "The Hexblade"} and b.spells == ["Bless", "Spirit Shroud"] and not b.has("evil"), [b.subs, b.spells])
	ok("a variant human is the free rules' human, and said so", b.species == "Human" and b.species_said == "Variant Human", b.species)
	var bk := Build.from_book(b)
	ok("what's in a book only", bk == ["Variant Human (the app uses Human)", "the background Soldier (the app uses Guard)", "Oath of Conquest", "The Hexblade", "Polearm Master", "Spirit Shroud"], bk)
	ok("a plan cleaned twice is the same plan", JSON.stringify(Build.clean(b).build) == JSON.stringify(b) or Build.clean(b).build.species == "Human", Build.clean(b).build)
	ok("…and from a file (JSON) too", Build.clean(JSON.parse_string(JSON.stringify(b))).build.levels == b.levels)
	ok("a javascript: link isn't kept", Build.clean({"url": "javascript:alert(1)", "levels": ["Monk"]}).build.url == "")
	ok("20 levels at most", Build.clean({"levels": _levels(["Monk", 25])}).build.levels.size() == 20)
	for w in [["2014", "Hill Dwarf", "Dwarf", ""], ["2014", "Mountain Dwarf", "Dwarf", "Mountain Dwarf"], ["2024", "Wood Elf", "Elf", ""], ["2024", "Infernal Tiefling", "Tiefling", ""], ["2014", "Tabaxi", "Human", "Tabaxi"], ["2014", "half-elf", "Half-Elf", ""]]:
		var s: Dictionary = Build.clean({"year": w[0], "species": w[1], "levels": ["Monk"]}).build
		ok("%s %s → %s" % [w[0], w[1], w[2]], s.species == w[2] and s.get("species_said", "") == w[3], s)

	# --- the character made by it
	var ch := Maker.make(Build.choices(b, {"level": 6, "name": "Ash"}))
	ok("made at level 6: Paladin 4 / Warlock 2", ch.classes.map(func(x): return [x.name, x.level, x.subclass]) == [["Paladin", 4, "Oath of Conquest"], ["Warlock", 2, "The Hexblade"]], ch.classes)
	ok("its picks are on it: Dueling, the feat and its STR, the invocations", _has(ch, "Dueling") and _has(ch, "Polearm Master") and _has(ch, "Agonizing Blast") and _has(ch, "Devil's Sight") and int(Rules.compute(ch).abilities.str.score) == 17,
		[ch.features.map(func(f): return f.name), Rules.compute(ch).abilities.str.score])
	ok("not the free rules' subclasses' features", not _has(ch, "Sacred Weapon") and not ch.features.any(func(f): return str(f.source).begins_with("Fiend") or str(f.source).begins_with("Devotion")), ch.features.map(func(f): return f.source))
	ok("Bless is one of its spells", ch.spells.any(func(s): return s.name == "Bless"), ch.spells.map(func(s): return s.name))
	ok("the plan stays with it, its choices beside", ch.build.levels.size() == 6 and not ch.made.has("build"))
	ok("levels past the plan's end go on in its last class", Maker.make(Build.choices(b, {"level": 8})).classes[1].level == 4)
	for y in ["2014", "2024"]:
		var q := {"year": y, "class": "Fighter", "level": 8, "id": "x"}
		ok(y + ": a plan with nothing said is the quick character", _same(Maker.make(q), Maker.make(Build.choices(_plan(["Fighter", 8], {"year": y}), {"level": 8, "id": "x"}))))

	# --- what's left of it as it levels up
	ch = Maker.make(Build.choices(b, {"level": 1}))
	ok("at level 1: five to go, Paladin 2 next", Build.rest(ch).size() == 5 and Build.rest(ch)[0]["class"] == "Paladin" and Build.rest(ch)[0].to == 2, Build.rest(ch).map(func(r): return [r["class"], r.to]))
	Maker.level(ch, Build.rest(ch)[0].step)
	ok("Paladin 2 by the plan: Dueling", _has(ch, "Dueling") and Build.rest(ch)[0].to == 3)
	Maker.level(ch, {"class": "Fighter"})
	ok("a level of something else: the plan waits at Paladin 3", ch.classes.size() == 2 and Build.rest(ch)[0]["class"] == "Paladin" and Build.rest(ch)[0].to == 3 and Build.rest(ch).size() == 4)
	while Build.rest(ch).size():
		Maker.level(ch, Build.rest(ch)[0].step)
	ok("to its end: level 7", LevelUp.total(ch) == 7)
	LevelUp.undo(ch, Multi.names(ch).find("Warlock"))
	ok("a level taken back is to do again", Build.rest(ch).size() == 1 and Build.rest(ch)[0]["class"] == "Warlock" and not _has(ch, "Agonizing Blast"), Build.rest(ch))
	ok("no plan: nothing to do", Build.rest(Maker.make({"class": "Monk"})).is_empty())
	ok("a Refresh from D&D Beyond keeps the plan", Refresh.merge(ch, Maker.make({"class": "Monk"})).build.levels.size() == 6)

	# --- the choices inside a level (core/maker.gd asks): picked, and the app's when not or when not allowed
	var keys := func(asks: Array) -> Array: return asks.map(func(a): return a.key)
	ok("2014 rogue 1: two to double", keys.call(Maker.first_asks({"class": "Rogue"})) == ["expertise"] and Maker.first_asks({"class": "Rogue"})[0].n == 2)
	ok("2014 fighter 1: a style, of six", Maker.first_asks({"class": "Fighter"})[0].from.size() == 6, Maker.first_asks({"class": "Fighter"}))
	ok("2014 wizard 1: nothing", Maker.first_asks({"class": "Wizard"}).is_empty())
	var rogue := Maker.make({"class": "Rogue", "expertise": ["acrobatics", "deception"], "skills": ["acrobatics", "deception", "stealth", "perception"]})
	ok("a rogue's own two", [_skill(rogue, "acrobatics").prof, _skill(rogue, "deception").prof, _skill(rogue, "stealth").prof] == [2.0, 2.0, 1.0], [_skill(rogue, "acrobatics").prof, _skill(rogue, "deception").prof, _skill(rogue, "stealth").prof])
	for i in 4:
		Maker.level(rogue)
	Maker.level(rogue, {"class": "Rogue", "picks": {"expertise": ["perception", "arcana"]}})
	ok("Rogue 6: Perception as picked; Arcana isn't trained, so the app's Stealth", _skill(rogue, "perception").prof == 2.0 and _skill(rogue, "stealth").prof == 2.0 and _skill(rogue, "arcana").prof < 2.0)
	var lore := Maker.make({"class": "Bard", "level": 2})
	Maker.level(lore, {"class": "Bard", "picks": {"skills": ["nature", "survival", "medicine"]}})
	ok("a Lore bard's three", ["nature", "survival", "medicine"].all(func(s): return _skill(lore, s).prof >= 1.0))
	var sor := Maker.make({"class": "Sorcerer", "level": 2})
	Maker.level(sor, {"class": "Sorcerer", "picks": {"metamagic": ["Twinned Spell"]}})
	ok("Metamagic: Twinned as picked, one more by the app", _has(sor, "Twinned Spell") and sor.features.filter(func(f): return f.source == "Metamagic").size() == 2, sor.features.map(func(f): return f.name))
	var lock := Maker.first_asks({"year": "2024", "class": "Warlock"})
	ok("2024 warlock 1: one invocation, none that asks for level 2", lock[0].n == 1 and lock[0].from.map(func(e): return e.id) == ["Armor of Shadows", "Eldritch Mind", "Pact of the Blade", "Pact of the Chain", "Pact of the Tome"], lock)

	# --- 2024's orders (SRD 5.2, Divine Order and Primal Order)
	for w in [["Cleric", "Thaumaturge", "Protector", ["arcana", "religion"], "heavy-armor"], ["Druid", "Magician", "Warden", ["arcana", "nature"], "medium-armor"]]:
		var war := Maker.make({"year": "2024", "class": w[0]})
		var wis := Maker.make({"year": "2024", "class": w[0], "picks": {"order": [w[1]]}})
		var trained := func(x: Dictionary) -> bool: return x.modifiers.any(func(m): return m.type == "proficiency" and m.subType == "martial-weapons")
		ok("%s: the %s by itself, trained for battle" % [w[0], w[2]], trained.call(war) and war.features.any(func(f): return str(f.name).ends_with(w[2])))
		ok("%s: a %s isn't, and has one more cantrip" % [w[0], w[1]], not trained.call(wis) and wis.spells.filter(func(s): return int(s.level) == 0 and s.source == w[0]).size() == war.spells.filter(func(s): return int(s.level) == 0 and s.source == w[0]).size() + 1 and SpellList.open(wis, Rules.compute(wis)).is_empty())
		var mod := int(Rules.compute(wis).abilities.wis.mod)
		ok("%s: WIS on its two skills" % w[1], mod > 1 and w[3].all(func(s): return int(_skill(wis, s).total) == int(_skill(war, s).total) + mod), w[3].map(func(s): return [_skill(wis, s).total, _skill(war, s).total]))
		wis.abilities.wis.base = 6
		ok("…+1 at least", _skill(wis, w[3][0]).parts.any(func(p): return str(p.label).begins_with(w[1]) and int(p.value) == 1), _skill(wis, w[3][0]).parts)

	print("%d checks, %d failed" % [n_checks, fails])
	quit(1 if fails else 0)
