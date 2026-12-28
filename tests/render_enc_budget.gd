# A picture of the encounter's window with how hard it is (ui/enc_hard.gd).
# godot-offscreen.sh WxH env HOME=/tmp/x CC_TABLE_CFG=/tmp/x/t.cfg godot --path . -s res://tests/render_enc_budget.gd -- OUT.png WxH SCALE THEME LEVEL
extends SceneTree

const K := preload("res://ui/kit.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.low_processor_usage_mode = false
	var a := OS.get_cmdline_user_args()
	K.S = float(a[2])
	var dir: String = a[0].get_base_dir()
	load("res://ui/map_menu.gd").hint_file = dir.path_join("menu.cfg")
	var img := Image.create(1280, 1280, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.37, 0.32))
	img.save_png(dir.path_join("floor.png"))
	var size := Vector2i(Vector2(int(a[1].get_slice("x", 0)), int(a[1].get_slice("x", 1))) * K.S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = size
	var MapPrep := load("res://core/map_prep.gd")
	var rec := {"map": dir.path_join("floor.png"), "grid": {"across": 20, "down": 20}, "tokens": [], "roster": [{"key": "wight", "ed": "2024"}, {"key": "warhorse-skeleton", "ed": "2024"}, {"key": "skeleton", "ed": "2024"}]}
	var en: Dictionary = MapPrep.new_encounter(rec)
	en.name = "The crypt's guards"
	en.who = [{"key": "wight", "ed": "2024", "n": 1}, {"key": "warhorse-skeleton", "ed": "2024", "n": 1}, {"key": "skeleton", "ed": "2024", "n": 10}]
	MapPrep.put_encounter(rec, en)
	load("res://core/enc_budget.gd").keep({"players": 5, "level": int(a[4])}, "last")
	var mv = load("res://ui/map_view.gd").new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, load("res://ui/themes.gd").get_theme(a[3]))
	root.add_child(mv)
	mv.size = Vector2(size)
	for i in 6:
		await process_frame
	load("res://ui/enc_place.gd").edit(mv, str(en.id))
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()
