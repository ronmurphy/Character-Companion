# The wizard's fill-ins (core/fill_in.gd; the user's pick C + D, 2026-12-12): a feature, feat or spell
# from a book, read on the web and written in the wizard's own words with the numbers in the app's
# own fields, so the app uses it. Checks: the page must have been read, the text mustn't copy it,
# only modifiers the app knows, what the app then does with it (resistance, a bonus to a damage
# type, uses per rest, a bonus action, a spell's damage, save and area), the Yes/No change, the
# level-up record (− takes it back), a Refresh, and the free rules' subclass placeholder.
# Hand-made characters only.
# Run it through tests/all.sh (fill_in): it taps "Fill in with the wizard", so it needs its own
# settings and chats (CC_AGENT_CFG, HOME), never the app's own wizard.
extends SceneTree

const FillIn := preload("res://core/fill_in.gd")
const LevelUp := preload("res://core/level_up.gd")
const Rules := preload("res://core/engine.gd")
const Play := preload("res://core/play.gd")
const Refresh := preload("res://core/refresh.gd")
const Bonus := preload("res://core/bonus.gd")
const Area := preload("res://core/area.gd")
const AgentDesk := preload("res://core/agent_desk.gd")
const Tools := preload("res://core/agent_tools.gd")
const Sheet := preload("res://ui/sheet.gd")

var fails := 0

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

func warlock(sub := "The Celestial", lv := 5) -> Dictionary:  # 2014, CHA 17 (+3)
	return {"id": "w", "meta": {"rules": "2014"}, "identity": {"name": "Wren", "xp": 14500},
		"classes": [{"name": "Warlock", "subclass": sub, "level": lv, "hitDie": 8, "hitDiceUsed": 0,
			"spellcasting": {"ability": "cha", "pact": true, "slotRow": [], "multiclassDivisor": 1, "multiclassRoundUp": false}}],
		"abilities": _abil([10, 14, 14, 12, 10, 17]), "modifiers": [], "hp": {"base": 30, "bonus": 0, "override": null},
		"features": [{"name": "Fey Touched", "source": "Feat", "kind": "feat", "description": ""}],
		"resources": [], "spellSlots": {"pact": {"level": 3, "max": 2, "used": 0}, "standard": []},
		"spells": [{"name": "Guiding Bolt", "level": 1, "prepared": true, "castingTime": "1 action", "source": "Warlock",
			"attack": "ranged", "damage": {"dice": "4d6", "type": "radiant", "scaling": "slot-level", "steps": [{"level": 1, "dice": "1d6"}]}, "description": "x"}],
		"state": {"damage": 0}}

const PAGE_URL := "https://dnd5e.wikidot.com/warlock:celestial"
# A made-up page in the book's manner (not the book's words): what the copy check compares with.
const PAGE := "Radiant Soul. Starting at 6th level, the bond with your patron lets radiant power flow through you. You gain resistance to radiant damage, and once per casting of a spell that deals radiant or fire damage you may add your Charisma modifier to one of its radiant or fire damage rolls against one target."
const OWN := "You resist radiant damage. When a spell of yours deals radiant or fire damage, add your CHA (+3) to one of its damage rolls, against one target."

func soul_op(extra := {}) -> Dictionary:
	var o := {"op": "fill_in", "kind": "feature", "name": "Radiant Soul", "group": "Warlock 6", "feature_kind": "class",
		"source_url": PAGE_URL, "text": OWN,
		"modifiers": [{"type": "resistance", "subType": "radiant"}, {"type": "bonus", "subType": "spell-damage-radiant", "ability": "cha"},
			{"type": "bonus", "subType": "spell-damage-fire", "ability": "cha"}]}  # (one target, really: checked below)
	o.merge(extra, true)
	return o

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_core()
	await _ui()
	print("fill_in: %d failed" % fails if fails else "fill_in: all passed")
	quit(1 if fails else 0)

