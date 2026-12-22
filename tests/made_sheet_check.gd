# The sheet (ui/sheet.gd) opened on characters made in the app (core/maker.gd): every class, both years,
# level 1 and 5, every tab, on a phone and with a wide window; and the level-up window on one, up a level
# and back. A script error on any of them fails. godot --headless --path . -s res://tests/made_sheet_check.gd
extends SceneTree
const Maker := preload("res://core/maker.gd")
const Sheet := preload("res://ui/sheet.gd")
const LevelUp := preload("res://core/level_up.gd")
const LevelUpUI := preload("res://ui/level_up.gd")
const Rules := preload("res://core/engine.gd")
const Edition := preload("res://core/edition.gd")

var fails := 0

class Ears extends Logger:
	var heard := []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _e: bool, type: int, _b: Array) -> void:
		if type == ERROR_TYPE_SCRIPT:
			heard.append("%s:%d %s %s" % [file, line, function, rationale if rationale != "" else code])

func ok(what: String, good: bool, got = null) -> void:
	if not good:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _initialize() -> void:
	_run.call_deferred()

func _wait(n := 3) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var ears := Ears.new()
	OS.add_logger(ears)
	var seen := 0
	for sz in [Vector2i(412, 915), Vector2i(1280, 800)]:
		root.size = sz
		await _wait()
		for y in ["2014", "2024"]:
			for cn in Maker.classes(y):
				for lv in [1, 5]:
					var ch := Maker.make({"year": y, "class": cn, "level": lv})
					ch["display"] = {"theme": "obsidian", "pictureAsked": true}
					var sh = Sheet.new().setup(ch)
					root.add_child(sh)
					await _wait(2)
					for tb in ["Sheet", "Spells", "Skills", "Features", "Gear", "Notes"]:
						sh.tab = tb
						sh.rebuild()
						await _wait(1)
						seen += 1
					var who := "%s %s %d, %d wide" % [y, cn, lv, sz.x]
					ok(who + ": no script error", ears.heard.is_empty(), ears.heard.slice(0, 2))
					ears.heard.clear()
					sh.queue_free()
					await _wait(1)
	ok("576 tabs opened", seen == 576, seen)
	# A level up in the window, and back: the paladin's second level brings slots, a style and spells.
	root.size = Vector2i(412, 915)
	var ch := Maker.make({"class": "Paladin"})
	ch["display"] = {"theme": "obsidian", "pictureAsked": true}
	var hp := int(Rules.compute(ch).hitPoints.max)
	var sh = Sheet.new().setup(ch)
	root.add_child(sh)
	await _wait()
	LevelUpUI.open_level(sh, 0)
	await _wait()
	ok("the level-up window opens on a made character", sh.find_child("LevelUpWindow", true, false) != null)
	LevelUp.apply(ch, 0, {"die": 6, "how": "avg"})
	var s := Rules.compute(ch)
	ok("paladin 2: slots, Defense's +1, 10 of Lay on Hands", ch.spellSlots.standard.size() == 1 and ch.features.any(func(f): return f.name == "Defense") and ch.resources.any(func(r): return r.name == "Lay on Hands" and int(r.max) == 10) and s.casting.size() == 1,
		[ch.spellSlots, ch.resources, s.casting])
	ok("paladin 2: the average die and CON", int(s.hitPoints.max) == hp + 6 + int(s.abilities.con.mod), [hp, s.hitPoints.max])
	ok("back to 1", LevelUp.undo(ch, 0) and int(Rules.compute(ch).hitPoints.max) == hp and ch.classes[0].spellcasting == null, ch.classes)
	sh.queue_free()
	await _wait()
	ok("no script error at the end", ears.heard.is_empty(), ears.heard.slice(0, 3))
	print("made_sheet: ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails else 0)
