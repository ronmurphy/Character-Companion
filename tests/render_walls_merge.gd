# The 3D walls merged into a few meshes (ui/map_view_3d.gd _bake_walls) must look as they did, piece
# by piece: the same small dungeon (two wall textures, doors, a grate, windows, tints from the map
# picture) drawn both ways, in Iso with the cutaway and in 1st person, and compared pixel by pixel.
# Writes merge-<view>-before.png, -after.png and -diff.png (the difference, 8x) to <out dir> and prints
# the draws and the difference; exits 1 when a picture differs by more than a little.
# Needs a window (godot-offscreen.sh, HOME in /tmp):
# godot --path app -s res://tests/render_walls_merge.gd -- <out dir>   (CC_TABLE_CFG set)
extends SceneTree

const V3 := preload("res://ui/map_view_3d.gd")
const Walls := preload("res://core/walls.gd")

func _initialize() -> void:
	OS.low_processor_usage_mode = false
	_run.call_deferred()

func _frames(n := 4) -> void:
	for i in n:
		await process_frame

func _scene(dir: String) -> Dictionary:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for y in 128:
		for x in 128:
			var v := rng.randf_range(0.25, 0.6)
			img.set_pixel(x, y, Color(v, v * 0.85, v * 0.7) if x < 64 else Color(v * 0.7, v * 0.8, v))
	img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)
	var map_path := dir.path_join("merge-map.png")
	img.save_png(map_path)
	var walls := []
	var rooms := []
	for i in 3:
		for j in 3:
			rooms.append({"id": "r%d%d" % [i, j], "pts": [[1 + i * 5, 1 + j * 5], [6 + i * 5, 1 + j * 5], [6 + i * 5, 6 + j * 5], [1 + i * 5, 6 + j * 5]], "shown": true,
				"wall_tex": "brick" if i == 1 else "stone"})
	for i in 4:
		for j in 3:
			var x := 1 + i * 5
			var y := 1 + j * 5
			walls.append({"k": "wall", "a": [x, y], "b": [x, y + 2]})
			walls.append({"k": ["door", "window", "door", "window"][i], "a": [x, y + 2], "b": [x, y + 3], "open": false, "look": "grate" if j == 1 else ""})
			walls.append({"k": "wall", "a": [x, y + 3], "b": [x, y + 5]})
	for j in 4:
		walls.append({"k": "wall", "a": [1, 1 + j * 5], "b": [16, 1 + j * 5]})
	walls.append({"k": "wall", "a": [7, 7], "b": [9, 9]})  # a diagonal one
	var toks := [{"id": "p0", "name": "P0", "owner": "dev-p0", "me": true, "color": "#4fb36b", "c": 7, "r": 8, "hp": 20, "hp_max": 20, "vision": {"dark": 60}}]
	return {"map": map_path, "table": true, "fog": false, "light": "day",
		"grid": {"x": 0.0, "y": 0.0, "w": 1.0 / 17.0, "h": 1.0 / 17.0, "across": 17, "down": 17, "feet": 5},
		"walls": walls, "rooms": rooms, "lights": [], "tokens": toks}

func _shot(rec: Dictionary, mode: String, merged: bool) -> Array:
	V3.bake_off = not merged
	var ch := {"id": "char-merge", "identity": {"name": "P0"}, "maps": [rec.duplicate(true)]}
	var net = load("res://core/table_net.gd").get_net(self)
	net.ch = ch
	net.shared_file = load("res://core/map_photo.gd").map_file(rec)
	var vp := SubViewport.new()
	vp.size = Vector2i(1000, 700)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var mv = load("res://ui/map_view.gd").new().setup(ch, load("res://ui/themes.gd").get_theme("obsidian"))
	vp.add_child(mv)
	mv.size = Vector2(vp.size)
	await _frames(4)
	mv.set_view_mode(mode)
	await _frames(6)
	var v3 = mv._view3d
	v3.set_walls_mode("cutaway")
	v3.cam_yaw = deg_to_rad(35.0)
	v3.cam_pitch = deg_to_rad(48.0)
	v3.fps_yaw = deg_to_rad(20.0)
	v3._apply_camera()
	v3._update_cutaway_walls()
	v3.mark_dirty()
	await _frames(8)
	v3._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _frames(4)
	await RenderingServer.frame_post_draw
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var im: Image = v3._vp.get_texture().get_image()
	vp.queue_free()
	await _frames(3)
	return [im, draws]

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else OS.get_user_data_dir()
	V3.CFG_PATH = out.path_join("merge-app.cfg")
	var net = load("res://core/table_net.gd").get_net(self)
	net.process_mode = Node.PROCESS_MODE_DISABLED
	net.role = "guest"
	net.dm = "dev-dm"
	var rec := _scene(out)
	var bad := 0
	for mode in ["iso", "fps"]:
		var a: Array = await _shot(rec, mode, false)
		var b: Array = await _shot(rec, mode, true)
		var ia: Image = a[0]
		var ib: Image = b[0]
		ia.convert(Image.FORMAT_RGB8)
		ib.convert(Image.FORMAT_RGB8)
		var diff := Image.create(ia.get_width(), ia.get_height(), false, Image.FORMAT_RGB8)
		var total := 0.0
		var over := 0
		for y in ia.get_height():
			for x in ia.get_width():
				var ca := ia.get_pixel(x, y)
				var cb := ib.get_pixel(x, y)
				var d := maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b)))
				total += d
				if d > 12.0 / 255.0:
					over += 1
				diff.set_pixel(x, y, Color(minf(1.0, d * 8.0), minf(1.0, d * 8.0), minf(1.0, d * 8.0)))
		var n := ia.get_width() * ia.get_height()
		ia.save_png(out.path_join("merge-%s-before.png" % mode))
		ib.save_png(out.path_join("merge-%s-after.png" % mode))
		diff.save_png(out.path_join("merge-%s-diff.png" % mode))
		var share := 100.0 * over / n
		print("MERGE %s: draws %d before, %d after | mean difference %.2f/255, pixels off by more than 12/255: %.2f%%" % [mode, a[1], b[1], 255.0 * total / n, share])
		if share > 0.5 or b[1] >= a[1]:
			bad += 1
	V3.bake_off = false
	print("MERGE %s" % ("FAILED" if bad else "ok"))
	quit(1 if bad else 0)