func _core() -> void:
	var pages := {PAGE_URL: PAGE}
	# --- where it came from, and own words
	ok("the site's name: no www, no path", FillIn.site_of("https://www.dnd5e.wikidot.com/warlock:celestial") == "dnd5e.wikidot.com")
	ok("a page read is found with or without https/www/slash", FillIn.read_link("http://www.dnd5e.wikidot.com/warlock:celestial/", pages) == PAGE_URL)
	ok("own words aren't a copy", not FillIn.copied(OWN, PAGE))
	ok("10 words in a row from the page are", FillIn.copied("You gain resistance to radiant damage, and once per casting of a spell, nice.", PAGE))
	ok("8 are too", FillIn.copied("Fine: you gain resistance to radiant damage, and once. Done.", PAGE))
	ok("7 aren't", not FillIn.copied("Fine: you gain resistance to radiant damage, and. Done.", PAGE))
	# --- building it
	var w := warlock()
	var b := FillIn.build(w, soul_op(), pages)
	ok("Radiant Soul builds: a class feature in Warlock 6, from dnd5e.wikidot.com", b.ok and b.feature.source == "Warlock 6" and b.feature.kind == "class" and b.fill.site == "dnd5e.wikidot.com" and b.fill.read, b)
	ok("its chips: what the app runs", b.view.chips == ["Resistance: radiant", "+3 (CHA) to a spell's radiant damage", "+3 (CHA) to a spell's fire damage"], b.view.chips)
	for case in [[{"source_url": ""}, "no_source"], [{"source_url": "https://example.com/other"}, "source_not_read"],
			[{"text": "Starting at 6th level, the bond with your patron lets radiant power flow through you."}, "copied"],
			[{"modifiers": [{"type": "resistance", "subType": "frightened"}]}, "bad_modifier"],
			[{"modifiers": [{"type": "bonus", "subType": "luck"}]}, "bad_modifier"],
			[{"uses": {"max": 2, "reset": "weekly"}}, "bad_uses"], [{"kind": "power"}, "bad_kind"], [{"text": ""}, "bad_text"],
			[{"activation": "free"}, "bad_activation"]]:
		var e := FillIn.build(w, soul_op(case[0]), pages)
		ok("turned down: %s" % case[1], not e.ok and e.error == case[1], e)
	var un := FillIn.build(w, soul_op({"source_url": "https://example.com/x"}), {}, false)
	ok("a wizard with its own web (the relay): its page as given, marked unseen", un.ok and un.view.read == false and un.fill.read == false)
	var line: Label = load("res://ui/fill_card.gd").source_line({"fb": ThemeDB.fallback_font, "accent": Color.WHITE}, "example.com", false)
	ok("…and the sheet says so", line.text == "This information came from example.com · as the wizard said (the app didn't see the page)", line.text)
	line.free()
	var w2 := warlock()
	w2.features.append({"name": "Radiant Soul", "source": "Warlock 6", "kind": "class", "description": "<p>From D&D Beyond.</p>"})
	ok("a feature with its own text isn't written over", FillIn.build(w2, soul_op(), pages).error == "has_text")
	# --- on the sheet: what the app does with it
	FillIn.put(w, b)
	var c := Rules.compute(w)
	ok("the sheet resists radiant", "Radiant" in c.defenses.resistances, c.defenses.resistances)
	var gb: Dictionary = c.spells.filter(func(s): return s.name == "Guiding Bolt")[0]
	ok("a radiant spell's damage gets +3 (CHA)", int(gb.computed.damage.bonus) == 3 and gb.computed.damage.text == "4d6+3 Radiant", gb.computed.damage)
	ok("…and the roll uses it", Sheet.dice_at(gb, "4d6", 2) == "5d6")
	var w7 := warlock()
	var one := soul_op({"modifiers": [{"type": "bonus", "subType": "spell-damage-fire", "ability": "cha", "restriction": "one target"}]})
	w7.spells.append({"name": "Burst", "level": 3, "prepared": true, "castingTime": "1 action", "range": {"origin": "Ranged", "feet": 150, "aoeType": "Sphere", "aoeValue": 20},
		"save": "dex", "damage": {"dice": "8d6", "type": "fire"}, "description": "x"})
	w7.spells.append({"name": "Bolt", "level": 1, "prepared": true, "castingTime": "1 action", "range": {"origin": "Ranged", "feet": 120}, "attack": "ranged", "damage": {"dice": "3d6", "type": "fire"}, "description": "x"})
	var bo := FillIn.build(w7, one, pages)
	FillIn.put(w7, bo)
	var cs: Array = Rules.compute(w7).spells
	ok("\"one target\": on a one-target spell, not on an area spell", int(cs.filter(func(x): return x.name == "Bolt")[0].computed.damage.bonus) == 3 and int(cs.filter(func(x): return x.name == "Burst")[0].computed.damage.bonus) == 0
		and bo.view.chips[0].contains("one target"), [bo.view.chips])
	ok("the feature is on the Features tab with its source", w.features.any(func(f): return f.name == "Radiant Soul" and f.fill.site == "dnd5e.wikidot.com"))
	var v := FillIn.view_of(w, "feature", w.features.filter(func(f): return f.name == "Radiant Soul")[0])
	ok("the Features tab's chips come from the sheet", v.chips.size() == 3 and v.site == "dnd5e.wikidot.com", v)
	FillIn.put(w, b)
	ok("filling in again replaces, doesn't double", w.features.filter(func(f): return f.name == "Radiant Soul").size() == 1 and w.modifiers.filter(func(m): return m.get("fillOf") == "Radiant Soul").size() == 3)
	FillIn.remove(w, "Radiant Soul")
	ok("taken off: feature and modifiers", not w.features.any(func(f): return f.name == "Radiant Soul") and w.modifiers.is_empty())
	# --- a feat with uses that follow CHA, a bonus action, filling in a name-only feat
	var ft := FillIn.build(w, {"op": "fill_in", "kind": "feat", "name": "Fey Touched", "source_url": PAGE_URL, "text": "You learn Misty Step and cast it once free per long rest; +1 to INT, WIS or CHA (your pick).",
		"activation": "bonus action", "uses": {"max": "cha", "reset": "long"}, "modifiers": [{"type": "bonus", "subType": "charisma-score", "value": 1}]}, pages)
	ok("a feat builds; uses from CHA (+3)", ft.ok and ft.resources[0].max == 3 and ft.resources[0].maxFrom == "cha", ft)
	FillIn.put(w, ft)
	ok("the name-only feat is filled in place (still a Feat)", w.features.size() == 1 and w.features[0].name == "Fey Touched" and w.features[0].kind == "feat" and w.features[0].description != "", w.features)
	ok("CHA 17 → 18; the uses follow (+4)", int(Rules.compute(w).abilities.cha.score) == 18 and Play.trackers(w).any(func(t): return t.name == "Fey Touched" and t.max == 4), Play.trackers(w))
	ok("a bonus action: in the turn strip's bonus list", Bonus.options(w, Rules.compute(w)).any(func(o): return str(o.get("name", "")) == "Fey Touched"), Bonus.options(w, Rules.compute(w)).map(func(o): return o.get("name")))
	Play.set_used(w, Play.trackers(w).filter(func(t): return t.name == "Fey Touched")[0].key, 2)
	Play.long_rest(w)
	ok("a long rest refills it", Play.trackers(w).filter(func(t): return t.name == "Fey Touched")[0].used == 0)
	w.modifiers.append({"type": "bonus", "subType": "charisma-score", "value": 2, "source": "Headband"})
	ok("CHA 18 → 20 from elsewhere (an item): the counter follows at once (+5)", Play.trackers(w).filter(func(t): return t.name == "Fey Touched")[0].max == 5)
	w.modifiers.pop_back()
	# --- a spell
	var sp := FillIn.build(w, {"op": "fill_in", "kind": "spell", "name": "Sun Shard", "source_url": PAGE_URL, "text": "A shard of light bursts at a point you choose: each creature in a 20-foot radius makes a DEX save, taking 6d6 radiant, half as much on a successful save.",
		"level": 3, "castingTime": "1 action", "school": "evocation", "range": {"feet": 120}, "area": {"shape": "sphere", "size": 20}, "save": "dex",
		"damage": {"dice": "6d6", "type": "radiant", "per_slot": "1d6"}, "duration": "Instantaneous", "components": "V, S"}, pages)
	ok("a spell builds: level 3, the warlock's, prepared, the app's own", sp.ok and sp.spell.level == 3 and sp.spell.source == "Warlock" and sp.spell.prepared and sp.spell.srd == "mine", sp)
	FillIn.put(w, sp)
	var ss: Dictionary = Rules.compute(w).spells.filter(func(s): return s.name == "Sun Shard")[0]
	ok("its save and damage", ss.save == "dex" and ss.computed.damage.dice == "6d6" and ss.computed.damage.type == "radiant", ss.computed)
	ok("a higher slot adds 1d6", Sheet.dice_at(ss, "6d6", 5) == "8d6")
	var ar := Area.of_spell(ss)
	ok("its area: a 20-ft sphere on the map", str(ar.get("shape", "")) == "sphere" and int(ar.get("size", 0)) == 20, ar)
	var cg := FillIn.build(w, {"op": "fill_in", "kind": "spell", "name": "Spark", "source_url": PAGE_URL, "text": "A ranged spell attack for 1d10 lightning.",
		"level": 0, "castingTime": "1 action", "attack": "ranged", "range": {"feet": 60}, "damage": {"dice": "1d10", "type": "lightning", "cantrip_grows": true}}, pages)
	ok("a cantrip's dice grow at 5, 11 and 17", cg.ok and cg.spell.damage.steps.map(func(x): return x.dice) == ["2d10", "3d10", "4d10"], cg)
	for bad in [{"level": 10}, {"castingTime": ""}, {"damage": {"dice": "lots", "type": "fire"}}, {"area": {"shape": "blob", "size": 20}}, {"save": "luck"}]:
		var o := {"op": "fill_in", "kind": "spell", "name": "X", "source_url": PAGE_URL, "text": "x", "level": 1, "castingTime": "1 action"}
		o.merge(bad, true)
		ok("a spell turned down: %s" % str(bad.keys()[0]), FillIn.build(w, o, pages).error == "bad_spell")
	# --- the Yes/No change (core/agent_desk.gd)
	var w3 := warlock()
	var d = AgentDesk.new()
	d.ch = w3
	d.read_page(PAGE_URL, PAGE)
	var r: Dictionary = d.propose([soul_op()], "")
	ok("asked: one line, from the site", r.ok and r.lines == ["Add Radiant Soul to your features (from dnd5e.wikidot.com)"], r)
	ok("a copied text is turned down with why", d.propose([soul_op({"text": PAGE})]).error == "copied")
	w3.state["damage"] = 2  # the sheet changes while the player reads: a fill-in still goes on
	ok("Yes puts it on", d.answer(r.id, true) == "applied" and w3.features.any(func(f): return f.name == "Radiant Soul"))
	ok("the pages kept are capped", (func():
		for i in 20:
			d.read_page("https://x.org/%d" % i, "p")
		return d.pages.size() == AgentDesk.PAGES_KEPT).call())
	var tr: Dictionary = Tools.run(d, "fill_in_guide", {})
	ok("the guide: the character's rules, the fields", str(tr.content[0].text).contains("2014 rules") and str(tr.content[0].text).contains("spell-damage-<damage type>"))
	d.read_page(PAGE_URL, PAGE)
	d.asking = "levelup"
	var w4 := warlock()
	d.ch = w4
	var tp: Dictionary = Tools.run(d, "propose_change", {"ops": [soul_op()]})
	ok("while the level-up window asks: no 45-second wait", not tp.has("wait") and str(tp.content[0].text).begins_with("pending"), tp)
	var pid: String = d.pending()[0]
	d.settle(pid, "applied", ["Radiant Soul (with level 6)"])
	ok("settled by the window", d.status(pid) == "applied")
	# --- with a level-up (core/level_up.gd)
	var w5 := warlock()
	var p := LevelUp.plan(w5, 0)
	ok("Warlock 5 → 6 (The Celestial): no free-rules placeholder, the subclass note instead", not p.features.any(func(f): return f.name == "Otherworldly Patron feature") and str(p.sub_note).contains("The Celestial"), p.features)
	var w6 := warlock("", 5)
	p = LevelUp.plan(w6, 0)
	ok("…nor for one with no patron yet: asked for it now, with the levels missed", not p.features.any(func(f): return f.name == "Otherworldly Patron feature") and p.choose_sub.size() == 1 and int(p.sub_since) == 1 and p.choose_sub[0].features.size() > 1, [p.features, p.choose_sub, p.sub_since])
	var fb := FillIn.build(w5, soul_op(), pages)
	var rec := LevelUp.apply(w5, 0, {"die": 5, "how": "avg", "fills": [fb, FillIn.build(w5, {"op": "fill_in", "kind": "feature", "name": "Halo", "group": "Warlock 6", "source_url": PAGE_URL, "text": "Twice per short rest, light flares.", "uses": {"max": 2, "reset": "short"}}, pages)]})
	ok("levelled with the ticked fill-ins", w5.classes[0].level == 6 and w5.features.any(func(f): return f.name == "Radiant Soul" and f.levelUp == rec.id) and "Radiant" in Rules.compute(w5).defenses.resistances, w5.features)
	ok("its counter is on", Play.trackers(w5).any(func(t): return t.name == "Halo" and t.max == 2))
	LevelUp.undo(w5, 0)
	ok("− takes them back with the level", w5.classes[0].level == 5 and not w5.features.any(func(f): return f.name in ["Radiant Soul", "Halo"]) and w5.modifiers.is_empty() and w5.resources.is_empty(), [w5.features, w5.modifiers, w5.resources])
	# The window closed (levelled up) before the wizard's card came: a Yes in the chat ties it to that
	# level (core/level_up.gd tie_fill), so − takes it back too.
	var wl := warlock()
	var recl := LevelUp.apply(wl, 0, {"die": 5, "how": "avg"})
	d.ch = wl
	d.levelup_tie = {"from": d._next, "class": str(recl["class"]), "to": int(recl.to)}
	Tools.run(d, "propose_change", {"ops": [soul_op()]})
	var pidl: String = d.pending()[-1]
	ok("a late Yes in the chat", d.answer(pidl, true) == "applied")
	ok("…tied to level 6: Radiant Soul with the level's id, its resistance on", wl.features.any(func(f): return f.name == "Radiant Soul" and str(f.get("levelUp", "")) == str(recl.id))
		and "Radiant" in Rules.compute(wl).defenses.resistances and (wl.levelUps[-1].features as Array).any(func(f): return f.name == "Radiant Soul"), wl.features)
	LevelUp.undo(wl, 0)
	ok("…and − takes it back with the level", wl.classes[0].level == 5 and not wl.features.any(func(f): return f.name == "Radiant Soul") and wl.modifiers.is_empty(), [wl.features, wl.modifiers])
	var wn := warlock()
	d.ch = wn
	Tools.run(d, "propose_change", {"ops": [soul_op()]})
	d.answer(d.pending()[-1], true)
	ok("not levelled yet: a plain fill-in", wn.features.any(func(f): return f.name == "Radiant Soul" and str(f.get("levelUp", "")) == ""), wn.features)
	d.levelup_tie = {}
	# --- a Refresh from D&D Beyond
	var old := warlock()
	FillIn.put(old, FillIn.build(old, soul_op(), pages))
	old["meta"]["source"] = "dndbeyond"
	var fresh := warlock()
	var out := Refresh.merge(old, fresh)
	ok("Refresh keeps the wizard's fill-in", out.features.any(func(f): return f.name == "Radiant Soul") and "Radiant" in Rules.compute(out).defenses.resistances)
	var fresh2 := warlock()
	fresh2.features.append({"name": "Radiant Soul", "source": "Warlock 6", "kind": "class", "description": "<p>The real text.</p>"})
	var out2 := Refresh.merge(old, fresh2)
	ok("…unless D&D Beyond now has it with its own text", out2.features.filter(func(f): return f.name == "Radiant Soul").size() == 1 and not (out2.features.filter(func(f): return f.name == "Radiant Soul")[0].get("fill") is Dictionary) and out2.modifiers.is_empty())

