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
	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		errs.append(code + " " + rationale)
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
	var mp = load("res://ui/map_photo.gd").new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": []}, load("res://ui/themes.gd").get_theme("obsidian"))
	root.add_child(mp)
	mp.size = Vector2(412, 900)
	await _frames()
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
