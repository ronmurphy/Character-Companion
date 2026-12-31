# Levelling up (core/level_up.gd; the user's pick 3, 2026-12-12): what a class's next level brings
# by the character's own rules (SRD 5.1 for 2014, 5.2 for 2024), doing it (hit points four ways,
# an Ability Score Improvement or a feat, the features, the slots), taking it back, XP or milestone,
# the pop-up's "due", and doing it again on top of a Refresh from D&D Beyond that's a level behind.
# Hand-made characters only: no one's own file needed.
#   godot --headless --path app -s res://tests/level_up_check.gd
extends SceneTree

const LevelUp := preload("res://core/level_up.gd")
const Rules := preload("res://core/engine.gd")
const Refresh := preload("res://core/refresh.gd")
const LevelUpUI := preload("res://ui/level_up.gd")

var fails := 0

func eq(what: String, a, b) -> void:
	ok(what, a == b, a)

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _abil(s: Array) -> Dictionary:
	var out := {}
	for i in 6:
		out[Rules.ABILS[i]] = {"base": s[i], "bonus": 0, "override": null}
	return out

func warlock() -> Dictionary:  # 2014, Warlock 4 (The Fiend), CON 14, 4,245 XP
	return {"id": "w", "meta": {"rules": "2014"}, "identity": {"name": "Wren", "xp": 4245},
		"classes": [{"name": "Warlock", "subclass": "The Fiend", "level": 4, "hitDie": 8, "hitDiceUsed": 0,
			"spellcasting": {"ability": "cha", "pact": true, "slotRow": [], "multiclassDivisor": 1, "multiclassRoundUp": false}}],
		"abilities": _abil([10, 14, 14, 12, 10, 17]), "modifiers": [], "hp": {"base": 23, "bonus": 0, "override": null},
		"features": [{"name": "Pact Boon", "source": "Warlock 3", "kind": "class"}], "spellSlots": {"pact": {"level": 2, "max": 2, "used": 1}, "standard": []},
		"state": {"damage": 0}}

func fighter() -> Dictionary:  # 2024, Fighter 3 (Champion), STR 16 CON 15
	return {"id": "f", "meta": {"rules": "2024"}, "identity": {"name": "Bran", "xp": 2700},
		"classes": [{"name": "Fighter", "subclass": "Champion", "level": 3, "hitDie": 10, "hitDiceUsed": 0, "spellcasting": null}],
		"abilities": _abil([16, 12, 15, 8, 10, 10]), "modifiers": [], "hp": {"base": 24, "bonus": 0, "override": null},
		"features": [], "spellSlots": {"pact": null, "standard": []}, "state": {"damage": 0}}