# ---------- through taps ----------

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

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _win() -> Node:
	return root.find_child("LevelUpWindow", true, false)

func _ui() -> void:
	if OS.get_environment("CC_AGENT_CFG") == "":
		ok("run through tests/all.sh fill_in (its own settings: the taps mustn't reach the app's own wizard)", false)
		return
	var w := warlock()
	w.identity["levelAsked"] = 6  # no pop-up of its own
	var sh = load("res://ui/sheet.gd").new().setup(w)
	root.add_child(sh)
	sh.size = Vector2(412, 915)
	await _frames(4)
	# D: a feat kept by its name on the Features tab
	sh.tab = "Features"
	sh.rebuild()
	await _frames()
	var pill: Control = sh.find_child("FillIn_FeyTouched", true, false)
	ok("Features: a name-only feat gets Fill in with the wizard", pill != null and "No text yet: from a book, kept by its name." in _labels(sh))
	_tap(pill)
	await _frames()
	var d = sh.desk()
	ok("its tap opens the chat; with no wizard set up, it says why", root.find_child("*", true, false) != null and d.messages.size() > 0 and str(d.messages[-1].who) == "note", d.messages.map(func(m): return m.who))
	sh.ask_close()
	await _frames()
	# C: the level-up window's wizard section (Warlock 5 → 6, The Celestial isn't in the free rules)
	load("res://ui/level_up.gd").open_level(sh, 0)
	await _frames()
	ok("level-up: FROM THE WIZARD; no wizard here, so it says how to get one", "FROM THE WIZARD" in _labels(_win()) and _labels(_win()).any(func(x): return x.begins_with("A wizard can look this up")), _labels(_win()))
	ok("…and no free-rules placeholder card", not ("Otherworldly Patron feature" in _labels(_win())))
	# The wizard's answer, as it comes while the window asks (the link itself is the chat's).
	var lw = _win().get_meta("w")
	lw.st.wz = "asking"
	lw.st["wz_from"] = d._next
	lw._wz_desk = d
	d.changed.connect(lw._wizard_changed)
	d.read_page(PAGE_URL, PAGE)
	d.asking = "levelup"
	var r: Dictionary = d.propose([soul_op()], "")
	await _frames()
	ok("the wizard's fill-in: a ticked card, with its source line", r.ok and _win().find_child("WizardCard_RadiantSoul", true, false) != null
		and "This information came from dnd5e.wikidot.com · in the wizard's words" in _labels(_win()), _labels(_win()))
	ok("Level up, add 1", "Level up, add 1" in _labels(_win()))
	_tap(_win().find_child("WizardCard_RadiantSoul", true, false))
	await _frames()
	ok("a tap unticks it: Level up", "Level up" in _labels(_win()) and not ("Level up, add 1" in _labels(_win())))
	_tap(_win().find_child("WizardCard_RadiantSoul", true, false))
	await _frames()
	_tap(_win().find_child("HpAvg", true, false))
	await _frames()
	_tap(_win().find_child("LevelUpDo", true, false))
	await _frames()
	ok("levelled to 6 with Radiant Soul; the change is answered", w.classes[0].level == 6 and w.features.any(func(f): return f.name == "Radiant Soul" and str(f.get("levelUp", "")) != "")
		and d.status(r.id) == "applied" and d.asking == "", [w.classes[0].level, d.status(r.id), d.asking])
	ok("the sheet resists radiant now", "Radiant" in Rules.compute(w).defenses.resistances)
	sh.tab = "Features"
	sh.rebuild()
	await _frames()
	ok("Features: its chips and source line", "Resistance: radiant" in _labels(sh) and "This information came from dnd5e.wikidot.com · in the wizard's words" in _labels(sh), _labels(sh).filter(func(x): return x.contains("radiant") or x.contains("came from")))
	sh.queue_free()
	await _frames()
