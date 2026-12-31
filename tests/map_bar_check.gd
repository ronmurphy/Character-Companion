# The map's top bar is drawn once (the user's screenshot, 2026-12-08: a second "Hosting · 1" behind
# Ask). The DM hosts from the DM screen; the map opens and shares itself, which says "the map changed"
# while the map is still being drawn; then Ask, History, a fight, arrows, a note and "Show to the
# table" each change the bar. After each, the map has exactly one bar and one token bar.
# The ••• menu (the user's pick, 2026-12-08, option B): on the tablet the bar fits as it is; on a narrow
# phone on its side, or upright, buttons go into ••• (the DM's first) until the rest fits, the map's
# date without its year; a button in ••• still works; back on the tablet, ••• goes.
# Its own ports: CC_TABLE_PORTS=880 CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/map_bar_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")
const MapMenu := preload("res://ui/map_menu.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

# Waits until `cond` is true, or `most` seconds.
func _until(cond: Callable, most: float) -> void:
	var t0 := Time.get_ticks_msec()
	while not cond.call() and Time.get_ticks_msec() - t0 < most * 1000:
		await process_frame

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

# The bars on the map now: its children (not on their way out) holding the table chip.
func _bars(mv: Control) -> int:
	var n := 0
	for c in mv.get_children():
		if c.is_queued_for_deletion() or not (c is MarginContainer):
			continue
		if c.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("At the table · ") or l.text == "Play together"):
			n += 1
	return n

func _token_bars(mv: Control) -> int:
	return mv.get_children().filter(func(c): return not c.is_queued_for_deletion() and c.get_class() == "Control" and c != mv._canvas and c != mv._fx_layer and c.get_script() == null and not (str(c.name) in mv.DRAWERS)).size()

# The words on the bar's buttons now.
func _names(mv: Control) -> Array:
	return mv._bar.find_children("*", "Label", true, false).map(func(l): return l.text)

# The DM's rail (ui/dm_rail.gd): its buttons' words, [] without one.
func _rail_names(mv: Control) -> Array:
	return mv._rail.find_children("*", "Label", true, false).map(func(l): return l.text) if is_instance_valid(mv._rail) else []

func _chip_of(l: Control) -> Control:
	var c: Node = l
	while c != null and not (c is PanelContainer):
		c = c.get_parent()
	return c

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.global_position = c.global_position + Vector2(4, 4)
		c.gui_input.emit(ev)