func _initialize() -> void:
	# --- the data: both rules, all 12 classes, 20 levels each
	for y in ["2014", "2024"]:
		var cl: Dictionary = LevelUp.data(y).get("classes", {})
		ok("%s: 12 classes, every level 1–20" % y, cl.size() == 12 and cl.values().all(func(c): return range(1, 21).all(func(i): return c.levels[i] is Dictionary)), cl.size())
	# --- 2014 Warlock 4 → 5
	var w := warlock()
	var p := LevelUp.plan(w, 0)
	ok("Warlock 4 → 5, d8, proficiency +2 → +3", p.ok and p.to == 5 and p.die == 8 and p.prof == [2, 3], p)
	ok("no ASI at 5; the Fiend (the free rules' subclass) found, nothing new for it at 5", p.asi == "" and p.sub_name == "Fiend" and p.sub_features.is_empty() and p.sub_note == "", [p.asi, p.sub_name, p.sub_note])
	ok("pact slots 2 of level 2 → 2 of level 3", p.slots == "Spell slots: 2 pact (level 2) → 2 pact (level 3)", p.slots)
	ok("invocations 2 → 3, spells known 5 → 6", "Eldritch Invocations 2 → 3" in p.extra and "Spells known 5 → 6" in p.spells, [p.extra, p.spells])
	ok("hit dice 4 → 5 (d8)", p.hit_dice == "Hit dice 4 → 5 (d8)", p.hit_dice)
	var hp0 := int(Rules.compute(w).hitPoints.max)
	ok("max HP after a 5 on the d8: +5 and +2 for CON", LevelUp.max_after(w, 0, 5) == [hp0, hp0 + 7, 7], LevelUp.max_after(w, 0, 5))
	ok("average of a d8 is 5, of a d10 6, of a d12 7", LevelUp.average(8) == 5 and LevelUp.average(10) == 6 and LevelUp.average(12) == 7)
	ok("XP 4,245: level 5 isn't due (6,500)", LevelUp.due(w) == 0)
	w.identity.xp = 6620
	ok("XP 6,620: level 5 is due", LevelUp.due(w) == 5)
	LevelUp.set_mode(w, "milestone")
	ok("…not with milestone levelling", LevelUp.due(w) == 0)
	LevelUp.set_mode(w, "xp")
	var rec := LevelUp.apply(w, 0, {"die": 8, "how": "max", "text": "Max: 8"})
	ok("levelled: Warlock 5, max HP +10 (8 + 2)", w.classes[0].level == 5 and int(Rules.compute(w).hitPoints.max) == hp0 + 10, [w.classes[0].level, Rules.compute(w).hitPoints.max])
	ok("pact slots now level 3; the one spent stays spent", w.spellSlots.pact.level == 3 and w.spellSlots.pact.max == 2 and w.spellSlots.pact.used == 1, w.spellSlots)
	ok("the pop-up asked: not due again for 5", LevelUp.asked(w) == 5 and LevelUp.due(w) == 0, LevelUp.asked(w))
	ok("the record is kept", (w.levelUps as Array).size() == 1 and rec.to == 5 and rec.how == "max")
	# --- taking it back
	ok("− takes back the app's level-up", LevelUp.undo(w, 0) and w.classes[0].level == 4 and int(Rules.compute(w).hitPoints.max) == hp0
		and w.spellSlots.pact.level == 2 and (w.levelUps as Array).is_empty(), [w.classes[0].level, Rules.compute(w).hitPoints.max, w.spellSlots])
	ok("…not a level from D&D Beyond", not LevelUp.undo(w, 0) and w.classes[0].level == 4)
	# --- 2024 Fighter 3 → 4: the ASI as a feat
	var f := fighter()
	var q := LevelUp.plan(f, 0)
	ok("Fighter 3 → 4: an ASI level, d10, nothing else new", q.asi == "asi" and q.die == 10 and q.features.is_empty(), [q.asi, q.features])
	ok("its own numbers: Second Wind 3 uses, 4 Weapon Mastery weapons", "Second Wind uses 2 → 3" in q.extra and "Weapon Mastery weapons 3 → 4" in q.extra, q.extra)
	var fe := LevelUp.feats(f, "asi", 4)
	ok("2024 feats at 4: Grappler first (+1 STR or DEX), then the origin ones and a fighter's styles (tests/srd_duet_1223_check.gd)", fe[0].name == "Grappler" and fe[0].asi.from == ["strength", "dexterity"]
		and fe.map(func(x): return x.type).all(func(x): return x in ["general", "origin", "fighting-style"]) and fe.size() == 11, fe.map(func(x): return x.name))
	var str0 := int(Rules.compute(f).abilities.str.score)
	LevelUp.apply(f, 0, {"die": 6, "how": "avg", "up": {"strength": 2}})
	ok("ASI +2 STR: 16 → 18, labelled", int(Rules.compute(f).abilities.str.score) == str0 + 2
		and Rules.compute(f).abilities.str.parts.any(func(x): return str(x.label) == "Level 4: Ability Score Improvement"), Rules.compute(f).abilities.str)
	ok("no slots for a fighter", f.spellSlots.standard.is_empty() and f.spellSlots.pact == null)
	var q5 := LevelUp.plan(f, 0)
	ok("Fighter 5 (2024): Extra Attack and Tactical Shift, with their text", q5.features.map(func(x): return x.name) == ["Extra Attack", "Tactical Shift"] and str(q5.features[0].text).length() > 40, q5.features)
	LevelUp.apply(f, 0, {"die": 6, "how": "avg"})
	ok("…on the Features list, from Fighter 5", f.features.filter(func(x): return x.source == "Fighter 5").map(func(x): return x.name) == ["Extra Attack", "Tactical Shift"], f.features)
	LevelUp.undo(f, 0)
	ok("taken back: gone from the list", not f.features.any(func(x): return x.source == "Fighter 5") and f.classes[0].level == 4)
	# --- the subclass at the level it's chosen; the counters that grow
	var f2 := fighter()
	f2.classes[0].level = 2
	f2.classes[0].subclass = null
	f2["resources"] = [{"name": "Second Wind", "max": 2, "used": 1, "reset": "short"}, {"name": "Action Surge", "max": 1, "used": 0}]
	var q3 := LevelUp.plan(f2, 0)
	ok("2024 Fighter 2 → 3: the free rules' subclass offered (Champion), with its level 3 features", q3.choose_sub.size() == 1 and q3.choose_sub[0].name == "Champion" and q3.choose_sub[0].features.size() >= 1, q3.choose_sub)
	LevelUp.apply(f2, 0, {"die": 6, "how": "avg", "sub": "Champion"})
	ok("…chosen: a Champion, its features on the list", f2.classes[0].subclass == "Champion" and f2.features.any(func(x): return x.source == "Champion 3"), [f2.classes[0].subclass, f2.features.map(func(x): return x.source)])
	var q4 := LevelUp.plan(f2, 0)
	ok("Fighter 3 → 4: the Second Wind counter goes up 2 → 3", q4.res == [{"name": "Second Wind", "from": 2, "to": 3}], q4.res)
	LevelUp.apply(f2, 0, {"die": 6, "how": "avg", "up": {"strength": 2}})
	ok("…on the sheet: max 3, the one used stays used", f2.resources[0].max == 3 and f2.resources[0].used == 1, f2.resources[0])
	LevelUp.undo(f2, 0)
	ok("…taken back: max 2", f2.resources[0].max == 2)
	LevelUp.undo(f2, 0)
	ok("Fighter 3 taken back: no subclass, its features gone", f2.classes[0].subclass == null and not f2.features.any(func(x): return x.source == "Champion 3"), f2.classes[0])
	var b14 := warlock()
	b14.meta.rules = "2014"
	b14.classes = [{"name": "Wizard", "subclass": null, "level": 1, "hitDie": 6, "spellcasting": {"pact": false, "multiclassDivisor": 1, "multiclassRoundUp": false}}]
	b14.spellSlots = {"pact": null, "standard": [{"level": 1, "max": 2, "used": 0}]}
	ok("2014 Wizard 1 → 2: Evocation offered (the 2014 wizard chooses at 2)", LevelUp.plan(b14, 0).choose_sub.map(func(x): return x.name) == ["Evocation"])
	# --- a feat instead (2014): Grappler
	var w2 := warlock()
	w2.classes[0].level = 3
	w2.spellSlots.pact = {"level": 2, "max": 2, "used": 0}
	var p4 := LevelUp.plan(w2, 0)
	w2.abilities.str.base = 13
	ok("2014 Warlock 3 → 4: ASI; the feat offered with STR 13 is Grappler", p4.asi == "asi" and LevelUp.feats(w2, "asi", 4).map(func(x): return x.name) == ["Grappler"])
	LevelUp.apply(w2, 0, {"die": 5, "how": "avg", "feat": {"name": "Grappler", "text": "x"}})
	ok("the feat is on the Features list", w2.features.any(func(x): return x.name == "Grappler" and x.kind == "feat"))
	# --- multiclass slots: Wizard 3 / Cleric 1 (2014) → caster level 5 with Wizard 4
	var mc := {"meta": {"rules": "2014"}, "classes": [
		{"name": "Wizard", "level": 3, "hitDie": 6, "spellcasting": {"pact": false, "multiclassDivisor": 1, "multiclassRoundUp": false}},
		{"name": "Cleric", "level": 1, "hitDie": 8, "spellcasting": {"pact": false, "multiclassDivisor": 1, "multiclassRoundUp": false}}],
		"spellSlots": {"pact": null, "standard": [{"level": 1, "max": 4, "used": 0}, {"level": 2, "max": 3, "used": 0}]}}
	var s5 = LevelUp.slots_for(mc, 0)
	ok("multiclass: caster level 5 → 4/3/2", s5 is Dictionary and s5.standard.map(func(x): return x.max) == [4, 3, 2], s5)
	# --- an Eldritch Knight alone: the app can't tell its slots
	var ek := {"meta": {"rules": "2014"}, "classes": [{"name": "Fighter", "subclass": "Eldritch Knight", "level": 3, "hitDie": 10,
		"spellcasting": {"pact": false, "multiclassDivisor": 3, "multiclassRoundUp": false}}], "spellSlots": {"pact": null, "standard": [{"level": 1, "max": 2}]}}
	ok("Eldritch Knight: slots left for D&D Beyond, with a note", LevelUp.slots_for(ek) == null and str(LevelUp.plan(ek, 0).slots).begins_with("Spell slots: check"), LevelUp.plan(ek, 0).slots)
	ok("…and its subclass isn't the free rules' one: a note", str(LevelUp.plan(ek, 0).sub_note).begins_with("Eldritch Knight isn't in the free rules"))
	# --- a Refresh from D&D Beyond still at Warlock 4: the app's level-up is done again; XP kept
	var a := warlock()
	a.identity.xp = 6620
	LevelUp.apply(a, 0, {"die": 4, "how": "roll", "text": "1d8 (4)"})
	var ddb := warlock()
	ddb.identity.xp = 4245
	var m := Refresh.merge(a, ddb)
	ok("Refresh a level behind: still Warlock 5, its HP and slots, the higher XP", m.classes[0].level == 5 and int(Rules.compute(m).hitPoints.max) == int(Rules.compute(a).hitPoints.max)
		and m.spellSlots.pact.level == 3 and int(m.identity.xp) == 6620 and (m.levelUps as Array).size() == 1, [m.classes[0].level, Rules.compute(m).hitPoints.max, m.spellSlots, m.identity.xp])
	var ddb5 := warlock()
	ddb5.classes[0].level = 5
	var m5 := Refresh.merge(a, ddb5)
	ok("Refresh with level 5 on D&D Beyond: D&D Beyond's level, the record dropped", m5.classes[0].level == 5 and (m5.get("levelUps", []) as Array).is_empty() and int(m5.hp.base) == 23, [m5.classes[0].level, m5.get("levelUps"), m5.hp])
	# --- level 20, and a class outside the free rules
	var top := fighter()
	top.classes[0].level = 20
	ok("level 20: no more", not LevelUp.plan(top, 0).ok and LevelUp.plan(top, 0).why == "Level 20 is the highest.")
	var odd := fighter()
	odd.classes[0].name = "Blood Hunter"
	ok("a class the free rules don't have: said", not LevelUp.plan(odd, 0).ok and str(LevelUp.plan(odd, 0).why).begins_with("Blood Hunter isn't in the free rules"))
	_ui.call_deferred()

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

