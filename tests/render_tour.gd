# Renders the intro tour (ui/tour.gd) on a phone, at 2x: the question, the list's Add a character,
# then a character's sheet (a number to roll, HP, Join, the turn's card alone) and the DM's home.
# godot-offscreen.sh 2000x2000 --path app -s res://tests/render_tour.gd -- <character file> <out dir> [map picture] [window WxH] [units WxH]
# A phone: 824x1830; on its side: 1830x824 915x412 (as main.gd turns it); the tablet: 1920x1200. With a map, the DM's map part too.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const Tour := preload("res://ui/tour.gd")
const DmDock := preload("res://ui/dm_dock.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 1.0  # the window scales (the project's stretch), as on a phone
	_run.call_deferred()

var _want := Vector2i.ZERO  # the window's size, put back if the window manager changed it

func _shot(out: String, name: String) -> void:
	for i in 6:
		if _want != Vector2i.ZERO and DisplayServer.window_get_size() != _want:
			DisplayServer.window_set_size(_want)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("tour-%s.png" % name))
	print("saved ", name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
	# A window size in pixels, then the screen's units (main.gd: a phone on its side is 915 × 412).
	if args.size() > 3:
		var px := args[3].split("x")
		_want = Vector2i(int(px[0]), int(px[1]))
		DisplayServer.window_set_size(_want)
	if args.size() > 4:
		var u := args[4].split("x")
		root.content_scale_size = Vector2i(int(u[0]), int(u[1]))
	for i in 4:
		await process_frame
	var tmp := out.path_join("chars")
	DmDock.PREFS = out.path_join("app.cfg")
	var t: Dictionary = load("res://ui/themes.gd").get_theme("obsidian")
	var st = load("res://core/storage.gd").new(tmp)
	var r = Roster.new()
	r.setup(st)
	K.full(r)
	root.add_child(r)
	await process_frame
	Tour.welcome(self, t)
	await _shot(out, "ask")
	Tour.running(self)._part("player_list")
	await create_timer(0.6).timeout
	await _shot(out, "add")
	Tour.running(self).skip()
	r.queue_free()
	var ch: Dictionary = Roster.read_character_file(args[0]).character
	st.save(ch)
	# As main.gd does: a wide screen (a phone on its side, the tablet) has the table view, sheet and map.
	var wide: bool = root.get_visible_rect().size.x >= load("res://main.gd").TABLE_MIN_W
	var sh = (load("res://ui/table.gd") if wide else load("res://ui/sheet.gd")).new().setup(ch, st)
	if wide:
		sh.phone = root.get_visible_rect().size.y < 500
	K.full(sh)
	root.add_child(sh)
	await create_timer(0.5).timeout
	DmDock.set_pref(Tour.PENDING, "player_sheet")
	Tour.opened(self, "player_sheet", t)
	await create_timer(0.6).timeout
	var tu = Tour.running(self)
	for i in tu.steps.size():
		await _shot(out, "sheet-%d-%s" % [i + 1, str(tu.steps[i][0]) if str(tu.steps[i][0]) != "" else "alone"])
		tu.next()
	sh.queue_free()
	var d = load("res://ui/dm_home.gd").new().setup(st)
	K.full(d)
	root.add_child(d)
	await create_timer(0.5).timeout
	DmDock.set_pref(Tour.PENDING, "dm_home")
	Tour.opened(self, "dm_home", t)
	await create_timer(0.6).timeout
	await _shot(out, "dm-home")
	if Tour.running(self) != null:
		Tour.running(self).skip()
	# The DM's map, when a map picture is given (args[2]): each step of its part.
	if args.size() > 2:
		var DmHome = load("res://ui/dm_home.gd")
		DmHome.PATH = out.path_join("dm.json")
		var f := FileAccess.open(DmHome.PATH, FileAccess.WRITE)
		f.store_string(JSON.stringify({"id": "dm", "kind": "dm", "identity": {"name": "Dungeon Master"},
			"maps": [{"map": args[2], "at": "2026-12-11 20:00:00", "grid": {"across": 24, "down": 16}, "tokens": []}]}))
		f.close()
		d.queue_free()
		var h = DmHome.new().setup(st)
		K.full(h)
		root.add_child(h)
		await create_timer(0.3).timeout
		DmDock.set_pref(Tour.PENDING, "dm_map")
		h._open_map()
		await create_timer(0.9).timeout
		var tm = Tour.running(self)
		if tm != null:
			for i in tm.steps.size():
				await _shot(out, "map-%d-%s" % [i + 1, str(tm.steps[i][0])])
				tm.next()
	quit()