# A tap as the window gives it: routed by the GUI to whatever is under the point.
func _press(at: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = at
	mm.global_position = at
	root.push_input(mm)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
		await process_frame

func _fits(mv: Control) -> bool:
	return mv._bar.get_child(0).get_combined_minimum_size().x <= mv.size.x - 20 * load("res://ui/kit.gd").S + 1

# The DM screen fills the window (K.full); here it's let go of the window's edges and sized by hand.
func _resize(home: Control, w: float, h: float) -> void:
	home.set_anchors_preset(Control.PRESET_TOP_LEFT)
	home.size = Vector2(w, h)
	await _frames(4)

func _check(mv: Control, step: String) -> void:
	await _frames()
	ok(step + ": one bar", _bars(mv) == 1, _bars(mv))

func _run() -> void:
	if OS.get_environment("CC_TABLE_PORTS") == "" or OS.get_environment("CC_AGENT_FILES") == "":
		print("FAIL set CC_TABLE_PORTS and CC_AGENT_FILES, so this check meets no real table and keeps out of the app's own chats")
		quit(1)
		return
	var dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "/tmp/cc-map-bar"
	DirAccess.make_dir_recursive_absolute(dir)
	DmHome.PATH = dir.path_join("dm.json")
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	MapMenu.hint_file = dir.path_join("menu.cfg")
	var img := Image.create(240, 160, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.35, 0.3))
	img.save_jpg(dir.path_join("m.jpg"))
	img.save_jpg(dir.path_join("m2.jpg"))
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
		"maps": [{"map": dir.path_join("m.jpg"), "at": "2026-12-11 20:00:00", "grid": {"across": 8, "down": 6}, "tokens": [{"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "g1", "hp": 7}]},
			{"map": dir.path_join("m2.jpg"), "at": "2026-12-10 20:00:00", "grid": {"across": 8, "down": 6}, "tokens": []}]}))
	f.close()
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.size = Vector2(1465, 915)
	root.size = Vector2i(1465, 915)
	root.add_child(home)
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)

	# Off a table: the DM's map.
	home._open_map()
	await _check(home.mv, "the DM's map, off a table")
	var hn: Node = home.mv.get_node_or_null("MapNote")
	ok("the map's menu: a hint until it's been opened", hn != null and hn.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("Hold a token")), hn)

	# Host from the DM screen: the map opens and shares itself.
	home._home()
	await _frames()
	home._host()
	ok("hosting", net.role == "host", net.status)
	if net.role != "host":
		# Its port taken (a browser's outgoing connection can sit on it for a while): stop now, not
		# after the 4 minutes of all.sh's timeout with the map never opened.
		quit(1)
		return
	var mv: Control = home.mv
	await _check(mv, "hosting: the map opened and shared")
	ok("hosting: one token bar", _token_bars(mv) == 1, _token_bars(mv))
	var da: Control = home.get_node("DmAsk")
	da.toggle_on()
	await _check(mv, "Ask on")
	da.toggle_on()
	await _check(mv, "Ask off")
	load("res://ui/combat_log.gd").toggle(mv)
	mv._rebuild_bar()
	await _check(mv, "History open")
	mv._start_fight()
	await _check(mv, "a fight")
	net.show_aims("all")
	await _check(mv, "All targets")
	mv._layer_note("Hidden from players")
	await _check(mv, "a note in the bar")
	net.changed.emit()
	await _check(mv, "the table changed")
	# Another map, then "Show to the table": shared again, while the map is drawn.
	mv._which = load("res://core/map_photo.gd").map_file(mv.maps()[1])
	mv._peek = true
	mv.refresh()
	await _check(mv, "looking at another map")
	mv._peek = false
	mv.refresh()
	await _check(mv, "Show to the table")
	ok("the other map is at the table", net.shared_file == load("res://core/map_photo.gd").map_file(mv.maps()[1]), net.shared_file)
	ok("still one token bar", _token_bars(mv) == 1, _token_bars(mv))

	# ---- ••• ---- (on the table's map: the DM's buttons are there)
	var names := _names(mv)
	# The tablet: the DM's rail (the user's pick C, 2026-12-14) has the fight's buttons; the bar keeps
	# the way back, the map, Freeze and the table (no DM chip: the table's button opens its menu).
	var rl := _rail_names(mv)
	ok("the tablet: All targets, + Token, History and Ask on the DM's rail; the bar fits, no DM chip (the Ruler is in the map's menu now)",
		["All targets", "+ Token", "History", "Ask"].all(func(n): return n in rl) and not ("DM" in names) and "In a fight" in names and not names.any(func(n): return n.begins_with("Ruler")) and _fits(mv), [names, rl])
	ok("the tablet: the date with its year", names.any(func(n): return n.begins_with("2026-")), names)
	await _resize(home, 700, 412)
	names = _names(mv)
	ok("a narrow phone on its side: •••, and the bar fits", "•••" in names and _fits(mv), [names, mv._bar.get_child(0).get_combined_minimum_size().x, mv.size.x])
	ok("narrow: the date without its year", names.any(func(n): return n.begins_with("12-10 ")), names)
	ok("narrow: the back button, the map and the table stay", "‹" in names and names.any(func(n): return n.begins_with("At the table · ")), names)
	ok("narrow: the DM's buttons go first", not ("All targets" in names) and not ("Fit" in names) and mv.find_child("ZoomFit", true, false) != null, names)
	ok("still one bar", _bars(mv) == 1, _bars(mv))
	var dots: Control = _chip_of(mv._bar.find_children("*", "Label", true, false).filter(func(l): return l.text == "•••")[0])
	_tap(dots)
	await _frames()
	var pop: Control = mv._pop_node
	var rows: Array = pop.find_children("*", "Label", true, false).map(func(l): return l.text) if is_instance_valid(pop) else []
	var order: Array = rows.filter(func(x): return x in mv.LEAVE)
	# Call a save and Hurt / heal first (the UI audit #6, 2026-12-20: on a phone they're in •••, the table
	# menu has them no more).
	ok("••• lists what left, in the order they leave, each with its line", rows.size() >= 10 and rows[0] == "Call a save" and rows[1] == "a trap, a fall, a spell" and rows[2] == "Hurt / heal" and rows[3] == "damage or heal players"
		and rows[4] == "Loot" and rows[5] == "this map's loot tables" and rows[6] == "NPCs" and rows[7] == "the people on this map" and rows[8] == "All targets" and order == mv.LEAVE.filter(func(x): return x in order), rows)
	net.show_aims("")
	_tap(_chip_of(pop.find_children("*", "Label", true, false).filter(func(l): return l.text == "All targets")[0]))
	await _frames()
	ok("a button in ••• works: All targets on, the menu shut", net.aims_now() == "all" and not is_instance_valid(mv._pop_node), net.aims_now())
	net.show_aims("")
	await _resize(home, 412, 915)
	names = _names(mv)
	ok("a phone upright: ••• and the bar fits", "•••" in names and _fits(mv), [names, mv._bar.get_child(0).get_combined_minimum_size().x, mv.size.x])
	# The game clock stays on an upright phone's bar at its widest ("12:00 pm" went into •••, 2026-12-23):
	# its picture goes first, then a long map name is cut short.
	var was_fight: Dictionary = net.fight
	var was_clock: Dictionary = net.the_clock().duplicate()
	var rec: Dictionary = mv.current()
	var was_name = rec.get("name")
	net.fight = {}
	net.clock.off = 12 * 3600 - int(net.clock.e)
	for nm in ["Cellar", "The Goblin Hideout of Doom"]:
		rec["name"] = nm
		mv._rebuild_bar()
		await _frames()
		names = _names(mv)
		ok("a phone upright, noon, \"%s\": the clock is on the bar, the table's button too, and it fits" % nm, "12:00 pm" in names and names.any(func(n): return n.begins_with("At the table · ")) and names.any(func(n): return n.begins_with(nm.left(4))) and _fits(mv), [names, mv._bar.get_child(0).get_combined_minimum_size().x, mv.size.x])
	if was_name == null:
		rec.erase("name")
	else:
		rec["name"] = was_name
	net.clock = was_clock
	# A note is up when the fight's turn bar comes: just words, it goes; with Undo, it moves below (2026-12-23).
	mv.phone = true
	var tu: Control = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, "obsidian")
	tu.active = true
	for with_undo in [false, true]:
		net.fight = {}
		net.fight_changed.emit()
		tu.mark_dirty()
		await _frames(8)
		mv.map_note("Hold a token or a square for more: copy, measure, point", (func(): pass) if with_undo else Callable(), 30.0)
		await _frames()
		var note: Control = mv._note_node
		var note_y: float = note.global_position.y
		net.fight = was_fight
		net.fight_changed.emit()
		tu.mark_dirty()
		var low := func() -> float: return load("res://ui/turn_ui.gd").top_clear(self, Rect2(0, 0, 412, 200))
		await _until(func(): return not is_instance_valid(note) or (low.call() > note_y and note.global_position.y >= low.call()), 6.0)  # (long: eight checks at once)
		var bar_low: float = low.call()
		if with_undo:
			ok("a note with Undo moves below the turn bar that comes over it", is_instance_valid(note) and bar_low > note_y and note.global_position.y >= bar_low, [note_y, bar_low, note.global_position.y if is_instance_valid(note) else -1.0])
			note.queue_free()
		else:
			ok("a note of just words goes when the turn bar comes over it", not is_instance_valid(note) and bar_low > note_y, [note_y, bar_low, is_instance_valid(note)])
	mv.phone = false
	tu.queue_free()
	await _frames()
	await _resize(home, 1465, 915)
	names = _names(mv)
	rl = _rail_names(mv)
	ok("back on the tablet: the rail back, All targets and Ask on it", "All targets" in rl and "Ask" in rl and not ("All targets" in names) and _fits(mv), [names, rl])
	ok("one bar after all that", _bars(mv) == 1, _bars(mv))

	# + Token: a tap on a monster's picture adds it, as a tap on its name does (2026-12-09: the
	# picture's holder stopped the tap, so only the name worked).
	await mv._open_picker()
	await _frames()
	var cells: Array = mv._picker.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("group") and c.is_visible_in_tree())
	var before: int = mv._tokens().size()
	if cells.size():
		await _press(cells[0].get_child(0).get_global_rect().get_center())
		await _frames()
	ok("+ Token: a tap on a monster's picture adds it", cells.size() > 0 and mv._tokens().size() == before + 1, [cells.size(), before, mv._tokens().size()])

	await _tour_checks(home, mv)
	await _menu_checks(mv, net)

	net.fight = {}
	net.stop()
	home.queue_free()
	await _frames()
	print("map bar: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)

# The map's menu (ui/map_menu.gd; the user's pick A, 2026-12-09): right-click or hold a token or a square.
func _click(mv: Control, at: Vector2, button := MOUSE_BUTTON_RIGHT, down := true) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = at
	ev.global_position = mv.global_position + at
	mv._on_input(ev)
	await _frames()

func _menu_rows(mv: Control) -> Array:
	var pop: Control = mv._pop_node if is_instance_valid(mv._pop_node) else null
	return [] if pop == null else pop.find_children("Menu_*", "", true, false).map(func(c): return str(c.name))

func _menu_tap(mv: Control, nm: String) -> void:
	var pop: Control = mv._pop_node
	var c: Array = pop.find_children(nm, "", true, false) if is_instance_valid(pop) else []
	if c.size():
		_tap(c[0])
	await _frames()

# The intro tour (ui/tour.gd, the user's pick 2026-12-12: A, started by D's question). The DM's map
# part lights its bar's chips one at a time, each found on screen; Done leaves nothing waiting. The
# question's "I'm the DM": the list's part (its card alone here, no list), then the DM's home waits.
func _tour_checks(home: Control, mv: Control) -> void:
	var Tour = load("res://ui/tour.gd")
	var DmDock = load("res://ui/dm_dock.gd")
	var DmStrip = load("res://ui/dm_strip.gd")
	mv._close_pop()
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	await create_timer(0.5).timeout
	await _frames()
	var tu = Tour.running(self)
	var marks: Array = tu.steps.map(func(s): return str(s[0])) if tu != null else []
	# Fight! is off the bar while a fight is on (one is, here).
	# Loot is in ••• in a fight (lit there), Ask on the fight's rail; no Prep | Play while it's on.
	ok("tour: the DM's map part: the map chip, + Token, Tools, Loot, NPCs, Ask, View, Play together, Moves (no Fight! nor Prep | Play in a fight)", marks == ["maps", "token", "tools", "loot", "npcs", "dm_ask", "view", "together", "moves"], marks)
	if tu == null:
		return
	var lit := []
	var lit_now := func(): return tu._hole.has_area() and tu._card.get_global_rect().has_area() and not tu._card.get_global_rect().intersects(tu._hole)
	lit.append(lit_now.call())
	# A tap on the lit map chip: stopped (its list would open under the dim), and Next flashes.
	await _press(tu._hole.get_center())
	await _frames()
	ok("tour: a tap on the lit map chip is stopped: no list, Next flashes", tu.at == 0 and tu.nudged == 1 and not is_instance_valid(mv._pop_node), [tu.at, tu.nudged, mv._pop_node])
	_tap(tu.find_child("TourNext", true, false))
	await _frames()
	lit.append(lit_now.call())
	_tap(tu.find_child("TourNext", true, false))
	await _frames()
	lit.append(lit_now.call())
	# Tools: a tap does it (the strip comes out), the tour steps aside, then the next step.
	var strip0: bool = mv.get_node_or_null("DmStrip") != null
	await _press(tu._hole.get_center())
	await _frames()
	var strip1: bool = mv.get_node_or_null("DmStrip") != null
	ok("tour: a tap on the lit Tools does it, and the tour steps aside", strip1 != strip0 and tu._paused and not tu.visible, [strip0, strip1, tu._paused])
	await _until(func(): return not is_instance_valid(tu) or not tu._paused, 4.0)  # 1.5 s, more when the laptop's busy
	await _frames()
	ok("tour: then back, on the next step (Loot)", is_instance_valid(tu) and not tu._paused and tu.visible and tu.at == 3, tu.at)
	if strip1 != strip0:
		DmStrip.toggle(mv)
		mv._rebuild_bar()
	await _frames()
	lit.append(lit_now.call())
	for i in 8:
		if not is_instance_valid(tu) or tu.is_queued_for_deletion():
			break
		_tap(tu.find_child("TourNext", true, false))
		await _frames(4)
		if is_instance_valid(tu) and not tu.is_queued_for_deletion():
			lit.append(lit_now.call())
	ok("tour: each step lit its chip, its card beside it; Done: gone, nothing waiting", lit.size() == marks.size() and lit.all(func(x): return x) and Tour.running(self) == null and DmDock.pref(Tour.PENDING, "x") == "", lit)

	# Run the game at a hosted table goes straight to the map (the gauntlet, 2026-12-15): the DM page's
	# part, with its Maps row nowhere, gives way to the map's.
	DmDock.set_pref(Tour.PENDING, "dm_home")
	Tour.opened(self, "dm_home", mv.t)
	await create_timer(1.0).timeout
	await _frames()
	tu = Tour.running(self)
	ok("tour: the DM page's part on the map gives way to the map's", tu != null and tu.part == "dm_map" and tu.steps.size() == marks.size() and not tu.steps.any(func(s): return str(s[0]) == "dm_maps"),
		[tu.part if tu != null else "none", tu.steps.size() if tu != null else -1])
	if tu != null:
		tu.skip()
	await _frames()

	# A phone upright: the buttons that went into ••• are lit there, "In •••, …", and not tapped through.
	await _resize(home, 412, 915)
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	await create_timer(0.5).timeout
	await _frames()
	tu = Tour.running(self)
	var in_more := []
	if tu != null:
		for s in tu.steps:
			var c = tu._find(str(s[0]))
			if c != null and c.has_meta("tour_in"):
				in_more.append(str(s[0]))
		while is_instance_valid(tu) and not tu.is_queued_for_deletion() and not (str(tu.steps[tu.at][0]) in in_more):
			tu.next()
	await _frames()
	var line: String = tu.find_child("TourLine", true, false).text if tu != null and is_instance_valid(tu) and not tu.is_queued_for_deletion() else ""
	ok("tour on a phone: every button still a step; those in ••• light it and say so", tu != null and tu.steps.size() == marks.size() and in_more.size() > 0 and line.begins_with("In •••, ") and tu._tap_mode() == "", [in_more, line])
	if tu != null and is_instance_valid(tu):
		tu.skip()
	await _resize(home, 1465, 915)

	# A pop-up open as the part starts ("No picture for your token" on a new sheet): the tour waits for it.
	var pop := Control.new()
	pop.add_to_group("cc_popup")
	root.add_child(pop)
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	await create_timer(0.8).timeout
	tu = Tour.running(self)
	var waited: bool = tu != null and tu._paused and not tu.visible
	pop.queue_free()
	await _until(func(): return tu == null or not is_instance_valid(tu) or not tu._paused, 4.0)
	await _frames()
	ok("tour: waits while a pop-up is open, then starts", waited and tu != null and not tu._paused and tu.visible and tu.at == 0 and tu.steps.size() == marks.size(), [waited, tu.at if tu != null else -1, tu.steps.size() if tu != null else -1])
	if tu != null:
		tu.skip()
	await _frames()

	# No map yet: Map from a photo, lit; its tap makes one, and the map's part waits for it.
	var made := []
	var empty_mv = load("res://ui/map_view.gd").new().setup({"id": "dm0", "kind": "dm", "identity": {"name": "Dungeon Master"}, "maps": []}, mv.t)
	empty_mv.on_new = func(): made.append(1)
	empty_mv.set_anchors_preset(Control.PRESET_TOP_LEFT)
	empty_mv.size = Vector2(1465, 915)
	root.add_child(empty_mv)
	await _frames()
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	await create_timer(0.5).timeout
	await _frames()
	tu = Tour.running(self)
	var nm: Array = tu.steps.map(func(s): return str(s[0])) if tu != null else []
	if tu != null:
		await _press(tu._hole.get_center())
		await _frames()
	ok("tour, no map yet: Map from a photo alone; its tap opens it, and the map's part waits", nm == ["new_map"] and made.size() == 1 and Tour.running(self) == null and DmDock.pref(Tour.PENDING, "") == "dm_map", [nm, made, DmDock.pref(Tour.PENDING, "")])
	# The DM's empty card says the DM tools come with a map (no rail without one); a player's doesn't.
	var said := []
	var stack: Array = [empty_mv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			said.append(n.text)
		stack.append_array(n.get_children())
	var pl_mv = load("res://ui/map_view.gd").new().setup({"id": "p0", "identity": {"name": "Eri"}, "maps": []}, mv.t)
	pl_mv.size = Vector2(1465, 915)
	root.add_child(pl_mv)
	await _frames()
	var pl_said := []
	stack = [pl_mv]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			pl_said.append(n.text)
		stack.append_array(n.get_children())
	pl_mv.queue_free()
	ok("no map yet: the DM's card says the DM tools open beside a map; a player's says photograph it", said.any(func(s): return "DM tools" in s) and not pl_said.any(func(s): return "DM tools" in s) and pl_said.any(func(s): return "Photograph the table's map" in s), [said, pl_said])
	DmDock.set_pref(Tour.PENDING, "")
	empty_mv.queue_free()
	await _frames()

	# The list: a tap on the lit Add opens it and ends the part; its gear comes when the list's back.
	var ros = load("res://ui/roster.gd").new().setup(load("res://core/storage.gd").new(OS.get_user_data_dir().path_join("tour-chars")))
	load("res://ui/kit.gd").full(ros)
	root.add_child(ros)
	await _frames()
	Tour.welcome(self, mv.t)
	await _frames()
	Tour.running(self)._part("player_list")
	await create_timer(0.5).timeout
	await _frames()
	tu = Tour.running(self)
	var lm: Array = tu.steps.map(func(s): return str(s[0])) if tu != null else []
	if tu != null:
		await _press(tu._hole.get_center())
		await _frames()
	ok("tour, the list: a tap on Add goes on; the sheet's part and the gear wait", lm == ["add", "gear"] and Tour.running(self) == null and DmDock.pref(Tour.PENDING, "") == "player_sheet" and DmDock.pref(Tour.GEAR_LATER, "") == "player", [lm, DmDock.pref(Tour.PENDING, ""), DmDock.pref(Tour.GEAR_LATER, "")])
	DmDock.set_pref(Tour.PENDING, "")  # the sheet's part done
	ros.rebuild()
	await _frames()
	Tour.gear_later(self, mv.t)
	await create_timer(0.5).timeout
	await _frames()
	tu = Tour.running(self)
	var gm: Array = tu.steps.map(func(s): return str(s[0])) if tu != null else []
	ok("tour: back on the list, the gear, once", gm == ["gear"] and tu._hole.has_area() and DmDock.pref(Tour.GEAR_LATER, "x") == "", [gm, DmDock.pref(Tour.GEAR_LATER, "x")])
	if tu != null:
		tu.skip()
	ros.queue_free()
	await _frames()
	ok("tour, the list: Back is the app's again", quit_on_go_back == true, quit_on_go_back)
	# A part ending as the next starts, in one frame (a tap on a character opens the sheet): Back is
	# the next one's while it's up, and the app's after.
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	var ta = Tour.running(self)
	ta._end("dm_map")
	Tour.opened(self, "dm_map", mv.t)
	var tb = Tour.running(self)
	await _frames()
	var mid: bool = quit_on_go_back
	var two: bool = tb != null and tb != ta
	if tb != null:
		tb.skip()
	await _frames()
	ok("tour: one part ends as the next starts: Back skips the tour, then it's the app's again", two and mid == false and quit_on_go_back == true, [two, mid, quit_on_go_back])
	# The phone's Back with the tour up: the engine quits after the notification if quit_on_go_back is
	# on by then, so it must still be off; the tour goes just after, and Back is the app's again.
	DmDock.set_pref(Tour.PENDING, "dm_map")
	Tour.opened(self, "dm_map", mv.t)
	await _frames()
	root.propagate_notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	var quit_now: bool = quit_on_go_back
	await _frames()
	ok("tour: Back skips the tour without closing the app, then Back is the app's", quit_now == false and Tour.running(self) == null and quit_on_go_back == true, [quit_now, Tour.running(self), quit_on_go_back])

	Tour.welcome(self, mv.t)
	await _frames()
	tu = Tour.running(self)
	ok("tour: the question: I'm a player, I'm the DM, Not now", tu != null and ["PlayerTour", "DmTour", "NotNow"].all(func(n): return tu.find_child(n, true, false) != null))
	if tu != null:
		_tap(tu.find_child("DmTour", true, false))
	await create_timer(0.5).timeout
	await _frames()
	var one: Array = tu.steps.map(func(s): return str(s[0])) if tu != null and is_instance_valid(tu) else []
	if tu != null and is_instance_valid(tu):
		_tap(tu.find_child("TourNext", true, false))
	await _frames(4)
	ok("tour: I'm the DM: Run the game (its card alone here), then the DM's home waits", one == ["dm"] and Tour.running(self) == null and DmDock.pref(Tour.PENDING, "") == "dm_home", [one, DmDock.pref(Tour.PENDING, "")])
	DmDock.set_pref(Tour.PENDING, "")

func _menu_checks(mv: Control, net) -> void:
	mv._close_pop()
	var toks: Array = mv._tokens()
	toks.append({"name": "Goblin", "art": "goblin", "c": 3, "r": 2, "id": "gm", "hp": 3})
	mv._changed()
	net.fight = load("res://core/fight.gd").start([], net.device_id())
	net._fight_follow()
	await _frames()
	var gi: int = toks.size() - 1
	var at: Vector2 = mv._token_pos(gi, toks[gi], {})
	await _click(mv, at)
	var rows := _menu_rows(mv)
	# No "Open its card" (the UI audit #4, 2026-12-20: a tap on it, or its row in the turn order, opens it).
	ok("menu: right-click a monster: Copy, Measure, Raise/Lower, Remove (no Open its card)", ["Menu_Measurefromhere", "Menu_Raise", "Menu_Lower", "Menu_Remove"].all(func(n): return n in rows) and not ("Menu_Openitscard" in rows) and mv._pop_node.find_children("Copy_3", "", true, false).size() == 1, rows)
	# The UI audit #7 (the user's pick B, 2026-12-20): the row says "Over / under", not "Move it".
	var rows_l: Array = mv._pop_node.find_children("*", "Label", true, false).map(func(l): return str(l.text)) if is_instance_valid(mv._pop_node) else []
	ok("UI audit #7: the hold menu's row is Over / under: Raise | Lower", rows_l.has("Over / under") and not rows_l.has("Move it"), rows_l)
	ok("menu: opened once, the hint is done", MapMenu.seen())
	var n0: int = toks.size()
	await _menu_tap(mv, "Copy_3")
	var made: Array = toks.slice(n0)
	ok("menu: Copy ×3 makes three, numbered, at full HP, beside it", made.size() == 3 and made.all(func(x): return not x.has("hp") and x.join_as == "gm" and x.art == "goblin") and made.all(func(x): return load("res://core/fight.gd").squares_between(Vector2i(x.c, x.r), Vector2i(3, 2)) == 1), made)
	net._fight_follow()
	var ids: Array = net.fight.get("list", []).map(func(e): return str(e.id))
	var gpos: int = ids.find("gm")
	ok("menu: in a fight, the copies act right after it, on its initiative", gpos >= 0 and ids.slice(gpos + 1, gpos + 4) == made.map(func(x): return str(x.id)) and load("res://core/fight.gd").entry(net.fight, str(made[2].id)).init == load("res://core/fight.gd").entry(net.fight, "gm").init, ids)
	var note: Node = mv.get_node_or_null("MapNote")
	ok("menu: a note says who came, with Undo", note != null and note.find_children("NoteUndo", "", true, false).size() == 1 and note.find_children("*", "Label", true, false).any(func(l): return l.text.contains("at full HP (7 each)")), note)
	if note != null and note.find_children("NoteUndo", "", true, false).size():
		_tap(note.find_children("NoteUndo", "", true, false)[0])
	await _frames()
	ok("menu: Undo takes the copies back", toks.size() == n0 and not toks.any(func(x): return str(x.get("join_as", "")) == "gm"), toks.size())
	# Hold an empty square: its own menu; lifting the finger after does nothing else. (A card open
	# in a fight sits beside the turn order: the map glides aside first, 2026-12-19.)
	await create_timer(0.6).timeout
	await _frames()
	var sq := Vector2i(0, 5)
	var sp: Vector2 = mv._square_center(sq)
	ok("menu: that square is empty", mv._token_at(sp) < 0)
	await _click(mv, sp, MOUSE_BUTTON_LEFT, true)
	await create_timer(0.7).timeout
	await _frames()
	rows = _menu_rows(mv)
	# No "Name the monsters" (the UI audit #16, the user's pick B, 2026-12-20): an old map's monsters
	# get names once, as it loads (ui/map_view.gd _name_old_map).
	ok("menu: holding an empty square: Add a token here, Measure, Point here", rows == ["Menu_Addatokenhere", "Menu_Measurefromhere", "Menu_Pointhere"], rows)
	await _click(mv, sp, MOUSE_BUTTON_LEFT, false)
	ok("menu: lifting after the hold selects nothing", mv._sel == -1 and is_instance_valid(mv._pop_node))
	await _menu_tap(mv, "Menu_Pointhere")
	ok("menu: Point here rings the square", mv._points.size() == 1 and mv._points[0].sq == sq, mv._points)
	# A player's Point here reaches the host's map, with their name; a guest's map shows the host's.
	net.peers[99] = {"state": "in", "device": "devX", "name": "X"}
	net._host_message(99, {"t": "point", "file": net.shared_file, "c": 2, "r": 1, "who": "Eri"})
	net.peers.erase(99)
	ok("menu: a player's Point here shows on the DM's map, with their name", mv._points.size() == 2 and mv._points[1].sq == Vector2i(2, 1) and mv._points[1].who == "Eri", mv._points)
	net._guest_message({"t": "point", "file": "another.jpg", "c": 1, "r": 1, "who": "Eri"})
	ok("menu: …but not from another map", mv._points.size() == 2, mv._points.size())
	await create_timer(3.8).timeout
	await _frames()
	ok("menu: the rings go after a few seconds", mv._points.is_empty(), mv._points.size())
	await _click(mv, sp)
	await _menu_tap(mv, "Menu_Measurefromhere")
	ok("menu: Measure from here: the ruler on, from that square, Ruler × on the bar", mv._ruler_on and mv._ruler_fixed and mv._ruler[0] == sq and _names(mv).has("Ruler  ×"), [mv._ruler, _names(mv)])
	var far: Vector2 = mv._square_center(Vector2i(5, 5))
	await _click(mv, far, MOUSE_BUTTON_LEFT, true)
	await _click(mv, far, MOUSE_BUTTON_LEFT, false)
	ok("menu: a tap moves the end, the start stays", mv._ruler == [sq, Vector2i(5, 5)], mv._ruler)
	var stop: Array = mv._bar.find_children("RulerStop", "", true, false)
	if stop.size():
		_tap(stop[0])
	await _frames()
	ok("menu: Ruler × stops it, and it leaves the bar", not mv._ruler_on and not _names(mv).has("Ruler  ×"), _names(mv))
	# A right-click while measuring puts it away, no menu (the user, 2026-12-11); the next one opens the menu.
	await _click(mv, sp)
	await _menu_tap(mv, "Menu_Measurefromhere")
	await _click(mv, far)
	ok("menu: measuring, a right-click stops it and opens no menu", not mv._ruler_on and _menu_rows(mv).is_empty() and not _names(mv).has("Ruler  ×"), [mv._ruler_on, _menu_rows(mv)])
	await _click(mv, sp)
	ok("menu: …and the next right-click opens the menu", _menu_rows(mv).has("Menu_Measurefromhere"), _menu_rows(mv))
	await _menu_tap(mv, "Menu_Measurefromhere")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames()
	ok("menu: Esc stops it too", not mv._ruler_on, mv._ruler_on)
	# A double-click (a double-tap on a phone) while measuring puts it away too (the user, 2026-12-11).
	await _click(mv, sp)
	await _menu_tap(mv, "Menu_Measurefromhere")
	await _click(mv, far, MOUSE_BUTTON_LEFT, true)
	await _click(mv, far, MOUSE_BUTTON_LEFT, false)
	ok("menu: one click still measures", mv._ruler_on and mv._ruler == [sq, Vector2i(5, 5)], mv._ruler)
	var dbl := InputEventMouseButton.new()
	dbl.button_index = MOUSE_BUTTON_LEFT
	dbl.pressed = true
	dbl.double_click = true
	dbl.position = far
	dbl.global_position = mv.global_position + far
	mv._on_input(dbl)
	await _frames()
	await _click(mv, far, MOUSE_BUTTON_LEFT, false)
	ok("menu: a double-click stops it; letting go does nothing else", not mv._ruler_on and not mv._held and mv._sel == -1 and _menu_rows(mv).is_empty() and not _names(mv).has("Ruler  ×"),
		[mv._ruler_on, mv._held, mv._sel, _menu_rows(mv)])
	await _click(mv, sp)
	await _menu_tap(mv, "Menu_Measurefromhere")
	for down in [true, false]:
		var tch := InputEventScreenTouch.new()
		tch.index = 0
		tch.pressed = down
		tch.double_tap = down
		tch.position = far
		mv._on_input(tch)
		await _frames()
	ok("menu: a double-tap on a phone too", not mv._ruler_on and mv._touch.is_empty() and not mv._held, [mv._ruler_on, mv._touch, mv._held])
	await create_timer(0.6).timeout  # a card's column came or went in the fight: the map glided
	var gk: int = mv._token_index("gm")
	at = mv._token_pos(gk, toks[gk], {})
	await _click(mv, at)
	await _menu_tap(mv, "Menu_Measurefromhere")
	ok("menu: measuring from a token counts from it", mv._ruler_tok == "gm" and mv._ruler[0] == Vector2i(3, 2), [mv._ruler_tok, mv._ruler])
	mv.stop_ruler()
	# Add a token here: the + Token list, then the token on that square.
	await _click(mv, sp)
	await _menu_tap(mv, "Menu_Addatokenhere")
	await _frames()
	var cells: Array = mv._picker.find_children("*", "VBoxContainer", true, false).filter(func(c): return c.has_meta("group") and c.is_visible_in_tree()) if is_instance_valid(mv._picker) else []
	var before: int = toks.size()
	if cells.size():
		await _press(cells[0].get_child(0).get_global_rect().get_center())
		await _frames()
	ok("menu: Add a token here puts it on the square held", toks.size() == before + 1 and Vector2i(toks[-1].c, toks[-1].r) == sq, [toks.size(), toks[-1] if toks.size() else {}])
	# A slow drag: held still long enough for the menu, then moved on: the menu shuts, the token moves.
	await create_timer(0.6).timeout  # the map glided (a card's column)
	gk = mv._token_index("gm")
	at = mv._token_pos(gk, toks[gk], {})
	await _click(mv, at, MOUSE_BUTTON_LEFT, true)
	await create_timer(0.7).timeout
	await _frames()
	var had_menu: bool = _menu_rows(mv).size() > 0
	var to: Vector2 = mv._square_center(Vector2i(3, 4))
	for k in 4:
		var mm := InputEventMouseMotion.new()
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		mm.position = at.lerp(to, (k + 1) / 4.0)
		mm.relative = (to - at) / 4.0
		mv._on_input(mm)
	await _click(mv, to, MOUSE_BUTTON_LEFT, false)
	var gt: Dictionary = toks.filter(func(x): return str(x.get("id", "")) == "gm")[0]
	ok("menu: held, then moved on: the menu shuts and the token moves", had_menu and _menu_rows(mv).is_empty() and Vector2i(gt.c, gt.r) == Vector2i(3, 4), [had_menu, _menu_rows(mv), gt.c, gt.r])
	at = mv._token_pos(toks.find(gt), gt, {})
	await _click(mv, at)
	await _menu_tap(mv, "Menu_Remove")
	ok("menu: Remove takes the token off", not toks.any(func(x): return str(x.get("id", "")) == "gm"))
