# The map-from-a-photo screens with a real photo: straighten (edges lined up, and while
# dragging a handle: the magnifier), and fit the grid. Phone size, side by side.
#   godot-offscreen.sh 2000x1900 godot --path app -s res://tests/render_map_photo.gd -- PHOTO.jpg OUT.png "x,y x,y x,y x,y"
# The corners (TL TR BR BL, photo pixels) are optional; without them the default outline shows.
# REPLY=<file> (env): an agent's reply (CORNERS, GRID, FIGURE lines) used instead, and a 4th
# picture: the grid step with the figures erased and the tokens on them.
extends SceneTree

const K := preload("res://ui/kit.gd")
const Themes := preload("res://ui/themes.gd")
const MapPhoto := preload("res://ui/map_photo.gd")
const MP := preload("res://core/map_photo.gd")

func _initialize() -> void:
	K.S = 2.0
	_run.call_deferred()

func _phone() -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(824, 1800)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	return vp

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var img := Image.load_from_file(args[0])
	img.convert(Image.FORMAT_RGB8)
	var out: String = args[1]
	var cs := []
	if args.size() > 2:
		for p in args[2].split(" "):
			var xy := p.split(",")
			cs.append(Vector2(float(xy[0]), float(xy[1])))
	var t: Dictionary = Themes.get_theme("obsidian")
	var shots := []
	var reply := FileAccess.get_file_as_string(OS.get_environment("REPLY")) if OS.get_environment("REPLY") != "" else ""
	var modes := ["straighten", "drag", "grid"] + (["before"] if reply != "" else [])
	for mode in modes:
		var vp := _phone()
		var mp: Control = MapPhoto.new().setup({"identity": {"name": "Sela"}}, t)
		vp.add_child(mp)
		await process_frame
		mp._start_straighten(img, "")
		if reply != "":
			mp.agent_name = "Wizard"
			mp.ask_count = func(_i, _d): pass
			cs = MP.parse_border(reply, Vector2(img.get_size()))
			mp._agent_grid = MP.parse_grid(reply)
			mp._figures = MP.parse_figures(reply, Vector2(img.get_size()))
			mp._show_after = mode != "before"
		if cs.size() == 4:
			mp._set_edges_from(cs)
		for i in 4:
			await process_frame
		mp._update_preview()
		if mode == "drag":
			mp._drag = 5  # the right half of the bottom edge
			mp._view.queue_redraw()
			mp._below.queue_redraw()
			mp._update_preview()
		elif mode in ["grid", "before"]:
			await mp._to_grid()
			while mp._cleaning > 0:
				await process_frame
		for i in 8:
			await process_frame
		shots.append(vp.get_texture().get_image())
	var sheet := Image.create(824 * shots.size() + 20 * (shots.size() + 1), 1800 + 40, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#0a0d12"))
	for i in shots.size():
		var s: Image = shots[i]
		s.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(s, Rect2i(Vector2i.ZERO, s.get_size()), Vector2i(20 + i * 844, 20))
	sheet.save_png(out)
	quit()
