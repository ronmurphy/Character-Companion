# Renders the turn order with its condition chips and ‹ Back, and the DM's game clock (the user's
# picks A, 2026-12-16; built 2026-12-23): list (the DM's laptop, the column), bar (the DM's phone
# upright), wide (the phone on its side), clock and clockphone (the clock's window), player (a
# player's phone: the map with the clock). THEME=vellum… Needs a window (godot-offscreen.sh) and a
# HOME in /tmp, as tests/render_tracker_b.gd:
#   … godot --path . -s res://tests/render_turn_clock.gd -- OUTDIR [list|bar|wide|clock|clockphone …]
extends SceneTree

const K := preload("res://ui/kit.gd")
const DmHome := preload("res://ui/dm_home.gd")
const DmDock := preload("res://ui/dm_dock.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var what: String = args[1] if args.size() > 1 else "list"

	K.S = 2.0 if what == "wide" else 1.0  # upright, the window itself is scaled (the project's 412 × 915)
	var dir := out.path_join("data-" + what)
	DirAccess.make_dir_recursive_absolute(dir.path_join("mon"))
	DmDock.PREFS = dir.path_join("app.cfg")
	DmHome.PATH = dir.path_join("dm.json")
	load("res://core/monsters.gd").dir = dir.path_join("mon")
	seed(11)
	var img := Image.create(840, 560, false, Image.FORMAT_RGB8)
	img.fill(Color(0.36, 0.32, 0.27))
	for x in range(0, 840, 40):
		img.fill_rect(Rect2i(x, 0, 1, 560), Color(0.3, 0.27, 0.23))
	for y in range(0, 560, 40):
		img.fill_rect(Rect2i(0, y, 840, 1), Color(0.3, 0.27, 0.23))
	img.save_jpg(dir.path_join("m.jpg"))
	var toks := [{"name": "Goblin", "art": "goblin", "ed": "2014", "c": 6, "r": 5, "id": "g", "hp": 7, "hp_max": 7},
		{"name": "Bandit Captain", "art": "bandit-captain", "ed": "2014", "c": 9, "r": 7, "id": "b", "hp": 40, "hp_max": 65}]
	var names := ["Eri", "Mira", "Holt"]
	for k in names.size():
		toks.append({"name": names[k], "c": 7 + 2 * k, "r": 4 + k, "id": "p%d" % k, "owner": "dev-%d" % k, "color": ["#c86ed2", "#5aa3a4", "#5a96f0"][k]})
	var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"}, "display": {"theme": OS.get_environment("THEME") if OS.get_environment("THEME") != "" else "obsidian"},
		"maps": [{"map": dir.path_join("m.jpg"), "name": "Cellar", "at": "2026-12-19 10:00:00", "grid": {"x": 0, "y": 0, "w": 1.0 / 21, "h": 1.0 / 14, "across": 21, "down": 14}, "tokens": toks}]}))
	f.close()
	root.size = {"bar": Vector2i(824, 1830), "clockphone": Vector2i(824, 1830), "wide": Vector2i(1830, 824)}.get(what, Vector2i(1465, 915))
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.phone = what in ["bar", "wide", "clockphone"]
	home.size = Vector2(root.size)
	root.add_child(home)
	var tu: Control = load("res://ui/turn_ui.gd").new()
	root.add_child(tu)
	tu.set_character({}, OS.get_environment("THEME") if OS.get_environment("THEME") != "" else "obsidian")
	tu.active = true
	await _frames()
	var net = load("res://core/table_net.gd").get_net(self)
	home._host()
	await _frames()
	net.process_mode = Node.PROCESS_MODE_DISABLED
	for k in names.size():
		net.peers[90 + k] = {"tcp": null, "state": "in", "device": "dev-%d" % k, "name": names[k], "char": "", "out": []}
	var mv: Control = home.mv
	if not what.begins_with("clock"):
		mv._start_fight()
		await _frames()
		for x in [["p0", 18], ["g", 15], ["p1", 12], ["p2", 10], ["b", 7]]:
			net.fight_op({"op": "init", "id": x[0], "total": x[1]})
		for k in (3 if OS.get_environment("LATE") == "" else 5):
			net.fight_op({"op": "next"})
		for x in [["p0", "Prone", -1], ["p0", "Poisoned", 3], ["g", "Frightened", 2], ["g", "Restrained", -1], ["p1", "Charmed", 1], ["b", "Stunned", 1], ["b", "Prone", -1], ["b", "Grappled", -1], ["b", "Blinded", 12]]:
			net.fight_op({"op": "cond", "id": x[0], "n": x[1], "on": true, "left": x[2]})
		load("res://core/fight.gd").entry(net.fight, "p1")["conc"] = "Bless"
		load("res://core/fight.gd").entry(net.fight, "p2")["exh"] = 2
	if mv.has_method("open_clock") and OS.get_environment("CLOCK") != "":
		net.clock_op({"op": "add", "s": int(OS.get_environment("CLOCK"))})
	tu.mark_dirty()
	mv._show_token_bar()
	await _frames(14)
	if what.begins_with("clock"):
		mv.open_clock()
		await _frames(8)
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(what + ".png"))
	print("scale ", K.S, " root ", root.size, " factor ", root.content_scale_factor, " home ", home.size, " map ", mv.size)
	print("wrote ", out.path_join(what + ".png"))
	net.role = ""
	quit()
