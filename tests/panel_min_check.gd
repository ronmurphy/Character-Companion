# The sheet's narrowest width, docked or floating: 400 (the user's pick B, 2026-12-21,
# mockups/shots/app/panel-min-*.jpg). At 340 the rows of six and the HP buttons were cut off on Christmas.
# A width saved narrower opens at 400, a drag stops there, and every tab of the sheet fits it.
# godot --headless --path . -s res://tests/panel_min_check.gd -- <D&D Beyond JSON>   (tests/all.sh gives it a HOME of its own)
extends SceneTree

const K := preload("res://ui/kit.gd")
const Table := preload("res://ui/table.gd")
const ImportDDB := preload("res://core/import_ddb.gd")
const Update := preload("res://core/update.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	K.S = 1.0
	_run.call_deferred()

func _table(ch: Dictionary) -> Control:
	var tb = Table.new().setup(ch)
	root.add_child(tb)
	tb.size = Vector2(1465, 915)
	await _frames(4)
	return tb

# The sheet's own narrowest: its margins, header and page together (the page can't scroll sideways).
func _need(tb) -> float:
	for c in tb.panel_sheet.get_children():
		if c is MarginContainer:
			return c.get_combined_minimum_size().x
	return INF

func _run() -> void:
	if not OS.get_environment("HOME").begins_with("/tmp"):
		print("FAIL the check's HOME isn't under /tmp: it would write into the app's own settings")
		quit(1)
		return
	var uc := ConfigFile.new()
	uc.load(Update.CFG)
	uc.set_value("u", "checked", Time.get_unix_time_from_system())  # no look for a newer version
	uc.save(Update.CFG)
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not FileAccess.file_exists(args[0]):
		print("SKIP panel_min_check: no character file")
		quit(0)
		return
	var ch: Dictionary = JSON.parse_string(JSON.stringify(ImportDDB.convert(JSON.parse_string(FileAccess.get_file_as_string(args[0])))))

	# 1. Widths saved by an older app, narrower than 400: they open at 400.
	var cf := ConfigFile.new()
	cf.load(Table.PREFS)
	cf.set_value("app", "table_mode", "left")
	cf.set_value("app", "table_folded", "")
	cf.set_value("app", "table_width", "340")
	cf.set_value("app", "table_float", "100,24,340,700,1465,915")
	cf.save(Table.PREFS)
	var tb = await _table(ch)
	ok("a docked width saved at 340 opens at 400", is_equal_approx(tb.panel_w, 400.0), tb.panel_w)
	ok("…and a floating one too", is_equal_approx(tb.float_rect.size.x, 400.0), tb.float_rect)
	ok("the docked panel is drawn 400 wide", is_equal_approx(tb.panel.size.x, 400.0), tb.panel.size)

	# 2. Dragging the inner edge 150 to the left: it stops at 400, and 400 is what's saved.
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.global_position = Vector2(400, 300)
	tb._on_edge(down)
	var mv := InputEventMouseMotion.new()
	mv.global_position = Vector2(250, 300)
	tb._on_edge(mv)
	var up := down.duplicate()
	up.pressed = false
	up.global_position = Vector2(250, 300)
	tb._on_edge(up)
	await _frames(2)
	cf.load(Table.PREFS)
	ok("a drag narrower stops at 400", is_equal_approx(tb.panel_w, 400.0), tb.panel_w)
	ok("…and 400 is saved", str(cf.get_value("app", "table_width", "")) == "400", cf.get_value("app", "table_width", ""))
	# Wider still works.
	tb._on_edge(down)
	mv.global_position = Vector2(500, 300)
	tb._on_edge(mv)
	tb._on_edge(up)
	ok("a drag wider still widens it (500)", is_equal_approx(tb.panel_w, 500.0), tb.panel_w)
	tb.panel_w = 400.0
	tb._layout()
	await _frames(2)

	# 3. Every tab fits 400, a three-class character's Sheet tab too (its hit dice line wraps).
	var wide := []
	for tab in ["Sheet", "Spells", "Skills", "Features", "Gear", "Notes"]:
		tb.panel_sheet.tab = tab
		tb.panel_sheet.rebuild()
		await _frames(3)
		if _need(tb) > 400.0:
			wide.append("%s %d" % [tab, int(_need(tb))])
	ok("every tab of the sheet fits 400", wide.is_empty(), wide)
	tb.queue_free()
	await _frames(2)
	var mc: Dictionary = ch.duplicate(true)
	mc.classes.append({"name": "Barbarian", "level": 3, "hitDie": 12, "hitDiceUsed": 0})
	mc.classes.append({"name": "Wizard", "level": 2, "hitDie": 6, "hitDiceUsed": 1})
	tb = await _table(mc)
	tb.panel_sheet.tab = "Sheet"
	tb.panel_sheet.rebuild()
	await _frames(3)
	ok("three classes: the Sheet tab fits 400 (the hit dice line wraps)", _need(tb) <= 400.0, _need(tb))
	tb.queue_free()
	await _frames(2)
	print("panel_min_check: %s" % ("all passed" if failed == 0 else "%d failed" % failed))
	quit(1 if failed else 0)
