# A picture of the DM's Insert here (ui/map_menu.gd) and what it opens: the + Token window on its Pieces tab (ui/pieces_tab.gd).
# godot-offscreen.sh WxH env HOME=/tmp/x CC_TABLE_CFG=/tmp/x/t.cfg godot --path . -s res://tests/render_pieces_tab.gd -- OUT.png WxH SCALE THEME menu|tokens|encounters|pieces|put [GROUP]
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
	var img := Image.create(1280, 1280, false, Image.FORMAT_RGB8)
	img.fill(Color(0.4, 0.37, 0.32))
	img.save_png(a[0] + ".floor.png")
	var rec := {"map": a[0] + ".floor.png", "grid": {"across": 20, "down": 20}, "tokens": [], "encounters": [{"id": "e1", "name": "Guards", "in": false, "room": "", "box": [], "loot": "", "hide": false, "who": [{"key": "skeleton", "ed": "2024", "n": 6}]}]}
	var mv = load("res://ui/map_view.gd").new().setup({"kind": "dm", "identity": {"name": "DM"}, "maps": [rec]}, load("res://ui/themes.gd").get_theme(a[3]))
	root.add_child(mv)
	mv.size = Vector2(size)
	for i in 6:
		await process_frame
	load("res://ui/map_menu.gd").open(mv, mv._square_center(Vector2i(6, 7)))
	for i in 6:
		await process_frame
	if a[4] != "menu":
		_tap(mv._pop_node.find_child("Menu_Inserthere", true, false))
		for i in 6:
			await process_frame
		_tap(mv._picker.find_child("Tab_" + (a[4] if a[4] != "put" else "pieces"), true, false))
		for i in 6:
			await process_frame
		if a.size() > 5:
			_tap(mv._picker.find_child("Group_" + a[5], true, false))
		if a[4] == "put":
			_tap(mv._picker.find_child("Piece_throne", true, false))
	for i in 14:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0])
	if is_instance_valid(mv._picker) and mv._picker.is_inside_tree():
		print("window %s, picker %s of at least %s" % [mv._pop_node.get_child(0).get_global_rect(), mv._picker.size, mv._picker.get_combined_minimum_size()])
	quit()

func _tap(c: Control) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = c.size / 2.0
		ev.global_position = c.get_global_rect().get_center()
		c.gui_input.emit(ev)
