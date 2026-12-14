# The DM's rail (ui/dm_rail.gd; the user's pick C, 2026-12-14: mockups/shots/app/dm-rail-how-it-works.jpg):
# on a tablet or a computer the DM's buttons for this part of the night stand down the left; the bar
# keeps the way back, the map, Prep | Play, Freeze and the table's button (the DM chip, which opened
# the same menu, goes); the rest are in •••. A fight switches the rail by itself and gives it back.
# The DM's column moves over, right of it. A phone, or a window too short, keeps the bar as before.
# godot --headless --path . -s res://tests/dm_rail_check.gd -- OUT_DIR
extends SceneTree

const MapView := preload("res://ui/map_view.gd")
const Themes := preload("res://ui/themes.gd")
const TableNet := preload("res://core/table_net.gd")
const DmRail := preload("res://ui/dm_rail.gd")

var failed := 0

func ok(name: String, cond: bool, got = null) -> void:
	print(("PASS " if cond else "FAIL ") + name + ("" if cond else "  got: " + str(got)))
	if not cond:
		failed += 1

func tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)

func _said(n: Node, text: String) -> bool:
	return n != null and n.find_children("*", "Label", true, false).any(func(l): return str(l.text) == text)

func _peer(dev: String, nm: String) -> Dictionary:
	return {"tcp": null, "out": [], "device": dev, "name": nm + "'s phone", "char": nm, "state": "in"}

func _rail(mv) -> Control:
	for c in mv.get_children():
		if c.has_meta("cc_rail") and not c.is_queued_for_deletion():
			return c
	return null

func _more(mv) -> String:
	for c in mv._bar.find_children("*", "", true, false):
		if c is Control and str(c.tooltip_text).begins_with("More: "):
			return str(c.tooltip_text)
	return ""

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var img := Image.create(640, 640, false, Image.FORMAT_RGB8)
	img.save_png(out.path_join("r.png"))
	var toks := [{"id": "eri", "name": "Eri", "owner": "devE", "c": 3, "r": 3}, {"id": "b1", "name": "Bandit", "art": "bandit", "c": 5, "r": 3}]
	var rec := {"map": out.path_join("r.png"), "grid": {"across": 20, "down": 20}, "tokens": toks}
	var dm := {"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}
	var net = TableNet.get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	net.maps_dir = out
	net.ch = dm
	net.role = "host"
	net.shared_file = "r.png"
	net.peers = {1: _peer("devE", "Eri")}
	var me: String = net.device_id()
	var mv = MapView.new().setup(dm, Themes.get_theme("obsidian"))
	mv.on_save = func(): pass
	root.add_child(mv)
	mv.size = Vector2(1100, 760)  # a laptop's window
	await _frames(4)
	mv._rebuild_bar()
	await _frames()

	# ---- 1. Play (the first time): exploring's buttons on the rail ----
	var rail := _rail(mv)
	ok("1. the DM's map on a laptop: the rail", rail != null)
	ok("1. Play: Turns, Free | Speed, Fight!, History and Notes on it",
		rail != null and rail.find_child("TurnsChip", true, false) != null and rail.find_child("SpeedChip", true, false) != null
		and _said(rail, "Fight!") and _said(rail, "History") and _said(rail, "Notes"))
	ok("1. the bar: Prep | Play and Freeze; no DM chip (the table's button opens the same menu)",
		mv._bar.find_child("RailSwitch", true, false) != null and mv._bar.find_child("FreezeChip", true, false) != null and not _said(mv._bar, "DM")
		and mv._bar.find_child("TurnsChip", true, false) == null)
	ok("1. + Token and Tools on it too (monsters mid-fight, the fog room by room); Fit in •••", _said(rail, "+ Token") and rail.find_child("WallsChip", true, false) != null and "Fit" in _more(mv), _more(mv))
	ok("1. the rail sits under the bar, down the left", rail != null and rail.position.x < 40 and rail.position.y >= mv._bar.size.y, rail.position if rail else null)

	# ---- 2. Prep: setting up's ----
	tap(mv._bar.find_child("RailSwitch", true, false))
	await _frames()
	rail = _rail(mv)
	ok("2. Prep: + Token, Tools and Fit on the rail, Turns gone from it", rail != null and _said(rail, "+ Token") and _said(rail, "Fit") and rail.find_child("WallsChip", true, false) != null
		and rail.find_child("TurnsChip", true, false) == null, rail != null)
	ok("2. …Turns and History in •••", "Turns" in _more(mv) and "History" in _more(mv), _more(mv))
	ok("2. …and it's kept (the next time: Prep)", DmRail.mode(net) == "prep")

	# ---- 3. a fight: its buttons by itself; the column right of the rail ----
	net._fight_apply(me, {"op": "start", "ids": ["eri", "b1"]})
	await _frames()
	rail = _rail(mv)
	ok("3. a fight: the bar says so; the rail has All targets, History, Notes", _said(mv._bar, "In a fight") and rail != null and _said(rail, "All targets")
		and _said(rail, "History") and _said(rail, "Notes") and not _said(rail, "Fit"), rail != null)
	var col: Rect2 = mv.column_rect()
	ok("3. …the DM's column (its turn order) right of the rail", col.size.x > 0 and rail != null and col.position.x >= mv.rail_rect().end.x, [col, mv.rail_rect()])
	net._fight_apply(me, {"op": "end"})
	await _frames()
	ok("3. the fight over: back to Prep, as the switch was", _rail(mv) != null and _said(_rail(mv), "Fit") and mv._bar.find_child("RailSwitch", true, false) != null)

	# ---- 4. a phone, or a short window: the bar as before ----
	DmRail.set_mode("play")
	mv.phone = true
	mv._rebuild_bar()
	await _frames()
	ok("4. a phone: no rail; Turns back on the bar or in •••", _rail(mv) == null and (mv._bar.find_child("TurnsChip", true, false) != null or "Turns" in _more(mv)))
	mv.phone = false
	mv.size = Vector2(1100, 500)
	await _frames()
	ok("4. a window too short: no rail", _rail(mv) == null)
	mv.size = Vector2(1100, 760)
	await _frames()
	ok("4. tall again: the rail is back", _rail(mv) != null)

	net.peers = {}
	net.role = ""
	mv.free()
	net.free()
	print("dm_rail_check: %d failed" % failed)
	quit(1 if failed else 0)
