# "Map from a photo" (ui/map_photo.gd): a step built again draws only its new parts. The laptop's log,
# 2026-12-21 14:52: "DM agrees" built the grid step again, and the old map picture, still there until
# the frame ended, drew onto the new one: 73 "Drawing is only allowed inside this node's _draw()"
# errors. The straighten step's two pictures the same. And a photo folder the device hasn't got
# (a laptop's Pictures/Camera) is none, without an error in the log each time; a monster pictures
# folder the device hasn't got the same (core/monsters.gd my_pic).
# Run through tests/all.sh (map_photo_draw), in its own HOME.
extends SceneTree

const MP := preload("res://core/map_photo.gd")

var fails := 0

class Catch extends Logger:
	var errs: Array = []
	# With where it came from: a picture that couldn't be read failed this once in a full run, 2026-12-23, and nothing said which.
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		errs.append("%s %s (%s, %s:%d) %s" % [code, rationale, function, file, line, " ".join(script_backtraces.map(func(b): return b.format()))])
	func _log_message(_message: String, _error: bool) -> void:
		pass

func ok(what: String, cond: bool, got = null) -> void:
	if cond:
		print("PASS ", what)
	else:
		fails += 1
		print("FAIL ", what, "  got: ", got)

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _drawing_errors(c: Catch) -> int:
	return c.errs.filter(func(e): return "Drawing is only allowed" in e).size()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var catch := Catch.new()
	OS.add_logger(catch)
	var mp = load("res://ui/map_photo.gd").new().setup({"identity": {"name": "Eri"}, "maps": []}, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mp)
	mp.size = Vector2(412, 900)
	await _frames()
	await create_timer(0.3).timeout
	ok("a check doesn't open this computer's camera", not CameraServer.monitoring_feeds and mp._feed == null, [CameraServer.monitoring_feeds, mp._feed])
	var img := Image.create(400, 300, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.5, 0.4))

	# Straighten the map, built again (Back from the grid comes here).
	mp._start_straighten(img, "")
	await _frames()
	mp._show_straighten()
	await _frames()
	ok("straighten, built again: no drawing outside a draw", _drawing_errors(catch) == 0, _drawing_errors(catch))

	# Fit the grid, then DM agrees (it builds the step again).
	mp._straight = img
	mp._map_tex = ImageTexture.create_from_image(img)
	mp._sq = MP.default_grid(4.0 / 3.0)
	mp._show_grid()
	await _frames()
	var agree: Control = null
	for l in mp.find_children("*", "Label", true, false):
		if l.text == "DM agrees":
			agree = l.get_parent()
			while agree != null and agree.gui_input.get_connections().is_empty():
				agree = agree.get_parent()  # the chip that takes the tap
	ok("the grid step: DM agrees is there", agree != null)
	if agree != null:
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			agree.gui_input.emit(ev)
	await _frames()
	ok("DM agrees: Confirmed, and no drawing outside a draw (73 errors before)", mp._grid_checked and _drawing_errors(catch) == 0, [mp._grid_checked, _drawing_errors(catch)])

	var errs_then: int = catch.errs.size()
	# A flat picture: one number, the other follows; by hand with Square off (the user's pick A, 2026-12-21).
	var agreed: Array = mp.find_children("*", "Label", true, false).filter(func(l): return l.text in ["DM agrees", "Confirmed"] and not l.is_queued_for_deletion())
	ok("a player's own map still asks the DM", not agreed.is_empty())
	mp.ch["kind"] = "dm"
	mp._flat = true
	mp._show_grid()
	await _frames()
	ok("the DM isn't told to check with the DM", mp._dm_line() == null)
	var press := func(what: String, down: bool):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		mp.find_child(what, true, false).gui_input.emit(ev)
	var n := func() -> Vector2i: return MP.grid_counts(mp._sq)
	ok("starts at 36 × 27", n.call() == Vector2i(36, 27) and mp._fields[true].text == "36" and mp._down_label.text == "× 27 down", [n.call(), mp._fields[true].text])
	press.call("MoreAcross", true)
	press.call("MoreAcross", false)
	ok("a tap on +: one more across, the squares still square", n.call().x == 37 and absf(MP.stretch(mp._sq, 4.0 / 3.0) - 1.0) < 0.001 and not mp._stretch_note.visible, n.call())
	press.call("MoreAcross", true)
	await create_timer(1.2).timeout
	press.call("MoreAcross", false)
	var ran: int = n.call().x
	await create_timer(0.4).timeout
	ok("held: it runs, and stops when let go", ran >= 40 and n.call().x == ran, [ran, n.call().x])
	mp._fields[true].text_changed.emit("43")
	ok("typed: 43 across is 32 down", n.call() == Vector2i(43, 32) and mp._down_label.text == "× 32 down", n.call())
	mp._fields[true].text_changed.emit("4x")
	ok("not a number: nothing changes", n.call() == Vector2i(43, 32), n.call())
	press.call("SquareChip", true)
	press.call("SquareChip", false)
	await _frames()
	mp._fields[false].text_changed.emit("37")
	ok("Square off: both by hand, and it says what that does", n.call() == Vector2i(43, 37) and mp._stretch_note.visible and "15% taller" in mp._stretch_note.text, [n.call(), mp._stretch_note.text])
	press.call("SquareChip", true)
	press.call("SquareChip", false)
	await _frames()
	ok("Square on again: 43 × 32", n.call() == Vector2i(43, 32) and not mp._stretch_note.visible, n.call())
	# A tap on the map moves the figures, never the grid; dragging the gold square fits it.
	var r: Rect2 = mp._map_rect()
	var click := func(at: Vector2, down: bool):
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		mp._map_view.gui_input.emit(ev)
	click.call(r.position + r.size * Vector2(0.71, 0.33), true)
	click.call(r.position + r.size * Vector2(0.71, 0.33), false)
	var home: Dictionary = MP.grid_home(mp._sq)
	ok("a tap: the gold square goes there, the grid still starts in the corner", absf(mp._sq.x - 0.71) < mp._sq.w and absf(mp._sq.y - 0.33) < mp._sq.h and absf(home.x) < 0.0001 and absf(home.y) < 0.0001, mp._sq)
	mp._set_count(true, 50)
	home = MP.grid_home(mp._sq)
	ok("another count: still in the corner, the gold square about where it was", absf(home.x) < 0.0001 and absf(home.y) < 0.0001 and absf(mp._sq.x - 0.71) < 0.05, mp._sq)
	var gold: Vector2 = r.position + (Vector2(mp._sq.x, mp._sq.y) + Vector2(mp._sq.w, mp._sq.h) * 0.1) * r.size
	click.call(gold, true)
	var mv := InputEventMouseMotion.new()
	mv.position = gold + Vector2(2.4, 1.6)
	mp._map_view.gui_input.emit(mv)
	click.call(gold + Vector2(2.4, 1.6), false)
	var put := Vector2(mp._sq.x, mp._sq.y)
	mp._set_count(true, 44)
	ok("fitted by hand: it stays put when the count changes", mp._fitted and put.is_equal_approx(Vector2(mp._sq.x, mp._sq.y)) and absf(MP.grid_home(mp._sq).x) > 0.0001, [put, mp._sq])
	mp._sq = MP.grid_with_count(MP.grid_with_count(mp._sq, 40, true), 31, false)
	mp._counted()
	ok("an agent's count is kept as counted", n.call() == Vector2i(40, 31) and not mp._square)
	# A phone turned on its side: Save the map is still on the screen.
	var save_at := func() -> Rect2:
		for l in mp.find_children("*", "Label", true, false):
			if l.text == "Save the map" and not l.is_queued_for_deletion():
				return l.get_global_rect()
		return Rect2(0, 9999, 0, 0)
	mp.set_anchors_preset(Control.PRESET_TOP_LEFT)
	mp.size = Vector2(780, 360)
	await _frames(6)
	ok("on its side: the map beside the rest, Save on the screen", mp._beside and save_at.call().end.y <= 360.0, [mp._beside, save_at.call()])
	mp.size = Vector2(412, 900)
	await _frames(6)
	ok("upright again: Save under the map", not mp._beside and save_at.call().end.y <= 900.0 and save_at.call().position.y > mp._map_view.get_global_rect().end.y, [mp._beside, save_at.call()])
	ok("no script errors on the way", catch.errs.size() == errs_then, catch.errs.slice(errs_then, errs_then + 3))

	# A folder this device hasn't got.
	var before: int = catch.errs.size()
	var none: Array = MP.list_photos("/nonexistent-cc-folder/Camera")
	ok("a photo folder that isn't there: none, and no error", none.is_empty() and catch.errs.size() == before, catch.errs.slice(before))
	# The same for the monster pictures (Christmas's log, 2026-12-21: "Couldn't open directory
	# …/CharacterCompanion/Monsters" at each start, drawing the map's tokens).
	var Mon = load("res://core/monsters.gd")
	Mon.dir = "/nonexistent-cc-folder/Monsters"
	Mon._my_files = null
	before = catch.errs.size()
	ok("no monster pictures folder: no picture, and no error", Mon.my_pic("goblin") == null and catch.errs.size() == before, catch.errs.slice(before))
	Mon.dir = ""
	Mon._my_files = null

	mp.queue_free()
	await _frames(2)
	print("map_photo_draw_check: %s" % ("all passed" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
