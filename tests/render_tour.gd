# Renders the intro tour (ui/tour.gd) on a phone, at 2x: the question, the list's Add a character,
# then a character's sheet (a number to roll, HP, Join, the turn's card alone) and the DM's home.
# Needs a window of 824 × 1830: godot-offscreen.sh 824x1830 --path app -s res://tests/render_tour.gd -- <character file> <out dir>
extends SceneTree

const K := preload("res://ui/kit.gd")
const Roster := preload("res://ui/roster.gd")
const Tour := preload("res://ui/tour.gd")
const DmDock := preload("res://ui/dm_dock.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	K.S = 1.0  # the window scales (the project's stretch), as on a phone
	_run.call_deferred()

func _shot(out: String, name: String) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("tour-%s.png" % name))
	print("saved ", name)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[1]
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
	var sh = load("res://ui/sheet.gd").new().setup(ch, st)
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
	quit()
