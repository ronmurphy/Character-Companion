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

	if what in ["player", "rest"]:
		await _player(out, what)
		return
	K.S = 2.0 if what in ["wide", "clockwide"] else 1.0  # upright, the window itself is scaled (the project's 412 × 915)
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
	root.size = {"bar": Vector2i(824, 1830), "clockphone": Vector2i(824, 1830), "phonemap": Vector2i(824, 1830), "clockwide": Vector2i(1830, 824), "wide": Vector2i(1830, 824)}.get(what, Vector2i(1465, 915))
	var home: Control = DmHome.new().setup(load("res://core/storage.gd").new(dir.path_join("chars")))
	home.phone = what in ["bar", "wide", "clockphone", "phonemap", "clockwide"]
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
		if OS.get_environment("SET") != "":
			root.get_node("ClockCard")._set_open()
		await _frames(8)
	await _frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(what + ".png"))
	print("scale ", K.S, " root ", root.size, " factor ", root.content_scale_factor, " home ", home.size, " map ", mv.size)
	print("wrote ", out.path_join(what + ".png"))
	net.role = ""
	quit()

# A player's phone: the clock's window with what's running and the message that something ended
# (player); the sheet's Rest, too soon by the clock (rest).
func _player(out: String, what: String) -> void:
	K.S = 1.0
	root.size = Vector2i(824, 1830)
	var th: String = OS.get_environment("THEME") if OS.get_environment("THEME") != "" else "obsidian"
	var t: Dictionary = load("res://ui/themes.gd").get_theme(th)
	var Play = load("res://core/play.gd")
	var ch := {"id": "c1", "rules": "2014", "identity": {"name": "Mira", "classes": [{"name": "Wizard", "level": 5}]}, "display": {"theme": th},
		"abilities": {"con": {"base": 12}, "int": {"base": 16}, "dex": {"base": 14}}, "hp": {"base": 27, "bonus": 0, "override": null},
		"spells": [{"name": "Fly", "level": 3, "duration": "Concentration, up to 10 minutes", "description": ""}, {"name": "Hold Person", "level": 2, "duration": "Concentration, up to 1 minute", "description": ""}], "state": {}}
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.save_cb = func(): pass
	var sheet: Control = load("res://ui/sheet.gd").new()
	sheet.ch = ch
	sheet.size = Vector2(412, 915)
	root.add_child(sheet)
	await _frames()
	net.ch = ch
	net.role = "guest"
	net._dm = "devD"
	net.clock = {"id": "t1", "e": 20 * 3600, "off": 8 * 3600, "on": true, "u": 0, "undo": 0, "at": 1}
	load("res://core/clock.gd").rested(ch, net.clock)
	load("res://core/item_play.gd").add_spell(ch, {"key": "sp:ma", "kind": "spell", "name": "Mage Armor", "year": "2014", "at": int(Time.get_unix_time_from_system()), "fight": "", "round": 0, "rounds": 0, "hours": 8.0})
	Play.set_inspired(ch, 8, "Eri", "2014")
	Play.concentrate(ch, "Hold Person")
	net._clock_tick()
	net._guest_message({"t": "clock", "c": net.clock.merged({"e": 20 * 3600 + 120}, true)})
	Play.concentrate(ch, "Fly")
	net._clock_tick()
	net._guest_message({"t": "clock", "c": net.clock.merged({"e": 20 * 3600 + 300}, true)})
	sheet.rebuild()
	var ban: Control = load("res://ui/table_banner.gd").new()
	root.add_child(ban)
	ban.apply_theme(th)
	if what == "player":
		load("res://ui/clock_card.gd").open(self, t, net)
	else:
		sheet._rest_menu()
	await _frames(14)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(what + ".png"))
	print("wrote ", out.path_join(what + ".png"))
	net.role = ""
	quit()
