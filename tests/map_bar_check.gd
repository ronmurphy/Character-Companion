# The map's top bar is drawn once (the user's screenshot, 2026-12-08: a second "Hosting · 1" behind
# Ask). The DM hosts from the DM screen; the map opens and shares itself, which says "the map changed"
# while the map is still being drawn; then Ask, History, a fight, arrows, a note and "Show to the
# table" each change the bar. After each, the map has exactly one bar and one token bar.
# Its own ports: CC_TABLE_PORTS=600 CC_AGENT_FILES=DIR/agent_files godot --headless --path app -s res://tests/map_bar_check.gd -- DIR
extends SceneTree

const DmHome := preload("res://ui/dm_home.gd")

var fails := 0

func ok(what: String, good: bool, got = "") -> void:
	print(("PASS " if good else "FAIL ") + what + ("" if good else "  got: " + str(got)))
	if not good:
		fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _frames(n := 3) -> void:
	for i in n:
		await process_frame

# The bars on the map now: its children (not on their way out) holding the table chip.
func _bars(mv: Control) -> int:
	var n := 0
	for c in mv.get_children():
		if c.is_queued_for_deletion() or not (c is MarginContainer):
			continue
		if c.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("Hosting") or l.text == "Play together"):
			n += 1
	return n

func _token_bars(mv: Control) -> int:
	return mv.get_children().filter(func(c): return not c.is_queued_for_deletion() and c.get_class() == "Control" and c != mv._canvas and c != mv._fx_layer and c.get_script() == null).size()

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

	# Host from the DM screen: the map opens and shares itself.
	home._home()
	await _frames()
	home._host()
	ok("hosting", net.role == "host", net.status)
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

	net.fight = {}
	net.stop()
	home.queue_free()
	await _frames()
	print("map bar: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)
