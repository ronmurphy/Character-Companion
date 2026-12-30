# A picture of the whole map's XP (ui/enc_whole.gd): the card on + Token's Encounters tab, or the list it opens.
# godot-offscreen.sh WxH env HOME=/tmp/x CC_TABLE_CFG=/tmp/x/t.cfg godot --path . -s res://tests/render_enc_whole.gd -- OUT.png WxH SCALE THEME card|list|open [DM.json MAP]
# DM.json: a copy of a DM's own maps, and the name of the one to show. "open": its first encounter, tapped in the list.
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
	var size := Vector2i(Vector2(int(a[1].get_slice("x", 0)), int(a[1].get_slice("x", 1))) * K.S)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = size
	var rec := {}
	if a.size() > 6:
		for m in JSON.parse_string(FileAccess.get_file_as_string(a[5])).maps:
			if str(m.get("name", "")) == a[6]:
				rec = m
	else:
		var img := Image.create(1280, 1280, false, Image.FORMAT_RGB8)
		img.fill(Color(0.4, 0.37, 0.32))
		img.save_png(dir.path_join("floor.png"))
		var e := func(id: String, name: String, who: Array, in_: bool): return {"id": id, "name": name, "in": in_, "room": "", "box": [2, 2, 5, 5], "who": who}
		var tk := func(i: int, key: String, en: String, hp: int): return {"id": "t%d" % i, "name": key.capitalize(), "art": key, "ed": "2024", "c": 2 + i % 12, "r": 8 + int(i / 12.0), "hp": hp, "hp_max": 13, "enc": en}
		rec = {"map": dir.path_join("floor.png"), "grid": {"across": 20, "down": 20}, "encounters": [e.call("e1", "The crypt's guards", [{"key": "skeleton", "ed": "2024", "n": 6}], true),
			e.call("e2", "The wight", [{"key": "wight", "ed": "2024", "n": 1}, {"key": "skeleton", "ed": "2024", "n": 8}], false), e.call("e3", "Gate", [{"key": "wolf", "ed": "2024", "n": 2}], true)]}
		rec["tokens"] = range(9).map(func(i): return tk.call(i, "skeleton", "e1", 0 if i < 2 else 13)) + [tk.call(9, "wolf", "e3", 0), tk.call(10, "wolf", "e3", 0), tk.call(11, "ogre", "", 13)]
	load("res://core/enc_budget.gd").keep({"players": 6, "level": 5}, "last")
	var mv = load("res://ui/map_view.gd").new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, load("res://ui/themes.gd").get_theme(a[3]))
	root.add_child(mv)
	mv.size = Vector2(size)
	for i in 6:
		await process_frame
	await mv._open_picker()
	for i in 4:
		await process_frame
	_tap(mv._picker.find_child("Tab_encounters", true, false))
	for i in 8:
		await process_frame
	if a[4] != "card":
		load("res://ui/enc_whole.gd").open(mv)
		for i in 8:
			await process_frame
	if a[4] == "open":
		_tap(mv.find_child("WholeBody", true, false).get_child(0))
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	quit()

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		c.gui_input.emit(ev)
