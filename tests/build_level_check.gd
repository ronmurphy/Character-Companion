# The level-up window that follows a build (ui/level_up.gd, core/build_plan.gd), pressed through its buttons:
# Your build says, its picks filled in and still to change, Something else, the plan waiting, its spells,
# the choices inside a level, and a plan written for a character already in play (its page over the window).
#   godot --headless --path app -s res://tests/build_level_check.gd
extends SceneTree

const Build := preload("res://core/build_plan.gd")
const Maker := preload("res://core/maker.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rules := preload("res://core/engine.gd")
const U := preload("res://core/util.gd")
const W := preload("res://ui/level_up.gd")

var fails := 0
var n_checks := 0

func ok(what: String, cond: bool, got = null) -> void:
	n_checks += 1
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

func _has(ch: Dictionary, feature: String) -> bool:
	return ch.features.any(func(f): return f.name == feature)

func _said(words: String) -> bool:
	return _labels().any(func(x): return x.contains(words))

func _sheet(ch: Dictionary) -> Control:
	ch.identity["levelling"] = "milestone"
	var sh = load("res://ui/sheet.gd").new().setup(ch)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	for i in 4:
		await process_frame
	return sh

func _open(sh: Control, ci := -1) -> void:
	if _win() != null:
		_win().queue_free()
		for i in 3:
			await process_frame
	W.open_level(sh, ci)
	for i in 2:
		await process_frame

# A page of the creator over the window: the thing with these words, tapped.
func _page() -> Control:
	return root.find_child("MakeQuick", true, false)

func _press_page(say: String) -> void:
	var hit: Control = null
	for x in _page().find_children("*", "Control", true, false):
		if x.has_meta("say") and str(x.get_meta("say")) == say and x.is_visible_in_tree() and not x.is_queued_for_deletion():
			hit = x
	ok("there's a \"%s\" on the plan's page" % say, hit != null)
	_tap(hit)
	for i in 4:
		await process_frame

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

func _run() -> void:
	var raw := {"species": "Human", "scores": {"str": 13, "dex": 14, "con": 12, "int": 9, "wis": 13, "cha": 13}, "spells": ["Shield of Faith", "Bless", "Divine Favor", "Aid"],
		"levels": ["Paladin", {"class": "Paladin", "picks": {"style": ["Dueling"]}}, "Monk", "Monk", {"class": "Monk", "sub": "Way of Shadow"}, {"class": "Monk", "up": {"wis": 1, "dex": 1}}, {"class": "Rogue", "skill": "acrobatics", "picks": {"expertise": ["acrobatics", "athletics"]}}]}
	var ch := Maker.make(Build.choices(Build.clean(raw).build, {"name": "Oren", "id": "bl"}))
	var sh = await _sheet(ch)
	await _open(sh)
	ok("level 2: your build says Paladin 2, with what it brings", "YOUR BUILD SAYS" in _labels() and "Paladin 2" in _labels() and "Dueling, spells, Divine Smite" in _labels(), _labels())
	ok("…from what to what", "Paladin 1  →  Paladin 2" in _labels(), _labels())
	ok("…no class to choose while it speaks", _find("OtherClass") == null and _find("PlanElse") != null)
	ok("…what's coming: Monk 1, 2 and 3", "COMING UP" in _labels() and "Level 3: Monk 1" in _labels() and "Level 5: Monk 3" in _labels() and not "Level 6: Monk 4" in _labels(), _labels())
	ok("…the style it picked, in its words", _said("Dueling: When you are wielding a melee weapon"), _labels())
	await _press("HpAvg")
	await _press("LevelUpDo")
	ok("Paladin 2 by the plan: Dueling, and its spells", ch.classes[0].level == 2 and _has(ch, "Dueling") and ch.spells.any(func(x): return x.name == "Shield of Faith") and not ch.spells.any(func(x): return x.name == "Aid"), ch.spells.map(func(x): return x.name))
	var n_spells: int = ch.spells.size()
	LevelUp.undo(ch, 0)
	ok("…taken back: its spells too, and the plan has it to do again", n_spells > 0 and ch.spells.is_empty() and Build.rest(ch)[0].to == 2, ch.spells.map(func(x): return x.name))
	Maker.level(ch, Build.rest(ch)[0].step)
	# Something else: the plan waits.
	await _open(sh)
	ok("level 3: Monk 1 next, allowed", "Monk 1" in _labels() and "Paladin 2  →  Paladin 2 / Monk 1" in _labels() and _find("JoinWarning") == null, _labels())
	await _press("PlanElse")
	ok("Something else: the classes to choose, the plan unticked", _find("OtherClass") != null and "Paladin 2 → 3" in _labels() and not _win().get_meta("w").st.by_plan)
	ok("…and its next levels wait below", "Level 4: Monk 1" in _labels(), _labels())
	await _press("PlanSays")
	ok("back to the plan", _win().get_meta("w").st.by_plan and _find("OtherClass") == null and str(_win().get_meta("w").st.join) == "Monk")
	await _press("PlanElse")
	await _press("HpAvg")
	await _press("LevelUpDo")
	ok("Paladin 3 instead: the plan waits at Monk 1", ch.classes.size() == 1 and int(ch.classes[0].level) == 3 and Build.rest(ch)[0]["class"] == "Monk" and Build.rest(ch).size() == 5, ch.classes)
	for i in 2:
		Maker.level(ch, Build.rest(ch)[0].step)
	# A book's subclass, the scores of an improvement, and a class joined with its skill and Expertise.
	await _open(sh)
	ok("Monk 3: the book's subclass by its name", _find("SubName") != null and _find("SubName").text == "Way of Shadow", _labels())
	await _press("HpAvg")
	await _press("LevelUpDo")
	ok("…on the sheet", str(ch.classes[1].subclass) == "Way of Shadow", ch.classes[1].subclass)
	await _open(sh)
	ok("Monk 4: WIS and DEX one up, ready but for the hit points", _win().get_meta("w").st.up == {"wisdom": 1, "dexterity": 1}, _win().get_meta("w").st.up)
	await _press("HpAvg")
	var wis: int = Rules.compute(ch).abilities.wis.score
	await _press("LevelUpDo")
	ok("…they are", int(Rules.compute(ch).abilities.wis.score) == wis + 1 and int(ch.classes[1].level) == 4)
	await _open(sh)
	ok("Rogue 1: its skill and what it doubles", "TRAINING" in _labels() and _find("Pick_acrobatics") != null and _win().get_meta("w").st.picks.expertise == ["acrobatics", "athletics"], [_labels(), _win().get_meta("w").st.picks])
	await _press("Pick_persuasion")
	ok("…changed here: Persuasion for the first of them", _win().get_meta("w").st.picks.expertise == ["athletics", "persuasion"], _win().get_meta("w").st.picks)
	await _press("HpAvg")
	await _press("LevelUpDo")
	var twice: Array = ch.modifiers.filter(func(m): return m.type == "expertise").map(func(m): return m.subType)
	ok("…doubled as changed", twice == ["athletics", "persuasion"], twice)
	ok("the plan is done", Build.rest(ch).is_empty())
	await _open(sh)
	ok("after its end: the window as without one", not "YOUR BUILD SAYS" in _labels() and _find("OtherClass") != null, _labels())
	W.open_xp(sh)
	for i in 3:
		await process_frame
	sh.queue_free()
	for i in 3:
		await process_frame

	# A quick character without a plan: the choices inside a level, then a plan written for it in play.
	ch = Maker.make({"class": "Sorcerer", "species": "Human", "level": 2, "scores": {"str": 8, "dex": 13, "con": 14, "int": 10, "wis": 12, "cha": 15}, "id": "bl2"})
	sh = await _sheet(ch)
	await _open(sh)
	ok("no plan: nothing says so", not "YOUR BUILD SAYS" in _labels() and not "COMING UP" in _labels())
	ok("Sorcerer 3: two Metamagic options, the app's lit", "METAMAGIC OPTIONS: PICK 2" in _labels() and _win().get_meta("w").st.picks.metamagic.size() == 2, _labels())
	await _press("Pick_TwinnedSpell")
	ok("…Twinned Spell's words, and one lets go", _said("Twinned Spell: When you cast a spell that targets only one creature") and _win().get_meta("w").st.picks.metamagic.size() == 2 and "Twinned Spell" in _win().get_meta("w").st.picks.metamagic)
	await _press("HpAvg")
	await _press("LevelUpDo")
	ok("…on the sheet", _has(ch, "Twinned Spell") and ch.features.filter(func(f): return f.source == "Metamagic").size() == 2)
	W.open_xp(sh)
	for i in 3:
		await process_frame
	ok("the XP window offers a build", _find("BuildRow") != null and "Follow a build" in _labels(), _labels())
	await _press("BuildRow")
	ok("its page: three levels there already, by a tick", _page() != null and _page().plan.b.levels.size() == 3 and Build.walk(_page().plan.b, [], 20, ch).all(func(r): return r.done), _page().plan.b if _page() else null)
	await _press_page("+ Sorcerer 4")
	await _press_page("+ Another class")
	await _press_page("Warlock")
	await _press_page("Level 4")
	await _press_page("CHA 16")
	await _press_page("Done")
	ok("…planned: Sorcerer 4 with CHA, then Warlock 1", _page().plan.b.levels.slice(3) == [{"class": "Sorcerer", "up": {"cha": 1}}, {"class": "Warlock"}], _page().plan.b.levels)
	ok("…nothing on the character before Keep", not ch.has("build"))
	await _press_page("Keep this build")
	ok("kept: the window says what's next", _page() == null and ch.build.levels.size() == 5 and _said("Next: Sorcerer 4. CHA +1"), _labels())
	await _open(sh)
	ok("level 4 by it: CHA +1, one more to put", _win().get_meta("w").st.up == {"charisma": 1} and "Level 5: Warlock 1" in _labels(), [_win().get_meta("w").st.up, _labels()])
	await _press("PlanAll")
	await _press_page("Take it off")
	ok("taken off from there: the window goes on without", _page() == null and not ch.has("build") and _win() != null and not "YOUR BUILD SAYS" in _labels() and _find("OtherClass") != null, _labels())

	# caught_up: levels the plan didn't have are in it, the character's own plan untouched.
	var p := Maker.make(Build.choices(Build.clean(raw).build))
	Maker.level(p, {"class": "Paladin"})
	Maker.level(p, {"class": "Paladin"})
	var c := Build.caught_up(p)
	ok("caught up: Paladin 3 is in it, before the monk", c.levels.map(func(x): return x["class"]).slice(0, 4) == ["Paladin", "Paladin", "Paladin", "Monk"] and c.levels.size() == 8 and p.build.levels.size() == 7, c.levels.map(func(x): return x["class"]))
	p["classes"][0]["name"] = "Artificer"
	ok("a class the free rules don't have: no plan to follow", not Build.can_follow(p) and Build.can_follow(ch))
	print("%d checks, %d failed" % [n_checks, fails])
	quit(1 if fails > 0 or n_checks < 50 else 0)