func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(x): return x.is_visible_in_tree()).map(func(x): return str(x.text)) if n != null else []

func _win() -> Node:
	return root.find_child("LevelUpWindow", true, false)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _by_text(n: Node, text: String) -> Control:
	for l in n.find_children("*", "Label", true, false):
		if str(l.text) == text:
			var c: Node = l
			while c != null and c != n and c.gui_input.get_connections().is_empty():
				c = c.get_parent()
			return c as Control
	return null

func _sheet_for(c: Dictionary):
	var sh = load("res://ui/sheet.gd").new().setup(c)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	await _frames(4)
	return sh

func _ui() -> void:
	var w := warlock()
	var sh = await _sheet_for(w)
	var bar: Control = sh.find_child("XpBar", true, false)
	ok("the bar under the class line: Level 4, 4,245 / 6,500 XP", bar != null and bar.state().level == "Level 4" and bar.state().more == "4,245 / 6,500 XP", bar.state() if bar else null)
	# The most letters that fit, level and rest together.
	var fit := func(most: int, level: String, more: String, brief := ""): return " · ".join(bar.line({"level": level, "more": more, "brief": brief}, func(lv, w): return (lv + w).length() <= most))
	eq("no room for it: the XP bar leaves \" XP\" off whole", [fit.call(99, "Level 5", "6,500 / 14,000 XP"), fit.call(22, "Level 5", "6,500 / 14,000 XP")], ["Level 5 · 6,500 / 14,000 XP", "Level 5 · 6,500 / 14,000"])
	eq("high up, the XP in short, whatever the room; then Lv, before the next level's number goes", [99, 22, 19, 17, 15, 12, 3].map(func(n): return fit.call(n, "Level 13", "130,233 / 140,000 XP", "130k / 140k XP")),
		["Level 13 · 130k / 140k XP", "Level 13 · 130k / 140k XP", "Level 13 · 130k / 140k", "Lv 13 · 130k / 140k", "Lv 13 · 130k XP", "Lv 13 · 130k XP", "Lv 13 · 130k"])
	eq("low down, in short only where it doesn't fit", [99, 23, 21, 16].map(func(n): return fit.call(n, "Level 10", "64,500 / 85,000 XP", "64k / 85k XP")) + [fit.call(99, "Level 11", "85,000 / 100,000 XP", "85k / 100k XP"), fit.call(99, "Level 20", "355,000 XP", "355k XP")],
		["Level 10 · 64,500 / 85,000 XP", "Level 10 · 64,500 / 85,000", "Level 10 · 64k / 85k XP", "Lv 10 · 64k / 85k", "Level 11 · 85k / 100k XP", "Level 20 · 355k XP"])
	eq("a level that's ready, where the line is short of room", fit.call(28, "Level 14 is ready", "tap to level up"), "Lv 14 is ready · tap to level up")
	eq("in short: never rounded up", [130233, 139999, 14000, 4245, 6500, 6000, 950, 0].map(func(x): return bar.short(x)), ["130k", "139k", "14k", "4.2k", "6.5k", "6k", "950", "0"])
	ok("the class line no longer carries the XP", not _labels(sh).any(func(x): return x.contains("4,245 XP")))
	_tap(bar)
	await _frames()
	ok("a tap on the bar: the XP and level window", _win() != null and "Experience and level" in _labels(_win()), _labels(_win()))
	var amt: LineEdit = _win().find_child("XpAmount", true, false)
	amt.text = "2400"
	amt.text_changed.emit("2400")
	_tap(_win().find_child("XpPlus", true, false))
	await _frames()
	ok("+2,400: 6,645 XP, level 5 ready, Level up to 5", "6,645" in _labels(_win()) and "Level 5 is ready" in _labels(_win()) and _win().find_child("LevelUpGo", true, false) != null, _labels(_win()))
	_tap(_by_text(_win(), "Save"))
	await _frames()
	ok("Save: the XP on the character, the window closed", int(w.identity.xp) == 6645 and _win() == null, [w.identity.xp, _win()])
	bar = sh.find_child("XpBar", true, false)  # the sheet was rebuilt
	ok("the bar glows: Level 5 is ready", bar != null and bar.state().ready and bar.state().level == "Level 5 is ready")
	await create_timer(1.3).timeout
	ok("the level-up pops up by itself", _win() != null and "Level 5!" in _labels(_win()) and "Warlock 4 → 5" in _labels(_win()), _labels(_win()))
	ok("…once: asked for 5", LevelUp.asked(w) == 5)
	ok("four ways to the hit points", ["HpRoll", "HpOwn", "HpAvg", "HpMax"].all(func(n): return _win().find_child(n, true, false) != null))
	var tn = load("res://core/table_net.gd").get_net(self)
	tn.process_mode = Node.PROCESS_MODE_DISABLED
	tn.role = "guest"
	tn.house = {"max_hp": "off"}
	_tap(_win().find_child("HpAvg", true, false))
	await _frames()
	ok("at a table without the house rule Max hit points: no Max", _win().find_child("HpMax", true, false) == null and _win().find_child("HpAvg", true, false) != null)
	tn.role = ""
	tn.house = {}
	_tap(_win().find_child("HpAvg", true, false))
	await _frames()
	ok("Average: 5 + 2 CON = 7, 31 → 38", "The average, 5: 7 more hit points, 31 → 38" in _labels(_win()), _labels(_win()))
	_tap(_win().find_child("HpMax", true, false))
	await _frames()
	ok("Max: 8 + 2 = 10, 31 → 41", "The most, 8: 10 more hit points, 31 → 41" in _labels(_win()), _labels(_win()))
	ok("what goes up: proficiency, hit dice, pact slots, invocations; the Fiend's nothing new", ["•  Proficiency bonus +2 → +3", "•  Hit dice 4 → 5 (d8)", "•  Spell slots: 2 pact (level 2) → 2 pact (level 3)", "•  Eldritch Invocations 2 → 3"].all(func(x): return x in _labels(_win())), _labels(_win()))
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("Level up: Warlock 5, 41 HP, the window closed", int(w.classes[0].level) == 5 and int(Rules.compute(w).hitPoints.max) == 41 and _win() == null, [w.classes[0].level, Rules.compute(w).hitPoints.max])
	bar = sh.find_child("XpBar", true, false)
	ok("the bar: Level 5, 6,645 / 14,000 XP", bar.state().level == "Level 5" and bar.state().more == "6,645 / 14,000 XP", bar.state())
	# − takes it back
	sh.open_xp()
	await _frames()
	_tap(_win().find_child("LvMinus0", true, false))
	await _frames()
	ok("−: asks first", _labels(_win()).any(func(x): return x.begins_with("Take back Warlock 5?")), _labels(_win()))
	_tap(_by_text(_win(), "Take it back"))
	await _frames()
	ok("taken back: Warlock 4, 31 HP", int(w.classes[0].level) == 4 and int(Rules.compute(w).hitPoints.max) == 31, [w.classes[0].level, Rules.compute(w).hitPoints.max])
	_tap(_win().find_child("LvMinus0", true, false))
	await _frames()
	ok("…a level from the import: says so, nothing taken", int(w.classes[0].level) == 4 and _labels(_win()).any(func(x): return x.contains("came from")), _labels(_win()))
	_tap(_by_text(_win(), "Cancel"))
	await _frames()
	sh.queue_free()
	# A 2024 fighter's ASI, the app's roll, and "I rolled".
	var f := fighter()
	var sf = await _sheet_for(f)
	LevelUpUI.open_level(sf, 0)
	await _frames()
	ok("Fighter 3 → 4 (2024): a feat, the Ability Score Improvement first", "A FEAT" in _labels(_win()) and _win().find_child("Up_str", true, false) != null, _labels(_win()))
	_tap(_win().find_child("HpRoll", true, false))
	await _frames()
	var res: Label = _win().find_child("HpResult", true, false)
	ok("Roll: the app rolled the d10; no rolling again", res != null and str(res.text).begins_with("Rolled ") and _win().find_child("HpRoll", true, false) == null, res.text if res else null)
	ok("Level up stays dim until the scores are picked", _win().find_child("LevelUpDo", true, false).modulate.a < 0.9)
	_tap(_win().find_child("Up_str", true, false))
	await _frames()
	_tap(_win().find_child("Up_str", true, false))
	await _frames()
	ok("STR 16 → 18", "STR 16 → 18" in _labels(_win()) and _win().find_child("LevelUpDo", true, false).modulate.a > 0.9, _labels(_win()))
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("Fighter 4 with STR 18", int(f.classes[0].level) == 4 and int(Rules.compute(f).abilities.str.score) == 18, [f.classes[0].level, Rules.compute(f).abilities.str.score])
	LevelUpUI.open_level(sf, 0)
	await _frames()
	_tap(_win().find_child("HpOwn", true, false))
	await _frames()
	var pad: Node = null
	for c in root.get_children():
		if c.get_script() == load("res://ui/roll_pad.gd"):
			pad = c
	ok("I rolled: the number pad asks for the d10", pad != null and pad.what == "1d10", pad.what if pad else null)
	if pad:
		pad.done.emit({"n": 7, "total": 9})
		pad.queue_free()
	await _frames()
	res = _win().find_child("HpResult", true, false)
	ok("…the 7 it showed, plus CON", res != null and str(res.text).begins_with("Your d10 showed 7: 9 more hit points"), res.text if res else null)
	sf.queue_free()
	# CON picked at this same level counts in the line (Duet's list, 2026-12-31, M9): 15 → 17, 6 + 3 and one more for each
	# of the 3 levels before.
	var fc := fighter()
	var sc = await _sheet_for(fc)
	LevelUpUI.open_level(sc, 0)
	await _frames()
	for n in ["HpAvg", "Up_con", "Up_con"]:
		_tap(_win().find_child(n, true, false))
		await _frames()
	res = _win().find_child("HpResult", true, false)
	var had := int(Rules.compute(fc).hitPoints.max)
	ok("+2 CON picked: the line says 12 more hit points", res != null and str(res.text) == "The average, 6: 12 more hit points, %d → %d" % [had, had + 12], res.text if res else null)
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("…and that's what the level gives", int(Rules.compute(fc).hitPoints.max) == had + 12, Rules.compute(fc).hitPoints.max)
	sc.queue_free()
	# Gauntlets of Ogre Power show STR 19: a level raises the fighter's own 16 (SRD section 1, 2026-12-24:
	# the window went by the 19, so only one more could be picked).
	var g := fighter()
	g["items"] = [{"id": "g", "name": "Gauntlets of Ogre Power", "quantity": 1, "equipped": true, "attuned": true, "requiresAttunement": true,
		"modifiers": [{"type": "set", "subType": "strength-score", "value": 19}]}]
	ok("the gauntlets show STR 19", int(Rules.compute(g).abilities.str.score) == 19, Rules.compute(g).abilities.str)
	var sg = await _sheet_for(g)
	LevelUpUI.open_level(sg, 0)
	await _frames()
	_tap(_win().find_child("HpAvg", true, false))
	await _frames()
	for i in 2:
		_tap(_win().find_child("Up_str", true, false))
		await _frames()
	ok("the window raises their own: STR 16 → 18, and says why it isn't 19", "STR 16 → 18" in _labels(_win()) and _labels(_win()).any(func(x): return x.begins_with("These are your own scores")), _labels(_win()))
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("…and the level has it: 18 of their own, 19 with the gauntlets", int(Rules.own_scores(g).str) == 18 and int(Rules.compute(g).abilities.str.score) == 19, Rules.own_scores(g))
	sg.queue_free()
	var f3 := fighter()
	f3.classes[0].level = 2
	f3.classes[0].subclass = null
	var s3 = await _sheet_for(f3)
	LevelUpUI.open_level(s3, 0)
	await _frames()
	ok("the window offers the subclass: Champion, or another", _win().find_child("Sub_Champion", true, false) != null and _win().find_child("SubOther", true, false) != null)
	_tap(_win().find_child("Sub_Champion", true, false))
	await _frames()
	ok("…Champion: its features shown", "YOUR SUBCLASS" in _labels(_win()) and _labels(_win()).any(func(x): return x.contains("Improved Critical")), _labels(_win()))
	_tap(_win().find_child("HpAvg", true, false))
	await _frames()
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("…levelled: Fighter 3, a Champion", int(f3.classes[0].level) == 3 and f3.classes[0].subclass == "Champion")
	s3.queue_free()
	await _frames()
	# --- a hand-set maximum and +2 CON at 4 (Duet's six-area check, 2026-12-17): 15 → 17, +2 → +3,
	# so d10 avg 6 + 3 + one more for each of the 3 levels before = 12
	var fo := fighter()
	fo.hp["override"] = 31
	var ro := LevelUp.apply(fo, 0, {"die": 6, "how": "avg", "up": {"constitution": 2}})
	ok("+2 CON with a hand-set max: +12 (the toast too), max 43", int(ro.get("hp_add", 0)) == 12 and int(Rules.compute(fo).hitPoints.max) == 43, [ro.get("hp_add"), Rules.compute(fo).hitPoints.max])
	LevelUp.undo(fo, 0)
	ok("…taken back: 31 again", int(Rules.compute(fo).hitPoints.max) == 31, Rules.compute(fo).hitPoints.max)
	var fn := fighter()
	var max0 := int(Rules.compute(fn).hitPoints.max)
	var rn := LevelUp.apply(fn, 0, {"die": 6, "how": "avg", "up": {"constitution": 2}})
	ok("+2 CON, no hand-set max: the toast's +12 is the max's rise", int(rn.get("hp_add", 0)) == 12 and int(Rules.compute(fn).hitPoints.max) == max0 + 12, [rn.get("hp_add"), max0, Rules.compute(fn).hitPoints.max])
	print("level up: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
